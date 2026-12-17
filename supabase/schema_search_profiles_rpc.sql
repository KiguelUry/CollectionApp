-- =============================================================================
-- Secure friend discovery + username uniqueness (applied via MCP 2026-12-17)
-- Replaces open SELECT on public.profiles for discovery / availability checks.
-- =============================================================================

create or replace function public.search_profiles(
  p_query text,
  p_limit int default 30
)
returns table (
  id uuid,
  username text,
  avatar_url text,
  accent_color text
)
language sql
stable
security definer
set search_path = public
as $$
  select p.id, p.username, p.avatar_url, p.accent_color
  from public.profiles p
  where p.id <> (select auth.uid())
    and length(trim(coalesce(p_query, ''))) >= 2
    and strpos(lower(p.username), lower(trim(p_query))) > 0
  order by
    case
      when lower(p.username) = lower(trim(p_query)) then 0
      when lower(p.username) like lower(trim(p_query)) || '%' then 1
      else 2
    end,
    p.username
  limit greatest(1, least(coalesce(p_limit, 30), 30));
$$;

revoke all on function public.search_profiles(text, int) from public, anon;
grant execute on function public.search_profiles(text, int) to authenticated, service_role;

comment on function public.search_profiles(text, int) is
  'Friend discovery: returns only id/username/avatar/accent. No shelf/privacy fields.';

-- Needed once profiles_select_authenticated is dropped (signup / edit pseudo).
create or replace function public.is_username_taken(
  p_username text,
  p_exclude_id uuid default null
)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1
    from public.profiles p
    where lower(p.username) = lower(trim(p_username))
      and (p_exclude_id is null or p.id <> p_exclude_id)
  );
$$;

revoke all on function public.is_username_taken(text, uuid) from public, anon;
grant execute on function public.is_username_taken(text, uuid) to authenticated, service_role;

comment on function public.is_username_taken(text, uuid) is
  'Username availability check without opening all profiles to SELECT.';

-- Pending friend requests still need to read the other party's public fields.
drop policy if exists profiles_select_self_friends_groups on public.profiles;
create policy profiles_select_self_friends_groups
  on public.profiles
  for select
  to authenticated
  using (
    (id = (select auth.uid()))
    or (
      exists (
        select 1
        from public.friendships f
        where f.status in ('accepted', 'pending')
          and (
            (f.requester_id = (select auth.uid()) and f.addressee_id = profiles.id)
            or (f.addressee_id = (select auth.uid()) and f.requester_id = profiles.id)
          )
      )
    )
    or (
      exists (
        select 1
        from public.group_members me
        join public.group_members them on them.group_id = me.group_id
        where me.profile_id = (select auth.uid())
          and them.profile_id = profiles.id
      )
    )
  );

drop policy if exists profiles_select_authenticated on public.profiles;
