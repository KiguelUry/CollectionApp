# Paloma — Carte des fonctionnalités

Document de référence produit. **Ne pas casser** le niveau Livres / Jeux de société : les autres cats héritent de leurs patterns.

Dernière MAJ : 2026-12-09 · Marque : **Paloma** (ex-Collectingo).

---

## 1. Global (toutes / presque toutes les catégories)

| Feature | Notes |
|--------|--------|
| Hub catégories + focus / lab | Préférences hub |
| Collection unifiée (grille, filtres, tags, lieux, holder) | `InventoryService` |
| Fiche objet | Note, avis, prix, condition, tags, prêt, vente |
| Wishlist | Promote « Je l’ai », partage optionnel |
| Amis + Échos (activité) | Feed groupé 5 j / type |
| Groupes + soirée JdS | Items partagés |
| Prêts + rappels in-app | Badge « À récupérer », Mes prêts |
| Échanges (prêts / doublons / à vendre) | |
| Stats | Dashboard global |
| Insights hub | Garanties, prêts >30 j, TCG |
| Listes perso | Drawer « Mes listes », cross-cat |
| Export CSV / partage | Par catégorie possible |
| Notifications in-app | Cloche (9 types) |
| Profil / trophées / vitrine | |
| Historique modifs | |
| Imports externes | BGG, Letterboxd ZIP, Discogs, Steam, AniList |
| Prompt 1ʳᵉ visite import | Collection vide |

---

## 2. Par catégorie (existant)

### Jeux de société ★★★★★ (référence)
BGG search · discover · extensions · **parties + scores** · shake / finger pick · soirée groupe · forum · market / wishlist budget · import BGG · suggestions wishlist amis · notes amis.

### Livres ★★★★ (référence)
Séries / volumes · ISBN · Open Library / Google Books · AniList / MangaDex · pile / trous · discover · lu/non lu · import AniList.

### Cartes / TCG ★★★
Multi-API (Pokémon, MTG, YGO…) · sets · complétion · recherche · **pas** d’import bulk type BGG · discover social encore faible.

### Films ★★★
TMDB · Letterboxd ZIP/CSV · discover · wishlist.

### Jeux vidéo ★★★
RAWG · Steam import · ranking · feed amis · discover.

### Vinyles / CD ★★★
Discogs · EAN · valeur marché · import username · albums par artiste.

### Lego ★★
Rebrickable search · metadata set · **pas** import bulk / market riche.

### High-Tech / Montres ★ Lab
Saisie manuelle · garanties (tech) → insights.

### Animaux / Restos ★ Lab
iNaturalist + carte · Nominatim + carte / visites.

### Masquées
Voitures, timbres, monnaies · metadata only.

---

## 3. Propre à une cat vs global

### Doit rester métier (ne pas forcer partout)
| Feature | Cat |
|---------|-----|
| Parties + grille de scores | JdS |
| Finger Team Pick / filtres joueurs-durée BGG | JdS |
| Forum JdS | JdS |
| Séries / volumes / ISBN | Livres |
| Complétion sets + grading | TCG |
| Garanties | Tech |
| Carte + taxonomie / iNat | Wildlife |
| Carte + visites | Restos |

### Patterns à traiter comme **globaux** (industrialiser)
Découvrir · import catalogue · market / budget wishlist · tirage « quoi choisir » · notes / suggestions amis · scan code-barres · progression / complétion.

---

## 4. Idées neuves (à trancher **quand** on travaille la cat)

Pas de backlog figé ici : on invente au moment du chantier catégorie.

Exemples possibles :
- JV : sessions / heures (≠ scores JdS)
- Films : vu / à voir / support
- TCG : trade / desiderata amis
- Lego : % monté
- Restos : « où manger ce soir »
- Tech : notif fin de garantie

---

## 5. Matrice gaps (focus)

| | JdS | Livres | Cartes | Films | JV | Media | Lego |
|--|-----|--------|--------|-------|-----|-------|------|
| Discover | ✅ | ✅ | ✅ | ✅ | ✅ | ✅ | ✅ |
| Import | ✅ | ✅ | ❌ | ✅ | ✅ | ✅ | ❌ |
| Market | ✅ | ❌ | ❌ | ❌ | ❌ | ✅ | ❌ |
| Stats dédiées | ◐ | ◐ | ✅ | ❌ | ✅ | ❌ | ❌ |

---

## 6. Où on en est (stratégie)

| Chantier | État |
|----------|------|
| Paquet A imports (ZIP, reprise, prompts) | **Fait** |
| Scale client P0 (cache, fetch cat, range, caps) | **Fait** (largement) |
| Features prêts / listes / soirée / Échos polish | **Fait** |
| Doublons post-import | **Fait** (écran + offre post-import + drawer / hub) |
| Suggestions wishlist hors JdS | **Fait** (films / media / JV / livres + bannière wishlist livres) |
| Profil ami utile (diff / wishlist commune) | **Fait** (commun / discover / wishlist croisée / à prêter) |
| Smoke Cartes (suggestions amis + complétion → set) | **Fait** (pack 1) |
| Desiderata TCG (chase / prêts amis, ids catalogue) | **Fait** |
| Smoke Lego (% monté + file À monter) | **Fait** (pack 1) |
| Lego montage vivant (tuiles + fiche) | **Fait** |
| Parité Cartes / Lego niveau Livres | Desiderata + montage OK ; import bulk plus tard |
| Scale hard (CDN, imports serveur, push OS, i18n, monétisation) | Plus tard |

**Principe :** nouvelles features métier → **au fil du smoke d’une catégorie**, pas en avance spéculative.
