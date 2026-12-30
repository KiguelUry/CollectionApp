-- Forum communautaire : templates de score et règles partagés entre comptes.
-- Exécuter une fois dans Supabase → SQL Editor (relançable sans risque).
-- Lecture : tout compte connecté. Écriture : chacun ses publications, ses
-- likes et ses épingles.

create table if not exists public.community_posts (
  id uuid primary key default gen_random_uuid(),
  author_id uuid not null default auth.uid()
    references public.profiles (id) on delete cascade,
  author_name text not null default '',
  kind text not null check (kind in ('template', 'rule')),
  game_key text not null check (char_length(game_key) between 1 and 200),
  game_title text not null default '' check (char_length(game_title) <= 200),
  title text not null check (char_length(title) between 1 and 160),
  language text not null default 'fr' check (char_length(language) <= 8),
  payload jsonb not null check (octet_length(payload::text) <= 100000),
  created_at timestamptz not null default now()
);

create index if not exists community_posts_kind_game_idx
  on public.community_posts (kind, game_key, created_at desc);
create index if not exists community_posts_author_idx
  on public.community_posts (author_id);

create table if not exists public.community_post_likes (
  post_id uuid not null
    references public.community_posts (id) on delete cascade,
  user_id uuid not null default auth.uid()
    references public.profiles (id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (post_id, user_id)
);

create index if not exists community_post_likes_user_idx
  on public.community_post_likes (user_id);

-- Règles ajoutées à la fiche d'un jeu.
create table if not exists public.community_pins (
  user_id uuid not null default auth.uid()
    references public.profiles (id) on delete cascade,
  item_id uuid not null
    references public.collection_items (id) on delete cascade,
  post_id uuid not null
    references public.community_posts (id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (user_id, item_id, post_id)
);

create index if not exists community_pins_item_idx
  on public.community_pins (item_id);
create index if not exists community_pins_post_idx
  on public.community_pins (post_id);

-- L'auteur et son nom viennent du serveur : impossible de signer pour un autre.
create or replace function public.stamp_community_post()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  new.author_id := coalesce(auth.uid(), new.author_id);
  new.author_name := coalesce(
    (select p.username from public.profiles p where p.id = new.author_id),
    'Anonyme'
  );
  new.created_at := now();
  return new;
end;
$$;

revoke execute on function public.stamp_community_post()
  from anon, public, authenticated;

drop trigger if exists community_posts_stamp on public.community_posts;
create trigger community_posts_stamp
  before insert on public.community_posts
  for each row execute function public.stamp_community_post();

alter table public.community_posts enable row level security;
alter table public.community_post_likes enable row level security;
alter table public.community_pins enable row level security;

revoke all on public.community_posts from anon;
revoke all on public.community_post_likes from anon;
revoke all on public.community_pins from anon;
grant select, insert, delete on public.community_posts to authenticated;
grant select, insert, delete on public.community_post_likes to authenticated;
grant select, insert, delete on public.community_pins to authenticated;

drop policy if exists community_posts_read on public.community_posts;
create policy community_posts_read on public.community_posts
  for select to authenticated using (true);

drop policy if exists community_posts_insert_own on public.community_posts;
create policy community_posts_insert_own on public.community_posts
  for insert to authenticated
  with check (author_id = (select auth.uid()));

drop policy if exists community_posts_delete_own on public.community_posts;
create policy community_posts_delete_own on public.community_posts
  for delete to authenticated
  using (author_id = (select auth.uid()));

drop policy if exists community_likes_read on public.community_post_likes;
create policy community_likes_read on public.community_post_likes
  for select to authenticated using (true);

drop policy if exists community_likes_insert_own on public.community_post_likes;
create policy community_likes_insert_own on public.community_post_likes
  for insert to authenticated
  with check (user_id = (select auth.uid()));

drop policy if exists community_likes_delete_own on public.community_post_likes;
create policy community_likes_delete_own on public.community_post_likes
  for delete to authenticated
  using (user_id = (select auth.uid()));

drop policy if exists community_pins_own on public.community_pins;
create policy community_pins_own on public.community_pins
  for all to authenticated
  using (user_id = (select auth.uid()))
  with check (user_id = (select auth.uid()));
