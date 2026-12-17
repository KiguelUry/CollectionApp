-- =============================================================================
-- Group item remove/leave + owner-only DELETE + notification types
-- Applied via MCP 2026-12-17
-- =============================================================================

-- Expand notification types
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
    'group_item_removed_owner'
  ]));

-- DELETE collection_items : propriétaire uniquement (membres passent par RPC)
drop policy if exists "collection_items_delete" on public.collection_items;
create policy "collection_items_delete"
  on public.collection_items
  for delete
  to authenticated
  using (
    added_by = (select auth.uid())
    or (
      group_id is null
      and location_user_id = (select auth.uid())
    )
  );

-- ---------------------------------------------------------------------------
-- Snapshot helper
-- ---------------------------------------------------------------------------
create or replace function public._item_group_snapshot(p_item public.collection_items)
returns jsonb
language sql
stable
set search_path = public
as $$
  select jsonb_build_object(
    'source_item_id', p_item.id,
    'title', p_item.title,
    'category', p_item.category,
    'subcategory', p_item.subcategory,
    'image_url', p_item.image_url,
    'metadata', coalesce(p_item.metadata, '{}'::jsonb),
    'min_players', p_item.min_players,
    'max_players', p_item.max_players,
    'playing_time', p_item.playing_time,
    'is_expansion', coalesce(p_item.is_expansion, false),
    'parent_game_id', p_item.parent_game_id,
    'group_id', p_item.group_id,
    'group_name', (select g.name from public.groups g where g.id = p_item.group_id)
  );
$$;

revoke all on function public._item_group_snapshot(public.collection_items) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- remove_item_from_group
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
begin
  if v_uid is null then
    raise exception 'not authenticated';
  end if;

  select * into v_item
  from public.collection_items
  where id = p_item_id
  for update;

  if not found then
    raise exception 'item not found';
  end if;

  if v_item.group_id is null then
    raise exception 'item is not in a group';
  end if;

  if not exists (
    select 1 from public.group_members gm
    where gm.group_id = v_item.group_id and gm.profile_id = v_uid
  ) then
    raise exception 'not a group member';
  end if;

  select coalesce(p.username, 'Quelqu''un') into v_actor
  from public.profiles p where p.id = v_uid;

  v_snap := public._item_group_snapshot(v_item);
  v_mod_id := 'grp_rm_' || replace(p_item_id::text, '-', '') || '_' ||
              extract(epoch from now())::bigint::text;

  insert into public.shared_collection_modifs (
    id, group_id, actor_id, category, action, title, image_url, detail,
    actor_username, snapshot, created_at
  ) values (
    v_mod_id,
    v_item.group_id,
    v_uid,
    coalesce(v_item.category, 'boardgame'),
    'removed_from_group',
    v_item.title,
    v_item.image_url,
    case
      when v_item.added_by = v_uid and p_keep_for_caller then 'Retiré du groupe (gardé en perso)'
      when v_item.added_by = v_uid then 'Supprimé du groupe'
      else 'Retiré du groupe par un membre'
    end,
    v_actor,
    v_snap,
    now()
  );

  if v_item.added_by = v_uid then
    -- Propriétaire
    if p_keep_for_caller then
      update public.collection_items
      set group_id = null,
          location_id = null,
          location_user_id = v_uid
      where id = p_item_id;
      delete from public.collection_item_groups where item_id = p_item_id;
    else
      delete from public.collection_items where id = p_item_id;
    end if;

    -- Offre aux autres membres
    for v_member in
      select gm.profile_id
      from public.group_members gm
      where gm.group_id = (v_snap->>'group_id')::uuid
        and gm.profile_id <> v_uid
    loop
      insert into public.app_notifications (
        recipient_id, sender_id, type, payload, status, dedupe_key
      ) values (
        v_member.profile_id,
        v_uid,
        'group_item_removed_offer',
        jsonb_build_object(
          'sender_username', v_actor,
          'snapshot', v_snap,
          'group_id', v_snap->>'group_id',
          'item_title', v_item.title,
          'modif_id', v_mod_id
        ),
        'unread',
        'grp_offer:' || p_item_id::text || ':' || v_member.profile_id::text || ':' || v_mod_id
      );
    end loop;

    return jsonb_build_object(
      'ok', true,
      'role', 'owner',
      'kept', p_keep_for_caller,
      'modif_id', v_mod_id
    );
  end if;

  -- Non-propriétaire : détache → perso chez le owner
  update public.collection_items
  set group_id = null,
      location_id = null,
      location_user_id = v_item.added_by
  where id = p_item_id;
  delete from public.collection_item_groups where item_id = p_item_id;

  insert into public.app_notifications (
    recipient_id, sender_id, type, payload, status, dedupe_key
  ) values (
    v_item.added_by,
    v_uid,
    'group_item_removed_owner',
    jsonb_build_object(
      'sender_username', v_actor,
      'item_id', p_item_id,
      'item_title', v_item.title,
      'group_id', v_snap->>'group_id',
      'group_name', v_snap->>'group_name',
      'snapshot', v_snap,
      'modif_id', v_mod_id
    ),
    'unread',
    'grp_owner:' || p_item_id::text || ':' || v_mod_id
  );

  for v_member in
    select gm.profile_id
    from public.group_members gm
    where gm.group_id = (v_snap->>'group_id')::uuid
      and gm.profile_id <> v_uid
      and gm.profile_id <> v_item.added_by
  loop
    insert into public.app_notifications (
      recipient_id, sender_id, type, payload, status, dedupe_key
    ) values (
      v_member.profile_id,
      v_uid,
      'group_item_removed_offer',
      jsonb_build_object(
        'sender_username', v_actor,
        'snapshot', v_snap,
        'group_id', v_snap->>'group_id',
        'item_title', v_item.title,
        'modif_id', v_mod_id
      ),
      'unread',
      'grp_offer:' || p_item_id::text || ':' || v_member.profile_id::text || ':' || v_mod_id
    );
  end loop;

  return jsonb_build_object(
    'ok', true,
    'role', 'member',
    'owner_id', v_item.added_by,
    'modif_id', v_mod_id
  );
end;
$$;

revoke all on function public.remove_item_from_group(uuid, boolean) from public, anon;
grant execute on function public.remove_item_from_group(uuid, boolean) to authenticated, service_role;

-- ---------------------------------------------------------------------------
-- accept_group_item_offer — clone perso depuis snapshot notif
-- ---------------------------------------------------------------------------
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
  v_title text;
  v_cat text;
  v_bgg text;
  v_existing uuid;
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
    -- Juste acquitter : l'objet est déjà perso chez le owner
    update public.app_notifications
    set status = 'accepted', read_at = coalesce(read_at, now())
    where id = p_notification_id;
    return (v_n.payload->>'item_id')::uuid;
  end if;

  v_snap := coalesce(v_n.payload->'snapshot', '{}'::jsonb);
  v_title := coalesce(v_snap->>'title', v_n.payload->>'item_title', 'Sans titre');
  v_cat := coalesce(v_snap->>'category', 'boardgame');
  v_bgg := v_snap->'metadata'->>'bgg_id';

  -- Anti-doublon simple
  select ci.id into v_existing
  from public.collection_items ci
  where ci.added_by = v_uid
    and ci.group_id is null
    and ci.is_wishlist is not true
    and lower(ci.title) = lower(v_title)
    and ci.category = v_cat
    and (
      v_bgg is null
      or v_bgg = ''
      or ci.metadata->>'bgg_id' = v_bgg
    )
  limit 1;

  if v_existing is not null then
    update public.app_notifications
    set status = 'accepted', read_at = coalesce(read_at, now())
    where id = p_notification_id;
    return v_existing;
  end if;

  insert into public.collection_items (
    title, category, subcategory, metadata, image_url,
    is_wishlist, quantity, group_id, added_by, location_user_id,
    location_id, min_players, max_players, playing_time, is_expansion
  ) values (
    v_title,
    v_cat,
    v_snap->>'subcategory',
    coalesce(v_snap->'metadata', '{}'::jsonb),
    v_snap->>'image_url',
    false,
    1,
    null,
    v_uid,
    v_uid,
    null,
    nullif(v_snap->>'min_players', '')::int,
    nullif(v_snap->>'max_players', '')::int,
    nullif(v_snap->>'playing_time', '')::int,
    coalesce((v_snap->>'is_expansion')::boolean, false)
  )
  returning id into v_new_id;

  update public.app_notifications
  set status = 'accepted', read_at = coalesce(read_at, now())
  where id = p_notification_id;

  return v_new_id;
end;
$$;

revoke all on function public.accept_group_item_offer(uuid) from public, anon;
grant execute on function public.accept_group_item_offer(uuid) to authenticated, service_role;

-- Owner chooses delete after removal notice
create or replace function public.delete_own_item_from_owner_notice(
  p_notification_id uuid
)
returns boolean
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_n public.app_notifications%rowtype;
  v_item_id uuid;
begin
  if v_uid is null then raise exception 'not authenticated'; end if;
  select * into v_n from public.app_notifications
  where id = p_notification_id and recipient_id = v_uid
  for update;
  if not found then raise exception 'notification not found'; end if;
  if v_n.type <> 'group_item_removed_owner' then
    raise exception 'wrong notification type';
  end if;
  v_item_id := (v_n.payload->>'item_id')::uuid;
  delete from public.collection_items
  where id = v_item_id and added_by = v_uid;
  update public.app_notifications
  set status = 'declined', read_at = coalesce(read_at, now())
  where id = p_notification_id;
  return true;
end;
$$;

revoke all on function public.delete_own_item_from_owner_notice(uuid) from public, anon;
grant execute on function public.delete_own_item_from_owner_notice(uuid) to authenticated, service_role;

-- ---------------------------------------------------------------------------
-- leave_group(p_group_id, p_mode)
-- modes: keep_mine | copy_all | leave_none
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

  select coalesce(username, 'Quelqu''un') into v_actor
  from public.profiles where id = v_uid;

  -- Toujours détacher / traiter les objets dont je suis added_by
  for v_item in
    select * from public.collection_items
    where group_id = p_group_id and added_by = v_uid
  loop
    v_snap := public._item_group_snapshot(v_item);
    v_mod_id := 'grp_leave_' || replace(v_item.id::text, '-', '') || '_' ||
                extract(epoch from now())::bigint::text;

    insert into public.shared_collection_modifs (
      id, group_id, actor_id, category, action, title, image_url, detail,
      actor_username, snapshot, created_at
    ) values (
      v_mod_id,
      p_group_id,
      v_uid,
      coalesce(v_item.category, 'boardgame'),
      'removed_from_group',
      v_item.title,
      v_item.image_url,
      case
        when v_mode = 'leave_none' then 'Retiré en quittant le groupe (supprimé)'
        else 'Retiré en quittant le groupe (gardé en perso)'
      end,
      v_actor,
      v_snap,
      now()
    );

    -- Offre aux membres restants
    for v_member in
      select gm.profile_id
      from public.group_members gm
      where gm.group_id = p_group_id and gm.profile_id <> v_uid
    loop
      insert into public.app_notifications (
        recipient_id, sender_id, type, payload, status, dedupe_key
      ) values (
        v_member.profile_id,
        v_uid,
        'group_item_removed_offer',
        jsonb_build_object(
          'sender_username', v_actor,
          'snapshot', v_snap,
          'group_id', p_group_id,
          'item_title', v_item.title,
          'modif_id', v_mod_id,
          'reason', 'member_left'
        ),
        'unread',
        'grp_leave_offer:' || v_item.id::text || ':' || v_member.profile_id::text || ':' || v_mod_id
      );
    end loop;

    if v_mode = 'leave_none' then
      delete from public.collection_items where id = v_item.id;
      v_count_deleted := v_count_deleted + 1;
    else
      update public.collection_items
      set group_id = null,
          location_id = null,
          location_user_id = v_uid
      where id = v_item.id;
      delete from public.collection_item_groups where item_id = v_item.id;
      v_count_kept := v_count_kept + 1;
    end if;
  end loop;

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
    'ok', true,
    'mode', v_mode,
    'kept', v_count_kept,
    'copied', v_count_copied,
    'deleted', v_count_deleted
  );
end;
$$;

revoke all on function public.leave_group(uuid, text) from public, anon;
grant execute on function public.leave_group(uuid, text) to authenticated, service_role;

comment on function public.remove_item_from_group(uuid, boolean) is
  'Retire un objet du groupe : owner keep/delete + offres aux membres ; membre détache chez owner.';
comment on function public.leave_group(uuid, text) is
  'Quitte un groupe : keep_mine | copy_all | leave_none.';

-- Realtime armoire : UPDATE profiles → clients abonnés
do $$
begin
  if not exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime'
      and schemaname = 'public'
      and tablename = 'profiles'
  ) then
    alter publication supabase_realtime add table public.profiles;
  end if;
end $$;
