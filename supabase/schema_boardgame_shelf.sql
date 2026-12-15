-- =============================================================================
-- Armoire ludothèque (32 cases) sur profiles — synchro PC ↔ GSM + amis
-- À exécuter dans Supabase → SQL Editor
-- =============================================================================

alter table public.profiles
  add column if not exists boardgame_shelf_config jsonb default null;

comment on column public.profiles.boardgame_shelf_config is
  'BoardgameShelfConfig JSON: woodTheme, tableTheme, cubbyItemIds[32] (Gauche8·Centre16·Droite8)';

-- Lecture : mêmes règles que le Panthéon (soi + amis / groupes) via policies
-- profiles_select_* déjà en place. Écriture : uniquement le propriétaire
-- (profiles_update_own). Aucune policy supplémentaire requise si celles-ci existent.
