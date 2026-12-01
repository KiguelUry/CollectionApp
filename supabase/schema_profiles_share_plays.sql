-- Parties visibles par les amis : tout (true) ou seulement les parties
-- en commun / où ils apparaissent (false). Défaut : true.
alter table public.profiles
  add column if not exists share_plays boolean not null default true;
