-- Nouvelles catégories Paloma : miniatures, sneakers, parfums, spiritueux, figurines.
-- Inclut aussi `tech` si absent de l’ancien check.

alter table public.collection_items
  drop constraint if exists collection_items_category_check;

alter table public.collection_items
  add constraint collection_items_category_check check (
    category in (
      'boardgame',
      'book',
      'card',
      'car',
      'stamp',
      'coin',
      'media',
      'lego',
      'watch',
      'videogame',
      'movie',
      'custom',
      'animal',
      'restaurant',
      'wildlife',
      'tech',
      'miniature',
      'sneaker',
      'perfume',
      'spirit',
      'figure'
    )
  );

notify pgrst, 'reload schema';
