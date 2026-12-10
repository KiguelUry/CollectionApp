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

### Cartes / TCG ★★★★
Multi-API · sets · complétion · **Desiderata amis** · **import CSV** (Dragon Shield / TCGPlayer…) · suggestions wishlist.

### Films ★★★★
TMDB · Letterboxd · **vu / à voir / à revoir** (tuiles + fiche + file hub) · discover.

### Jeux vidéo ★★★★
RAWG · Steam · **statut + %** · **heures / sessions** · **file À jouer** · classement · discover.

### Vinyles / CD / Cassette ★★★★
**Hub signature** (disques actions + rails collection / spotlight) · Discogs + MusicBrainz · EAN → format · scan web · grille GSM **carrée** + puces JdS-like (note, lieu, format, couleur/pressage) · fiche **sleeve peek** · recherche **dédoublonnée** (master / N pressages) + **Voir l’artiste** · aperçu artiste (MB → pressages Discogs) · Découvrir **rails** (Récents / Tendances / Classiques / Niche) · écoutes / marché / tags / prêt.  
Plus tard : concerts (Songkick), IA optionnelle.

### Lego ★★
Rebrickable · **% monté** · file À monter · suggestions amis.

### Warhammer & miniatures ★★★ (nouveau)
Hub · **filtre univers réel** · faction · **points datasheet** · **listes d’armée** (limite + total) · **statut peinture** (tuiles + fiche + file) · suggestions amis.  
SQL cats : `schema_new_categories_2026_12.sql` · listes : `schema_user_lists.sql`.

### Sneakers ★★ (nouveau)
Hub · **filtre marque réel** · **usure DS/VNDS/portée** · **file Rotation** · pointure / colorway.

### Parfums ★★ (nouveau)
Hub · **filtre concentration** (extrait / EDP·EDT / décants) · notes olfactives · volume.

### Spiritueux ★★ (nouveau)
Hub · **filtre type** · **bouteilles ouvertes** + **carnet dégustation** (notes + /5, fiche + file).

### Figurines ★★ (nouveau)
Hub · **filtre ligne** (Hot Toys, Nendoroid…) · personnage / échelle.

### High-Tech / Montres ★ Lab · Animaux / Restos ★ Lab
### Masquées
Voitures, timbres, monnaies · metadata only.

---

## 3. Propre à une cat vs global

| Feature | Cat |
|---------|-----|
| Parties + scores / Finger pick / Forum | JdS |
| Séries / volumes / ISBN | Livres |
| Complétion sets + Desiderata | TCG |
| % monté | Lego |
| Statut peinture · listes d’armée / points | Miniatures |
| Vu / à voir | Films |
| Heures / sessions · file À jouer | JV |
| Garanties | Tech |

---

## 4. Idées (au fil du smoke)

- JV : sessions / heures ✅ · Films : vu / à voir ✅  
- Miniatures : listes d’armée / points ✅  
- Sneakers : alertes prix (plus tard)  
- Spiritueux : carnet dégustation ✅ (file ouvertes)  

---

## 5. Matrice gaps (focus)

| | JdS | Livres | Cartes | Films | JV | Media | Lego | Mini |
|--|-----|--------|--------|-------|-----|-------|------|------|
| Discover | ✅ | ✅ | ✅ | ✅ | ✅ | ✅ | ✅ | ✅ |
| Import | ✅ | ✅ | ✅ CSV | ✅ | ✅ | ✅ | ❌ | ❌ |
| Market | ✅ | ❌ | ❌ | ❌ | ❌ | ✅ | ❌ | ❌ |
| Métier fort | ✅ | ✅ | ✅ | ✅ | ✅ | ✅ | ✅ | ✅ |

---

## 6. Où on en est

| Chantier | État |
|----------|------|
| Features prêts / listes / soirée / Échos / doublons | **Fait** |
| Desiderata TCG + Lego montage | **Fait** |
| Nouvelles cats (mini / sneaker / perfume / spirit / figure) | **Fait** + deepen hubs/filtres |
| SQL contrainte `category` + user_lists | **Fait** (côté Supabase) |
| Catalogues API / imports bulk nouvelles cats | Plus tard |
| Scale hard | Plus tard |

**Principe :** nouvelles features métier → **au fil du smoke d’une catégorie**.
**Ops :** exécuter `supabase/schema_new_categories_2026_12.sql` avant d’ajouter des objets dans les nouvelles cats.
