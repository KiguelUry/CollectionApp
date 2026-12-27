# Paloma (CollectionApp) — contexte IA

Paloma est une PWA Flutter multi-plateforme (Web GitHub Pages + Vercel, mobile et desktop) de gestion de collections personnelles. L’approche est visuelle et tactile, calée sur des objets physiques : armoire à jeux, table de partie, mur de vinyles, étagère à trous, classeurs TCG. Le confort doit rester égal sur PC et sur PWA mobile.

Avant un gros chantier ou un brainstorming, lire `docs/FEATURES.md` (inventaire fonctionnel) et `docs/ARCHITECTURE.md` (architecture). Les tenir à jour dès qu’une feature majeure change.

## Règles non négociables

- Ne jamais modifier le schéma SQL Supabase sans demande explicite.
- Egress PostgREST : filtrer par catégorie, lire via `InventoryService.hubSelect` / colonnes utiles (`SupabaseEmbeds.collectionItemList`), jamais de `select('*')` massif sur les listes. `select('*')` n’est acceptable que pour une fiche détail unique.
- Invalidation : préférer `CollectionRefresh.instance.bump(category: '…')`. Un `bump()` sans catégorie purge tout le cache inventaire et les caches sociaux.
- Bundle Web : liste blanche stricte dans `.env` public — uniquement `SUPABASE_URL`, `SUPABASE_ANON_KEY`, `GOOGLE_BOOKS_API_KEY`. Zéro clé privée, zéro `DEV_TEST_*`, dans `web_deploy/assets/.env` et dans le build Pages.
- Si `cloudflare/paloma-catalog-proxy.js` change : le signaler clairement. Le Worker Cloudflare se redéploie à la main **avant** le push. Ne pas pousser en silence.
- Web moderne : pas de `dart:html` ; I/O navigateur via `package:web` + `dart:js_interop`. Vérifier les contraintes PWA mobile : clavier IME, tactile, viewport `360×800`.
- Ne pas committer `.env` racine. Le seul `.env` versionné est `web_deploy/assets/.env`, et seulement avec les 3 clés publiques.
- Secrets catalogues (`DISCOGS_TOKEN`, `TMDB_API_KEY`, `REBRICKABLE_API_KEY`, `BGG_APPLICATION_TOKEN`, `RAWG_API_KEY`) : natif = `.env` local ; Web = Worker Cloudflare ou Edge Function, jamais le bundle.
- Logos TCGdex : uniquement l’URL fournie par l’API. Ne jamais inventer `assets.tcgdex.net/.../logo.webp`.
- MusicBrainz : passer par `MusicbrainzGate` (1 requête / seconde). Discogs : debounce UI, dédoublonnage in-flight, un seul retry 429.

## Navigation et données

- Accueil : `CategorySelectionScreen` (`/categories`). Routes nommées : `/friends`, `/groups`, `/profile`, `/settings`, `/login`, `/reset-password`.
- Entrée catégorie : `lib/navigation/category_entry.dart`. Hubs dédiés pour `boardgame`, `book`, `card`, `media`, `videogame`, `movie`, `lego`.
- La grille Collection / Wishlist reste `HomeScreen`. Livres y sont redirigés vers `BookCollectionScreen` / `BookWishlistTab`.
- Pivot métier : `CollectionItem` → table `collection_items`. Livres : aussi `book_series` / `book_volumes` via `BookSeriesService`.
- Lecture collection : `InventoryService` (cache mémoire 10 min, global + par catégorie). Hub Livres : `BooksCollectionCache` (10 min).
- Catégories DB : `boardgame`, `book`, `card`, `media`, `videogame`, `movie`, `lego`, plus cats secondaires / lab. `wildlife` est stocké `animal`. `manga` en base se lit comme `book`.
- Films = supports physiques (Blu-ray, DVD, Steelbook). Le catalogue actuel ne couvre pas les séries TV.
- Notifications : polling 5 min sur `app_notifications`. Realtime : seulement la synchro d’armoire JdS (`BoardgameShelfSyncService`).
- Groupes : retrait d’objet via RPC `remove_item_from_group` ; départ via `leave_group` (`keep_mine` / `copy_all` / `leave_none`).
- Prêts : champs `loaned_to_*` sur `collection_items`, lus par `LoanService` depuis l’inventaire en cache.

## Fichiers pivots

- Hubs : `boardgame_collection_screen.dart`, `books_collection_screen.dart`, `cards_collection_screen.dart`, `media_collection_screen.dart`, `videogame_collection_screen.dart`, `movie_collection_screen.dart`, `lego_collection_screen.dart`.
- Métaphores : `boardgame_room_hero.dart`, `books_hub/books_hub_bookshelf.dart`, `tcg/tcg_binder_cover.dart`, `vinyl_wall/vinyl_wall_home.dart`.
- Caches : `inventory_service.dart`, `collection_refresh.dart`, `books_collection_cache.dart`, `supabase_read_cache.dart`.
- Proxies : `catalog_proxy_config.dart`, `keyed_catalog_proxy.dart`, `web_catalog_proxy.dart`, `web_image_proxy.dart`.
- Ajout livre : `lib/coordinators/book_item_add_coordinator.dart`.

## Catalogues (rappel de routage)

- Worker Cloudflare : MangaDex, iTunes, Google Books, Open Library, BGG, Discogs, TMDB, Rebrickable, SWU-DB.
- Edge Functions : `rawg-api` (JV), `bgg-api` (prix BGG Web et repli), `riftscribe-proxy` (Riftbound Web).
- Direct : MusicBrainz, TCGdex, Scryfall et autres APIs TCG CORS, Open Library, wiki Lego, AniList, iTunes films.
- Détail des replis et TTL : `docs/ARCHITECTURE.md`.

## Routine de livraison

1. `flutter analyze` → 0 issue.
2. `flutter test` → tout vert.
3. `flutter build web` (ou `scripts/build-web.ps1`, qui applique déjà la liste blanche et appelle le sync).
4. Nettoyer les fichiers temporaires.
5. `scripts/sync-web-deploy.ps1` avant commit/push si le Web Vercel doit partir. Vérifier que `web_deploy/assets/.env` n’a que les 3 clés publiques.
6. Si le Worker a changé, attendre le redéploiement Cloudflare manuel, puis commit/push `main`.

GitHub Pages se reconstruit en CI au push `main`. Vercel sert le dossier commité `web_deploy/` (`vercel.json`), sans rebuild Flutter.

Tests utiles récents : `test/books_hub_test.dart`, `test/cards_tcg_experience_test.dart`, `test/vinyl_wall_test.dart`, `test/lot_egress_vinyl_tcg_books_test.dart`.
Viser aussi un smoke widget à `360×800` dès qu’un hub ou une feuille d’ajout change.
`scripts/build-web.ps1` est le chemin Vercel local ; le CI Pages utilise `scripts/write_ci_env.sh`.
Après sync, `git status` doit montrer `web_deploy/` et aucun secret hors liste blanche.
Ne pas lancer de migration SQL, ni éditer `supabase/*.sql`, sans demande explicite.

## Index

- `docs/FEATURES.md` — inventaire fonctionnel par domaine et par catégorie, avec maturité.
- `docs/ARCHITECTURE.md` — dossiers, caches, routage API, déploiement.
- Docs plus anciennes (`SUMMARY.md`, `ARCHITECTURE.md` à la racine, `docs/FEATURE_MAP.md`, `docs/STATE_OF_PROJECT.md`, `docs/QA_MUSIC_MANUAL.md`, `docs/NOV10_CHECKLIST.md`) : ne pas s’y fier comme source de vérité ; elles sont en retard sur le code.
- Écrans encore dans le dépôt mais hors navigation vivante : `InventoryManageScreen`, `ProfileEditScreen`. Le profil actif est `FriendCollectionScreen`.
