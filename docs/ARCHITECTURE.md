# Paloma — Architecture

Carte technique courte. Inventaire produit : `docs/FEATURES.md`. Règles de session : `CLAUDE.md`.

## Dossiers

| Chemin | Rôle |
|---|---|
| `lib/screens/` | Écrans (86). Accueil = `category_selection_screen.dart`. Entrée catégorie = `lib/navigation/category_entry.dart`. |
| `lib/widgets/` | UI (203), dont `books_hub/`, `tcg/`, `vinyl_wall/`, pièce JdS à la racine. |
| `lib/services/` | Supabase, caches, catalogues, social (134). |
| `lib/models/` | `CollectionItem`, catégories, séries, scores, statuts. |
| `lib/utils/` | Quick-add, proxies Web, layouts hub, embeds PostgREST. |
| `lib/coordinators/` | Ajout livre / série uniquement. |
| `lib/navigation/` | Routes, retour Web, reprise après ajout. |
| `lib/config/` | Env, marque, URL du Worker. |
| `cloudflare/` | Worker `paloma-catalog-proxy.js` + `wrangler.toml`. |
| `supabase/functions/` | `rawg-api`, `bgg-api`, `riftscribe-proxy`, `catalog-proxy` (repli). |
| `scripts/` | Build Web, sync `web_deploy`, env CI, APK, run dev. |
| `test/` | ~83 fichiers à la racine, unitaires et widgets. |
| `web_deploy/` | Artefact Web commité, servi par Vercel. |
| `.github/workflows/deploy.yml` | Build + GitHub Pages au push `main`. |

Pas de state management global : `StatefulWidget` + services. Pivot : `CollectionItem` / table `collection_items` + JSON `metadata`.

## Flux de données

1. `main.dart` charge `.env`, initialise Supabase, affiche le splash.
2. Auth Supabase → profil en cache → accueil.
3. Les hubs lisent `InventoryService.fetchRows(category: …)` (pages de 400, plafond 8000), hydratent les favoris, filtrent perso + groupes.
4. `hubSelect` = `SupabaseEmbeds.collectionItemList` (colonnes utiles + embeds lieu / groupe / profils). La fiche détail peut lire `*`.
5. Mutation → écriture PostgREST → `CollectionRefresh.bump`.
6. Livres : `BookSeriesService` + `BooksCollectionCache` ; le hub Livres réutilise le cache s’il est frais.

### Caches mémoire

- `InventoryService` : TTL 10 min, cache global et cache par catégorie. `invalidateCategory` marque la catégorie stale, retire ses lignes du cache global, laisse les autres catégories.
- Tant qu’une catégorie est stale, `_fetchAll` ne sert pas le cache global.
- `CollectionRefresh.bump(category:)` : invalide seulement cette catégorie ; si `book`, aussi séries, volumes et `BooksCollectionCache`.
- `bump()` sans catégorie : purge inventaire, favoris, livres, et préfixes `SupabaseReadCache` (`my_groups:`, `group_members:`, `friendships:`, `profile_privacy:`, `card_meta:`, `collection_items_cat:`).
- `BooksCollectionCache` : bundle hub Livres, 10 min. `markStale` garde les entrées mais force le prochain chargement.
- `SupabaseReadCache` : TTL 10 min + dédoublonnage in-flight.
- `CollectionLocalCache` : dernier état local (mémoire puis SharedPreferences) pour l’hors-ligne.
- Autres : BGG 30 j local, RAWG / recherche BGG 15 min, Google Books 24 h, profil 10 min, flux amis 8 min.

Beaucoup d’écrans appellent encore `bump()` global (fiche objet, grilles, files, imports). Les ajouts livres / film / jeu vidéo récents passent une catégorie.

### Realtime et notifications

- Realtime Supabase : `BoardgameShelfSyncService`, canal `boardgame-shelf-$uid`, UPDATE `profiles`, démarré depuis la pièce JdS.
- Notifications : polling `NotificationService` toutes les 5 min, pause si l’app est masquée.
- `CollectionRefresh` est un `ChangeNotifier` local, pas un canal Realtime.
- Reprise images PWA : `visibilitychange` via `package:web`.

## API externes et routage

URL Worker : `https://paloma-catalog-proxy.kilian-ury.workers.dev` (`lib/config/catalog_proxy_config.dart`). Si l’URL était vide, repli Edge `catalog-proxy`.

### Cloudflare `paloma-catalog-proxy.js`

GET `/?url=` uniquement. Injecte les secrets côté Worker. Cache JSON 10 min ; BGG 5 min. Un retry 800 ms sur 429 Discogs / Google. Images : seulement `uploads.mangadex.org`.

Hôtes JSON : MangaDex, iTunes, Google Books, Open Library, BoardGameGeek, Geekdo, Discogs, TMDB, Rebrickable, SWU-DB.

Côté Dart Web :

- `catalogApiUri` : Discogs, TMDB, Rebrickable, SWU-DB (clés retirées de l’URL client).
- `buildCatalogProxyUri` : BGG XML / galerie, et imports `steamcommunity.com` — **ce dernier hôte n’est pas dans l’allowlist Worker**.
- `proxiedCatalogUri` : MangaDex, iTunes livres, Google Books, et quelques couvertures.

### Edge Functions Supabase

- `rawg-api` : recherche / populaires jeux vidéo, fusion RAWG + Steam. Utilisée dès que Supabase est configuré, Web et natif.
- `bgg-api` : BGG JSON (search, hot, thing, images, collection, prices). Encore utilisée pour les prix Web et comme repli si Cloudflare est absent. Avec le Worker actif, le XML BGG Web passe par Cloudflare.
- `riftscribe-proxy` : Riftbound sur Web (`riftscribe.gg`).
- `catalog-proxy` : ancien proxy CORS, allowlist plus courte, repli seulement.

### Directes, avec repli

| Catalogue | Route | Repli / garde |
|---|---|---|
| MusicBrainz + Cover Art Archive | Direct | `MusicbrainzGate` 1 req/s ; échec Discogs ne bloque pas l’UI |
| TCGdex (Pokémon) | Direct | Logos seulement si l’API fournit l’URL ; pokemontcg.io seulement pour un id de set numéroté |
| Scryfall, YGOProDeck, Lorcast, OPTCG, DeckPlanet, Digimon, Altered | Direct | CORS annoncé OK côté services |
| Open Library | Direct | Timeout court ; photos auteur coupées sur Web |
| iTunes films | Direct, même sur Web | Repli si TMDB absent |
| Wiki Lego Fandom | Direct | Si Rebrickable indisponible |
| AniList GraphQL | Direct | Cooldown 2 min après timeout |
| Nominatim, iNaturalist, Wikidata | Direct | Cats lab / journal |
| Steam store | Direct | Aussi fusionné dans `rawg-api` |

Natif : les catalogues à clé lisent `.env` local. Web : la clé ne doit pas partir dans le bundle.

Images Web : MangaDex via le proxy ; plusieurs CDN via `wsrv.nl` ; le reste selon `web_image_proxy.dart`.

## Build et déploiement

- **GitHub Pages** : push `main` → `scripts/write_ci_env.sh` (3 clés) → `flutter build web --base-href /CollectionApp/` → Pages. Service worker retiré.
- **Vercel** : `scripts/build-web.ps1` remplace temporairement `.env` par la liste blanche, build, restaure `.env`, puis `scripts/sync-web-deploy.ps1` recopie `build/web` vers `web_deploy/` et réécrit `web_deploy/assets/.env` avec `SUPABASE_URL`, `SUPABASE_ANON_KEY`, `GOOGLE_BOOKS_API_KEY` seulement. `vercel.json` sert `web_deploy/` sans rebuild.
- Garde-fou : vérifier les 3 clés après sync. Ne jamais committer le `.env` racine.
- Worker : modification de `cloudflare/paloma-catalog-proxy.js` ⇒ redéploiement manuel Cloudflare avant push.
- `web/index.html` désenregistre les service workers au boot. Mise à jour Web via `version.json`.

## Docs existantes

| Fichier | Avis |
|---|---|
| `README.md` | Garder, puis rafraîchir : setup encore utile, déploiement et hubs incomplets. |
| `SUMMARY.md` | Obsolète (juin 2026, comptes de fichiers et routes faux). Supprimer ou archiver une fois `docs/FEATURES.md` relu. |
| `ARCHITECTURE.md` (racine) | Obsolète (audit 2 juin 2026, ~1200 lignes). Supprimer ou archiver ; la carte à jour est ce fichier. |
| `docs/FEATURE_MAP.md` | Checklist produit encore lisible, mais antérieure aux hubs Cartes / Livres / mur vinyles. Archiver pour éviter deux vérités. |
| `docs/STATE_OF_PROJECT.md` | Handoff quota novembre 2026. Historique : archiver, ne plus charger en session. |
| `docs/NOV10_CHECKLIST.md` | Smoke du 10 novembre 2026. Historique : archiver. |
| `docs/QA_MUSIC_MANUAL.md` | QA musique avant le mur de vinyles. À réécrire ou archiver. |
