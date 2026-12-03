-- =============================================================================
-- Collection perso : seul le propriétaire (added_by) peut UPDATE
-- Empêche qu'un ami / location_user bascule favori / notes / metadata.
-- Les objets de groupe restent éditables par les membres.
-- À exécuter dans Supabase → SQL Editor (une fois).
-- =============================================================================

drop policy if exists "collection_items_update" on public.collection_items;

create policy "collection_items_update"
  on public.collection_items
  for update
  to authenticated
  using (
    (
      group_id is null
      and added_by = (select auth.uid())
    )
    or (
      group_id is not null
      and exists (
        select 1
        from public.group_members gm
        where gm.group_id = collection_items.group_id
          and gm.profile_id = (select auth.uid())
      )
    )
  )
  with check (
    (
      group_id is null
      and added_by = (select auth.uid())
    )
    or (
      group_id is not null
      and exists (
        select 1
        from public.group_members gm
        where gm.group_id = collection_items.group_id
          and gm.profile_id = (select auth.uid())
      )
    )
  );
