-- =============================================================================
-- Sync Modifs (historique local 50) entre appareils via profiles
-- À exécuter dans Supabase → SQL Editor (une fois).
-- =============================================================================

alter table public.profiles
  add column if not exists modifs_cache jsonb default '{}'::jsonb;
