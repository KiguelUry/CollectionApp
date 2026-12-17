-- =============================================================================
-- Group notifications: coalesce group_item_changed + batch leave/remove offers
-- Applied via MCP 2026-12-17
-- Idempotent
-- =============================================================================

-- Types
alter table public.app_notifications
  drop constraint if exists app_notifications_type_check;

alter table public.app_notifications
  add constraint app_notifications_type_check
  check (type = any (array[
    'friend_request',
    'group_invite',
    'item_recommendation',
    'play_shared',
    'borrow_request',
    'friend_accepted',
    'activity_reaction',
    'loan_decision',
    'group_item_changed',
    'group_item_removed_offer',
    'group_item_removed_owner',
    'group_items_batch_offer'
  ]));

alter table public.app_notifications
  add column if not exists updated_at timestamptz;

create index if not exists app_notifications_group_coalesce_idx
  on public.app_notifications (recipient_id, sender_id, type, status)
  where status = 'unread'
    and type in ('group_item_changed', 'group_items_batch_offer', 'group_item_removed_offer');

-- ---------------------------------------------------------------------------
-- Helpers: clone from snapshot / action bucket / summary
-- ---------------------------------------------------------------------------
create or replace function public._clone_collection_item_from_snapshot(
  p_uid uuid,
  p_snap jsonb
)
returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare
  v_title text := coalesce(p_snap->>'title', 'Sans titre');
  v_cat text := coalesce(p_snap->>'category', 'boardgame');
  v_bgg text := p_snap->'metadata'->>'bgg_id';
  v_existing uuid;
  v_new_id uuid;
begin
  select ci.id into v_existing
  from public.collection_items ci
  where ci.added_by = p_uid
    and ci.group_id is null
    and ci.is_wishlist is not true
    and lower(ci.title) = lower(v_title)
    and ci.category = v_cat
    and (
      v_bgg is null or v_bgg = '' or ci.metadata->>'bgg_id' = v_bgg
    )
  limit 1;

  if v_existing is not null then
    return v_existing;
  end if;

  insert into public.collection_items (
    title, category, subcategory, metadata, image_url,
    is_wishlist, quantity, group_id, added_by, location_user_id,
    location_id, min_players, max_players, playing_time, is_expansion
  ) values (
    v_title,
    v_cat,
    p_snap->>'subcategory',
    coalesce(p_snap->'metadata', '{}'::jsonb),
    p_snap->>'image_url',
    false,
    1,
    null,
    p_uid,
    p_uid,
    null,
    nullif(p_snap->>'min_players', '')::int,
    nullif(p_snap->>'max_players', '')::int,
    nullif(p_snap->>'playing_time', '')::int,
    coalesce((p_snap->>'is_expansion')::boolean, false)
  )
  returning id into v_new_id;

  return v_new_id;
end;
$$;

revoke all on function public._clone_collection_item_from_snapshot(uuid, jsonb)
  from public, anon, authenticated;

create or replace function public._group_mod_action_bucket(p_action text)
returns text
language sql
immutable
as $$
  select case lower(coalesce(p_action, ''))
    when 'added' then 'added'
    when 'deleted' then 'removed'
    when 'removed_from_group' then 'removed'
    when 'location' then 'location_changed'
    when 'loaned' then 'status_changed'
    when 'returned' then 'status_changed'
    when 'status' then 'status_changed'
    when 'play' then 'updated'
    else 'updated'
  end;
$$;

revoke all on function public._group_mod_action_bucket(text) from public, anon;

create or replace function public._group_changed_summary(
  p_actor text,
  p_group text,
  p_count int,
  p_counts jsonb
)
returns text
language plpgsql
immutable
as $$
declare
  v_parts text[] := array[]::text[];
  v_n int;
begin
  v_n := coalesce((p_counts->>'added')::int, 0);
  if v_n > 0 then v_parts := v_parts || (v_n::text || ' ajout' || case when v_n > 1 then 's' else '' end); end if;
  v_n := coalesce((p_counts->>'updated')::int, 0);
  if v_n > 0 then v_parts := v_parts || (v_n::text || ' modif' || case when v_n > 1 then 's' else '' end); end if;
  v_n := coalesce((p_counts->>'removed')::int, 0);
  if v_n > 0 then v_parts := v_parts || (v_n::text || ' retrait' || case when v_n > 1 then 's' else '' end); end if;
  v_n := coalesce((p_counts->>'status_changed')::int, 0);
  if v_n > 0 then v_parts := v_parts || (v_n::text || ' état'); end if;
  v_n := coalesce((p_counts->>'location_changed')::int, 0);
  if v_n > 0 then v_parts := v_parts || (v_n::text || ' lieu'); end if;

  return format(
    '%s a apporté %s modification%s dans %s%s',
    coalesce(nullif(p_actor, ''), 'Quelqu''un'),
    p_count,
    case when p_count > 1 then 's' else '' end,
    coalesce(nullif(p_group, ''), 'le groupe'),
    case when cardinality(v_parts) > 0
      then ' · ' || array_to_string(v_parts, ', ')
      else ''
    end
  );
end;
$$;

revoke all on function public._group_changed_summary(text, text, int, jsonb)
  from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- notify_group_item_changed — coalesce unread per (recipient, group, actor)
-- ---------------------------------------------------------------------------
create or replace function public.notify_group_item_changed(
  p_recipient_id uuid,
  p_group_id uuid,
  p_actor_id uuid,
  p_actor_name text,
  p_action text,
  p_item_title text,
  p_item_id text default null,
  p_category text default 'boardgame',
  p_detail text default null,
  p_group_name text default null
)
returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_existing public.app_notifications%rowtype;
  v_bucket text;
  v_counts jsonb;
  v_titles jsonb;
  v_count int;
  v_summary text;
  v_id uuid;
  v_group_name text;
begin
  if v_uid is null then raise exception 'not authenticated'; end if;
  if p_recipient_id is null or p_group_id is null or p_actor_id is null then
    raise exception 'invalid args';
  end if;
  if p_actor_id <> v_uid then
    raise exception 'actor mismatch';
  end if;
  if p_recipient_id = p_actor_id then
    return null;
  end if;
  if not exists (
    select 1 from public.group_members
    where group_id = p_group_id and profile_id = v_uid
  ) then
    raise exception 'not a group member';
  end if;

  v_group_name := coalesce(
    nullif(p_group_name, ''),
    (select g.name from public.groups g where g.id = p_group_id),
    'le groupe'
  );
  v_bucket := public._group_mod_action_bucket(p_action);

  select * into v_existing
  from public.app_notifications n
  where n.recipient_id = p_recipient_id
    and n.sender_id = p_actor_id
    and n.type = 'group_item_changed'
    and n.status = 'unread'
    and (n.payload->>'group_id') = p_group_id::text
  order by coalesce(n.updated_at, n.created_at) desc
  limit 1
  for update;

  if found then
    v_counts := coalesce(v_existing.payload->'counts', '{}'::jsonb);
    v_counts := jsonb_set(
      v_counts,
      array[v_bucket],
      to_jsonb(coalesce((v_counts->>v_bucket)::int, 0) + 1),
      true
    );
    v_count := coalesce((v_existing.payload->>'event_count')::int, 1) + 1;
    v_titles := coalesce(v_existing.payload->'recent_titles', '[]'::jsonb);
    if p_item_title is not null and length(trim(p_item_title)) > 0 then
      v_titles := jsonb_build_array(p_item_title) || v_titles;
      if jsonb_array_length(v_titles) > 5 then
        v_titles := (
          select jsonb_agg(elem)
          from (
            select elem from jsonb_array_elements(v_titles) with ordinality t(elem, ord)
            where ord <= 5
          ) s
        );
      end if;
    end if;
    v_summary := public._group_changed_summary(
      coalesce(p_actor_name, v_existing.payload->>'sender_username', 'Quelqu''un'),
      v_group_name,
      v_count,
      v_counts
    );

    update public.app_notifications
    set payload = v_existing.payload
      || jsonb_build_object(
        'event_count', v_count,
        'counts', v_counts,
        'last_item_title', coalesce(p_item_title, v_existing.payload->>'last_item_title'),
        'last_action', p_action,
        'last_detail', coalesce(p_detail, v_existing.payload->>'last_detail'),
        'recent_titles', v_titles,
        'summary', v_summary,
        'group_name', v_group_name,
        'sender_username', coalesce(p_actor_name, v_existing.payload->>'sender_username'),
        'category', coalesce(p_category, v_existing.payload->>'category', 'boardgame')
      ),
      created_at = now(),
      updated_at = now()
    where id = v_existing.id;

    return v_existing.id;
  end if;

  v_counts := jsonb_build_object(v_bucket, 1);
  v_summary := public._group_changed_summary(
    coalesce(p_actor_name, 'Quelqu''un'),
    v_group_name,
    1,
    v_counts
  );

  insert into public.app_notifications (
    recipient_id, sender_id, type, payload, status, dedupe_key, created_at, updated_at
  ) values (
    p_recipient_id,
    p_actor_id,
    'group_item_changed',
    jsonb_build_object(
      'sender_username', coalesce(p_actor_name, 'Quelqu''un'),
      'group_id', p_group_id,
      'group_name', v_group_name,
      'item_id', p_item_id,
      'item_title', p_item_title,
      'last_item_title', p_item_title,
      'category', coalesce(p_category, 'boardgame'),
      'detail', p_detail,
      'action', p_action,
      'last_action', p_action,
      'event_count', 1,
      'counts', v_counts,
      'recent_titles', case
        when p_item_title is null then '[]'::jsonb
        else jsonb_build_array(p_item_title)
      end,
      'summary', v_summary
    ),
    'unread',
    'gmod_coalesce:' || p_group_id::text || ':' || p_actor_id::text || ':' || p_recipient_id::text,
    now(),
    now()
  )
  returning id into v_id;

  return v_id;
end;
$$;

revoke all on function public.notify_group_item_changed(
  uuid, uuid, uuid, text, text, text, text, text, text, text
) from public, anon;
grant execute on function public.notify_group_item_changed(
  uuid, uuid, uuid, text, text, text, text, text, text, text
) to authenticated, service_role;

-- ---------------------------------------------------------------------------
-- Batch offer upsert (merge unread batch / upgrade single offers)
-- ---------------------------------------------------------------------------
create or replace function public._upsert_group_items_batch_offer(
  p_recipient_id uuid,
  p_actor_id uuid,
  p_actor_name text,
  p_group_id uuid,
  p_group_name text,
  p_reason text,
  p_snap jsonb
)
returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare
  v_n public.app_notifications%rowtype;
  v_items jsonb;
  v_src text;
  v_id uuid;
  v_count int;
  v_summary text;
begin
  if p_recipient_id = p_actor_id then
    return null;
  end if;

  v_src := coalesce(p_snap->>'source_item_id', p_snap->>'id', gen_random_uuid()::text);
  v_items := null;

  -- Prefer existing unread batch
  select * into v_n
  from public.app_notifications n
  where n.recipient_id = p_recipient_id
    and n.sender_id = p_actor_id
    and n.type = 'group_items_batch_offer'
    and n.status = 'unread'
    and (n.payload->>'group_id') = p_group_id::text
  order by coalesce(n.updated_at, n.created_at) desc
  limit 1
  for update;

  if found then
    v_items := coalesce(v_n.payload->'items', '[]'::jsonb);
  else
    -- Upgrade a single unread offer into a batch
    select * into v_n
    from public.app_notifications n
    where n.recipient_id = p_recipient_id
      and n.sender_id = p_actor_id
      and n.type = 'group_item_removed_offer'
      and n.status = 'unread'
      and (n.payload->>'group_id') = p_group_id::text
    order by n.created_at desc
    limit 1
    for update;

    if found then
      v_items := case
        when v_n.payload ? 'snapshot' then jsonb_build_array(v_n.payload->'snapshot')
        else '[]'::jsonb
      end;
    end if;
  end if;

  if v_items is not null then
    if exists (
      select 1 from jsonb_array_elements(v_items) e
      where coalesce(e->>'source_item_id', e->>'id') = v_src
    ) then
      -- replace existing snap
      select coalesce(jsonb_agg(
        case
          when coalesce(e->>'source_item_id', e->>'id') = v_src then p_snap
          else e
        end
      ), '[]'::jsonb)
      into v_items
      from jsonb_array_elements(v_items) e;
    else
      v_items := v_items || jsonb_build_array(p_snap);
    end if;

    v_count := jsonb_array_length(v_items);
    v_summary := case
      when p_reason = 'leave_group' then format(
        '%s a quitté %s · %s objet%s retiré%s',
        coalesce(p_actor_name, 'Quelqu''un'),
        coalesce(nullif(p_group_name, ''), 'le groupe'),
        v_count,
        case when v_count > 1 then 's' else '' end,
        case when v_count > 1 then 's' else '' end
      )
      else format(
        '%s objet%s retiré%s de %s',
        v_count,
        case when v_count > 1 then 's' else '' end,
        case when v_count > 1 then 's' else '' end,
        coalesce(nullif(p_group_name, ''), 'le groupe')
      )
    end;

    update public.app_notifications
    set type = 'group_items_batch_offer',
        payload = jsonb_build_object(
          'sender_username', coalesce(p_actor_name, 'Quelqu''un'),
          'group_id', p_group_id,
          'group_name', coalesce(p_group_name, v_n.payload->>'group_name'),
          'actor_id', p_actor_id,
          'actor_name', coalesce(p_actor_name, 'Quelqu''un'),
          'reason', coalesce(p_reason, v_n.payload->>'reason', 'items_removed'),
          'count', v_count,
          'items', v_items,
          'summary', v_summary
        ),
        created_at = now(),
        updated_at = now(),
        dedupe_key = 'grp_batch:' || p_group_id::text || ':' || p_actor_id::text || ':' || p_recipient_id::text
    where id = v_n.id;

    return v_n.id;
  end if;

  v_items := jsonb_build_array(p_snap);
  v_count := 1;
  v_summary := case
    when p_reason = 'leave_group' then format(
      '%s a quitté %s · 1 objet retiré',
      coalesce(p_actor_name, 'Quelqu''un'),
      coalesce(nullif(p_group_name, ''), 'le groupe')
    )
    else format(
      '1 objet retiré de %s',
      coalesce(nullif(p_group_name, ''), 'le groupe')
    )
  end;

  insert into public.app_notifications (
    recipient_id, sender_id, type, payload, status, dedupe_key, created_at, updated_at
  ) values (
    p_recipient_id,
    p_actor_id,
    'group_items_batch_offer',
    jsonb_build_object(
      'sender_username', coalesce(p_actor_name, 'Quelqu''un'),
      'group_id', p_group_id,
      'group_name', p_group_name,
      'actor_id', p_actor_id,
      'actor_name', coalesce(p_actor_name, 'Quelqu''un'),
      'reason', coalesce(p_reason, 'items_removed'),
      'count', v_count,
      'items', v_items,
      'summary', v_summary
    ),
    'unread',
    'grp_batch:' || p_group_id::text || ':' || p_actor_id::text || ':' || p_recipient_id::text,
    now(),
    now()
  )
  returning id into v_id;

  return v_id;
end;
$$;

revoke all on function public._upsert_group_items_batch_offer(
  uuid, uuid, text, uuid, text, text, jsonb
) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- accept_group_items_batch_offer
-- ---------------------------------------------------------------------------
create or replace function public.accept_group_items_batch_offer(
  p_notification_id uuid,
  p_selected_item_ids uuid[] default null
)
returns int
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_n public.app_notifications%rowtype;
  v_item jsonb;
  v_src text;
  v_kept int := 0;
  v_allow boolean;
begin
  if v_uid is null then raise exception 'not authenticated'; end if;

  select * into v_n from public.app_notifications
  where id = p_notification_id and recipient_id = v_uid
  for update;
  if not found then raise exception 'notification not found'; end if;
  if v_n.type <> 'group_items_batch_offer' then
    raise exception 'wrong notification type';
  end if;

  for v_item in
    select * from jsonb_array_elements(coalesce(v_n.payload->'items', '[]'::jsonb))
  loop
    v_src := coalesce(v_item->>'source_item_id', v_item->>'id');
    if p_selected_item_ids is null then
      v_allow := true;
    else
      v_allow := v_src is not null and v_src::uuid = any (p_selected_item_ids);
    end if;
    if v_allow then
      perform public._clone_collection_item_from_snapshot(v_uid, v_item);
      v_kept := v_kept + 1;
    end if;
  end loop;

  update public.app_notifications
  set status = 'accepted',
      read_at = coalesce(read_at, now()),
      updated_at = now()
  where id = p_notification_id;

  return v_kept;
end;
$$;

revoke all on function public.accept_group_items_batch_offer(uuid, uuid[])
  from public, anon;
grant execute on function public.accept_group_items_batch_offer(uuid, uuid[])
  to authenticated, service_role;

-- Also allow null second arg via overload without array
create or replace function public.accept_group_items_batch_offer(p_notification_id uuid)
returns int
language plpgsql
security definer
set search_path = public
as $$
begin
  return public.accept_group_items_batch_offer(p_notification_id, null);
end;
$$;

revoke all on function public.accept_group_items_batch_offer(uuid) from public, anon;
grant execute on function public.accept_group_items_batch_offer(uuid)
  to authenticated, service_role;

-- Refresh accept_group_item_offer to use shared clone helper
create or replace function public.accept_group_item_offer(p_notification_id uuid)
returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_n public.app_notifications%rowtype;
  v_snap jsonb;
  v_new_id uuid;
begin
  if v_uid is null then raise exception 'not authenticated'; end if;

  select * into v_n from public.app_notifications
  where id = p_notification_id and recipient_id = v_uid
  for update;
  if not found then raise exception 'notification not found'; end if;
  if v_n.type not in ('group_item_removed_offer', 'group_item_removed_owner') then
    raise exception 'wrong notification type';
  end if;

  if v_n.type = 'group_item_removed_owner' then
    update public.app_notifications
    set status = 'accepted', read_at = coalesce(read_at, now()), updated_at = now()
    where id = p_notification_id;
    return (v_n.payload->>'item_id')::uuid;
  end if;

  v_snap := coalesce(v_n.payload->'snapshot', '{}'::jsonb);
  v_new_id := public._clone_collection_item_from_snapshot(v_uid, v_snap);

  update public.app_notifications
  set status = 'accepted', read_at = coalesce(read_at, now()), updated_at = now()
  where id = p_notification_id;

  return v_new_id;
end;
$$;

revoke all on function public.accept_group_item_offer(uuid) from public, anon;
grant execute on function public.accept_group_item_offer(uuid) to authenticated, service_role;

-- ---------------------------------------------------------------------------
-- remove_item_from_group — batch-merge offers to other members
-- ---------------------------------------------------------------------------
create or replace function public.remove_item_from_group(
  p_item_id uuid,
  p_keep_for_caller boolean default true
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_item public.collection_items%rowtype;
  v_snap jsonb;
  v_actor text;
  v_member record;
  v_mod_id text;
  v_group_name text;
begin
  if v_uid is null then raise exception 'not authenticated'; end if;

  select * into v_item from public.collection_items where id = p_item_id for update;
  if not found then raise exception 'item not found'; end if;
  if v_item.group_id is null then raise exception 'item is not in a group'; end if;
  if not exists (
    select 1 from public.group_members gm
    where gm.group_id = v_item.group_id and gm.profile_id = v_uid
  ) then
    raise exception 'not a group member';
  end if;

  select coalesce(p.username, 'Quelqu''un') into v_actor
  from public.profiles p where p.id = v_uid;

  v_snap := public._item_group_snapshot(v_item);
  v_group_name := coalesce(v_snap->>'group_name', 'le groupe');
  v_mod_id := 'grp_rm_' || replace(p_item_id::text, '-', '') || '_' ||
              extract(epoch from now())::bigint::text;

  insert into public.shared_collection_modifs (
    id, group_id, actor_id, category, action, title, image_url, detail,
    actor_username, snapshot, created_at
  ) values (
    v_mod_id, v_item.group_id, v_uid, coalesce(v_item.category, 'boardgame'),
    'removed_from_group', v_item.title, v_item.image_url,
    case
      when v_item.added_by = v_uid and p_keep_for_caller then 'Retiré du groupe (gardé en perso)'
      when v_item.added_by = v_uid then 'Supprimé du groupe'
      else 'Retiré du groupe par un membre'
    end,
    v_actor, v_snap, now()
  );

  if v_item.added_by = v_uid then
    if p_keep_for_caller then
      update public.collection_items
      set group_id = null, location_id = null, location_user_id = v_uid
      where id = p_item_id;
      delete from public.collection_item_groups where item_id = p_item_id;
    else
      delete from public.collection_items where id = p_item_id;
    end if;

    for v_member in
      select gm.profile_id from public.group_members gm
      where gm.group_id = (v_snap->>'group_id')::uuid and gm.profile_id <> v_uid
    loop
      perform public._upsert_group_items_batch_offer(
        v_member.profile_id, v_uid, v_actor,
        (v_snap->>'group_id')::uuid, v_group_name, 'items_removed', v_snap
      );
    end loop;

    return jsonb_build_object('ok', true, 'role', 'owner', 'kept', p_keep_for_caller, 'modif_id', v_mod_id);
  end if;

  update public.collection_items
  set group_id = null, location_id = null, location_user_id = v_item.added_by
  where id = p_item_id;
  delete from public.collection_item_groups where item_id = p_item_id;

  insert into public.app_notifications (
    recipient_id, sender_id, type, payload, status, dedupe_key, created_at, updated_at
  ) values (
    v_item.added_by, v_uid, 'group_item_removed_owner',
    jsonb_build_object(
      'sender_username', v_actor,
      'item_id', p_item_id,
      'item_title', v_item.title,
      'group_id', v_snap->>'group_id',
      'group_name', v_group_name,
      'snapshot', v_snap,
      'modif_id', v_mod_id
    ),
    'unread',
    'grp_owner:' || p_item_id::text || ':' || v_mod_id,
    now(), now()
  );

  for v_member in
    select gm.profile_id from public.group_members gm
    where gm.group_id = (v_snap->>'group_id')::uuid
      and gm.profile_id <> v_uid
      and gm.profile_id <> v_item.added_by
  loop
    perform public._upsert_group_items_batch_offer(
      v_member.profile_id, v_uid, v_actor,
      (v_snap->>'group_id')::uuid, v_group_name, 'items_removed', v_snap
    );
  end loop;

  return jsonb_build_object('ok', true, 'role', 'member', 'owner_id', v_item.added_by, 'modif_id', v_mod_id);
end;
$$;

revoke all on function public.remove_item_from_group(uuid, boolean) from public, anon;
grant execute on function public.remove_item_from_group(uuid, boolean) to authenticated, service_role;

-- ---------------------------------------------------------------------------
-- leave_group — 1 batch notif / membre restant (plus 1 notif / objet)
-- ---------------------------------------------------------------------------
create or replace function public.leave_group(
  p_group_id uuid,
  p_mode text default 'keep_mine'
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_mode text := lower(coalesce(nullif(trim(p_mode), ''), 'keep_mine'));
  v_item record;
  v_actor text;
  v_snap jsonb;
  v_mod_id text;
  v_member record;
  v_group_name text;
  v_snaps jsonb := '[]'::jsonb;
  v_count_kept int := 0;
  v_count_copied int := 0;
  v_count_deleted int := 0;
begin
  if v_uid is null then raise exception 'not authenticated'; end if;
  if v_mode not in ('keep_mine', 'copy_all', 'leave_none') then
    raise exception 'invalid mode';
  end if;
  if not exists (
    select 1 from public.group_members
    where group_id = p_group_id and profile_id = v_uid
  ) then
    raise exception 'not a member';
  end if;

  select coalesce(username, 'Quelqu''un') into v_actor from public.profiles where id = v_uid;
  select coalesce(name, 'le groupe') into v_group_name from public.groups where id = p_group_id;

  for v_item in
    select * from public.collection_items
    where group_id = p_group_id and added_by = v_uid
  loop
    v_snap := public._item_group_snapshot(v_item);
    v_snaps := v_snaps || jsonb_build_array(v_snap);
    v_mod_id := 'grp_leave_' || replace(v_item.id::text, '-', '') || '_' ||
                extract(epoch from now())::bigint::text;

    insert into public.shared_collection_modifs (
      id, group_id, actor_id, category, action, title, image_url, detail,
      actor_username, snapshot, created_at
    ) values (
      v_mod_id, p_group_id, v_uid, coalesce(v_item.category, 'boardgame'),
      'removed_from_group', v_item.title, v_item.image_url,
      case
        when v_mode = 'leave_none' then 'Retiré en quittant le groupe (supprimé)'
        else 'Retiré en quittant le groupe (gardé en perso)'
      end,
      v_actor, v_snap, now()
    );

    if v_mode = 'leave_none' then
      delete from public.collection_items where id = v_item.id;
      v_count_deleted := v_count_deleted + 1;
    else
      update public.collection_items
      set group_id = null, location_id = null, location_user_id = v_uid
      where id = v_item.id;
      delete from public.collection_item_groups where item_id = v_item.id;
      v_count_kept := v_count_kept + 1;
    end if;
  end loop;

  if jsonb_array_length(v_snaps) > 0 then
    for v_member in
      select gm.profile_id from public.group_members gm
      where gm.group_id = p_group_id and gm.profile_id <> v_uid
    loop
      -- Seed / merge each snap into one batch notif for the member
      for v_snap in select * from jsonb_array_elements(v_snaps)
      loop
        perform public._upsert_group_items_batch_offer(
          v_member.profile_id, v_uid, v_actor,
          p_group_id, v_group_name, 'leave_group', v_snap
        );
      end loop;
    end loop;
  end if;

  if v_mode = 'copy_all' then
    for v_item in
      select * from public.collection_items
      where group_id = p_group_id and added_by <> v_uid
    loop
      if not exists (
        select 1 from public.collection_items ci
        where ci.added_by = v_uid
          and ci.group_id is null
          and lower(ci.title) = lower(v_item.title)
          and ci.category = v_item.category
          and ci.is_wishlist is not true
      ) then
        insert into public.collection_items (
          title, category, subcategory, metadata, image_url,
          is_wishlist, quantity, group_id, added_by, location_user_id,
          location_id, min_players, max_players, playing_time, is_expansion
        ) values (
          v_item.title, v_item.category, v_item.subcategory,
          coalesce(v_item.metadata, '{}'::jsonb), v_item.image_url,
          false, 1, null, v_uid, v_uid, null,
          v_item.min_players, v_item.max_players, v_item.playing_time,
          coalesce(v_item.is_expansion, false)
        );
        v_count_copied := v_count_copied + 1;
      end if;
    end loop;
  end if;

  delete from public.group_members
  where group_id = p_group_id and profile_id = v_uid;

  return jsonb_build_object(
    'ok', true, 'mode', v_mode,
    'kept', v_count_kept, 'copied', v_count_copied, 'deleted', v_count_deleted
  );
end;
$$;

revoke all on function public.leave_group(uuid, text) from public, anon;
grant execute on function public.leave_group(uuid, text) to authenticated, service_role;
