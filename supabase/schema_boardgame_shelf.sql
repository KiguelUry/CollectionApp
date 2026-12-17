-- =============================================================================
-- Armoire ludothèque (32 cases) sur profiles — synchro PC ↔ GSM + amis
-- Idempotent — à exécuter dans Supabase → SQL Editor
-- =============================================================================

alter table public.profiles
  add column if not exists boardgame_shelf_config jsonb default null;

comment on column public.profiles.boardgame_shelf_config is
  'BoardgameShelfConfig JSON v1: version, woodTheme, tableTheme, decor, cubbyItemIds[32], cubbyPreviews[{id,title,imageUrl}], tableGameIds[], updatedAt. Merge LWW strict sur updatedAt. Realtime via publication supabase_realtime sur profiles.';

-- Lecture : mêmes règles que le Panthéon (soi + amis / groupes) via policies
-- profiles_select_* déjà en place. Écriture : uniquement le propriétaire
-- (profiles_update_own). Aucune policy supplémentaire requise.
--
-- Les jaquettes amis utilisent cubbyPreviews (métadonnées publiques embarquées)
-- pour rester visibles même si collection_items n'est pas lisible case-par-case.
--
-- Realtime PC ↔ GSM : voir schema_group_item_remove_and_leave_2026_12.sql
-- (alter publication supabase_realtime add table public.profiles).
