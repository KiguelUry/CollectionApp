-- =============================================================================
-- Security harden (applied via MCP 2026-12-17)
-- Revoke anon EXECUTE on SECURITY DEFINER RPCs, fix search_path, lists RLS,
-- shared_collection_modifs actor_id index.
-- profiles_select_authenticated dropped in schema_search_profiles_rpc.sql
-- after search_profiles + is_username_taken RPCs.
-- =============================================================================

revoke execute on function public.delete_my_account() from anon, public;
grant execute on function public.delete_my_account() to authenticated, service_role;

revoke execute on function public.accept_group_invite(uuid) from anon, public;
grant execute on function public.accept_group_invite(uuid) to authenticated, service_role;

revoke execute on function public.is_group_member(uuid, uuid) from anon, public;
grant execute on function public.is_group_member(uuid, uuid) to authenticated, service_role;

revoke execute on function public.handle_new_user() from anon, public, authenticated;
revoke execute on function public.log_collection_item_activity() from anon, public, authenticated;
revoke execute on function public.notify_friend_request() from anon, public, authenticated;
revoke execute on function public.notify_activity_reaction() from anon, public, authenticated;

alter function public.set_updated_at() set search_path = public;
alter function public.set_book_series_updated_at() set search_path = public;

create index if not exists shared_collection_modifs_actor_id_idx
  on public.shared_collection_modifs (actor_id);

drop policy if exists user_lists_own on public.user_lists;
create policy user_lists_own
  on public.user_lists
  for all
  to authenticated
  using (owner_id = (select auth.uid()))
  with check (owner_id = (select auth.uid()));

drop policy if exists user_list_items_own on public.user_list_items;
create policy user_list_items_own
  on public.user_list_items
  for all
  to authenticated
  using (
    exists (
      select 1
      from public.user_lists ul
      where ul.id = user_list_items.list_id
        and ul.owner_id = (select auth.uid())
    )
  )
  with check (
    exists (
      select 1
      from public.user_lists ul
      where ul.id = user_list_items.list_id
        and ul.owner_id = (select auth.uid())
    )
  );
