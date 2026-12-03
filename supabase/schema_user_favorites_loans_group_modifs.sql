-- =============================================================================
-- Favoris perso + notifs prêts/groupe + types notifications
-- À exécuter UNE FOIS dans Supabase → SQL Editor (après social_v2 / owner_only).
-- =============================================================================

-- 1) Favoris par utilisateur (indépendants de metadata.is_favorite partagé)
create table if not exists public.user_item_favorites (
  user_id uuid not null references public.profiles (id) on delete cascade,
  item_id uuid not null references public.collection_items (id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (user_id, item_id)
);

create index if not exists user_item_favorites_item_idx
  on public.user_item_favorites (item_id);

alter table public.user_item_favorites enable row level security;

drop policy if exists user_item_favorites_select on public.user_item_favorites;
create policy user_item_favorites_select
  on public.user_item_favorites for select to authenticated
  using (user_id = (select auth.uid()));

drop policy if exists user_item_favorites_insert on public.user_item_favorites;
create policy user_item_favorites_insert
  on public.user_item_favorites for insert to authenticated
  with check (
    user_id = (select auth.uid())
    and exists (
      select 1 from public.collection_items ci
      where ci.id = item_id
        and (
          ci.added_by = (select auth.uid())
          or ci.group_id in (
            select gm.group_id from public.group_members gm
            where gm.profile_id = (select auth.uid())
          )
        )
    )
  );

drop policy if exists user_item_favorites_delete on public.user_item_favorites;
create policy user_item_favorites_delete
  on public.user_item_favorites for delete to authenticated
  using (user_id = (select auth.uid()));

-- Migration one-shot : anciens favoris metadata → table (proprio seulement)
insert into public.user_item_favorites (user_id, item_id)
select ci.added_by, ci.id
from public.collection_items ci
where ci.added_by is not null
  and (ci.metadata ->> 'is_favorite') = 'true'
on conflict do nothing;

-- 2) Types notifs : décision prêt + changement objet de groupe
alter table public.app_notifications
  drop constraint if exists app_notifications_type_check;

alter table public.app_notifications
  add constraint app_notifications_type_check
  check (
    type in (
      'friend_request',
      'group_invite',
      'item_recommendation',
      'play_shared',
      'borrow_request',
      'friend_accepted',
      'activity_reaction',
      'loan_decision',
      'group_item_changed'
    )
  );

drop policy if exists app_notifications_insert on public.app_notifications;
create policy app_notifications_insert
  on public.app_notifications
  for insert
  to authenticated
  with check (
    sender_id = (select auth.uid())
    and type in (
      'group_invite',
      'item_recommendation',
      'play_shared',
      'borrow_request',
      'loan_decision',
      'group_item_changed'
    )
    and (
      -- Décision de prêt / changement groupe : destinataire ami ou membre
      type in ('loan_decision', 'group_item_changed')
      or exists (
        select 1
        from public.friendships f
        where f.status = 'accepted'
          and (
            (f.requester_id = (select auth.uid()) and f.addressee_id = recipient_id)
            or (f.addressee_id = (select auth.uid()) and f.requester_id = recipient_id)
          )
      )
    )
    and (
      type <> 'group_invite'
      or exists (
        select 1
        from public.group_members gm
        where gm.group_id = nullif(payload ->> 'group_id', '')::uuid
          and gm.profile_id = (select auth.uid())
      )
    )
    and (
      type <> 'borrow_request'
      or exists (
        select 1
        from public.collection_items ci
        where ci.id = nullif(payload ->> 'item_id', '')::uuid
          and ci.added_by = recipient_id
      )
    )
    and (
      type <> 'group_item_changed'
      or exists (
        select 1
        from public.group_members gm
        where gm.group_id = nullif(payload ->> 'group_id', '')::uuid
          and gm.profile_id = (select auth.uid())
      )
    )
  );

-- 3) Historique Modifs partagé (objets de groupe) — visible par les membres
create table if not exists public.shared_collection_modifs (
  id text primary key,
  group_id uuid not null references public.groups (id) on delete cascade,
  actor_id uuid not null references public.profiles (id) on delete cascade,
  category text not null,
  action text not null,
  title text not null,
  image_url text,
  detail text,
  actor_username text,
  snapshot jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);

create index if not exists shared_collection_modifs_group_cat_idx
  on public.shared_collection_modifs (group_id, category, created_at desc);

alter table public.shared_collection_modifs enable row level security;

drop policy if exists shared_modifs_select on public.shared_collection_modifs;
create policy shared_modifs_select
  on public.shared_collection_modifs for select to authenticated
  using (
    exists (
      select 1 from public.group_members gm
      where gm.group_id = shared_collection_modifs.group_id
        and gm.profile_id = (select auth.uid())
    )
  );

drop policy if exists shared_modifs_insert on public.shared_collection_modifs;
create policy shared_modifs_insert
  on public.shared_collection_modifs for insert to authenticated
  with check (
    actor_id = (select auth.uid())
    and exists (
      select 1 from public.group_members gm
      where gm.group_id = shared_collection_modifs.group_id
        and gm.profile_id = (select auth.uid())
    )
  );
