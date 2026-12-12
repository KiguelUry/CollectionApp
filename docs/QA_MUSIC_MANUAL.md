# QA manuelle — Musique (depuis ~lundi 8 déc. 2026)

Checklist **clic par clic** pour valider le polish hub / fiche / journal / tiers / scan, plus scénarios **anti-quota**.

**Surfaces :** Pages web (deploy `main`) **et** APK/GSM pour caméra + orbit étroit.  
**Compte :** le tien, avec quelques albums owned (idéalement ≥2 formats + ≥1 favori).  
**Durée cible :** 45–60 min musique + 10–15 min smoke hors musique.

Cocher au fil de l’eau : `[ ]` → `[x]`.

---

## Prérequis

- [ ] Ouvrir l’app (Pages ou build local) et se connecter
- [ ] Accueil catégories = tuiles (pas le drawer pour la musique)
- [ ] Avoir au moins : 1 vinyle, 1 CD si possible, 1 album avec ID Discogs

---

## A — Hub « Vinyles & musique »

### A1. Ouvrir le hub

1. Accueil → cliquer la tuile **Vinyles / CD**
2. Header attendu : **Vinyles & musique**
3. Body : orbit (ou grille 2×2 si écran très étroit)

- [ ] Hub s’affiche sans erreur
- [ ] Disque central + label **Ma collection**
- [ ] 4 actions : **Wishlist** · **Découvrir** · **Chercher** · **Import**

### A2. Orbit / covers

- [ ] Les 4 disques d’action n’ont **pas tous la même pochette** (si ta collection a ≥2 covers)
- [ ] Si tu as plus de CD que de vinyles : morph **CD** (argenté) visible sur le hero ou certains satellites
- [ ] Spin + léger glow OK ; pas de freeze

### A3. Blocs sous l’orbit (pas de rails horizontales)

Scroll vers le bas :

- [ ] Bande **stats** (Albums / Vinyles / CD / Favoris / Écoutes…)
- [ ] Carte **Cette semaine** (artiste + **Ouvrir l’album**)
- [ ] Section **Journal** avec **Ouvrir** + jusqu’à **2–3 cartes** (RS / Award / Live) ou texte vide clair
- [ ] **Favoris** et/ou **Écoutés récemment** si données
- [ ] Raccourcis : **Découvrir** · **À écouter** · **Listes** · **Journal**
- [ ] **Pas** de bande « Dans ta collection » / « Coup de projecteur » en scroll horizontal

### A4. Navigation orbit

| Clic | Attendu |
|------|---------|
| Disque central **Ma collection** | Écran **Tous les albums** (tabs Collection / Wishlist) |
| **Wishlist** | Même écran, onglet Wishlist, titre type **Wishlist musique** |
| **Découvrir** | **Découvrir des albums** |
| **Chercher** | Bottom sheet recherche |
| **Import** | Sheet **Import Discogs** |

- [ ] Les 5 chemins ci-dessus OK

---

## B — Favoris (régression critique)

1. Hub → **Ma collection**
2. Sur une tuile album, taper le **cœur** (favori)
3. Revenir (back) au hub, puis rouvrir **Ma collection**
4. Tirer pour refresh si besoin

- [ ] Le favori **reste** après rechargement
- [ ] Le retirer → reste retiré après refresh

---

## C — Collection : filtres format

1. **Ma collection** → barre chips sous le header

- [ ] Chip **Tous** toujours visible
- [ ] **Vinyle / CD / K7** : un chip n’apparaît **que** si tu possèdes ≥1 album de ce format (hors wishlist)
- [ ] Filtrer Vinyle → seuls les vinyles
- [ ] Chip **Par artiste** bascule le groupement

---

## D — Découvrir (ajout in-place)

1. Hub → **Découvrir**
2. Changer de format (chips Vinyle/CD/K7) si besoin
3. Taper une couverture

- [ ] Dialog d’ajout s’ouvre **sur place** (pas de push vers un nouvel écran Home vide)
- [ ] Confirmer l’ajout → snackbar type « … ajouté »
- [ ] Tu restes sur Découvrir
- [ ] Back → hub ; **Ma collection** → l’album est là

---

## E — Chercher / scan

1. Hub → **Chercher**

### E1. Recherche texte

- [ ] Artiste ≥2 caractères **ou** titre → résultats
- [ ] Bouton **Voir l’artiste** (si artiste rempli) → fiche artiste

### E2. Scan / EAN / catno

1. Dans la sheet → **Scanner un code-barres…**
2. Titre sheet : **Code-barres / EAN / n° catalogue**

**PC web (largeur ≥ ~720 px) :**

- [ ] Saisie manuelle mise en avant (autofocus)
- [ ] Bouton **Coller** fonctionne (presse-papiers avec un EAN)
- [ ] **Essayer la caméra quand même** affiche la preview (si permission)
- [ ] Saisir un n° catalogue type `ABCS 1502` → lookup ou message clair (pas crash)

**GSM / web étroit :**

- [ ] Preview caméra ; cadrer l’EAN 1D sous le boîtier
- [ ] Photo « Analyser » : sur **web** → message « saisis l’EAN » ; sur **APK** → décodage possible

---

## F — Fiche album

Ouvrir un album owned (hub Favoris, collection, ou **Cette semaine** → **Ouvrir l’album**).

### F1. Tracklist

- [ ] Bloc **Pistes** **sous** l’artiste (pas un bento violet « Pistes »)
- [ ] Liste des titres Discogs (si ID Discogs)
- [ ] Cœur par piste → reste après back + réouverture fiche

### F2. Écoutes + file

1. Ouvrir le bento **Écoutes**
2. Dropdown **File d’écoute** → **À écouter**
3. Hub → raccourci **À écouter** → l’album y est
4. Remettre **Écouté** ou taper **Je viens d’écouter**

- [ ] Disparaît de la file **À écouter**
- [ ] Compteur / dernière écoute mis à jour

### F3. Marché

1. Bento **Valeur du marché** (Argus Discogs)

- [ ] Soit prix Min / Médian / Max
- [ ] Soit message sans annonces + **Have / Want** si dispo
- [ ] Bouton ouvrir Discogs OK

### F4. Prêt + meta

- [ ] Bento **Prêt** accent **teal** (pas bleu fort)
- [ ] Chip tuile **État** (grille collection) → sheet **État du pressage** (sillon / pochette) → **Enregistrer** → chip affiche genre `VG+/NM`

---

## G — Artiste

1. Hub → carte **Cette semaine** (tap hors bouton album) **ou** Chercher → **Voir l’artiste**

- [ ] Écran artiste charge (bio / albums)
- [ ] Badge **RS #…** si album dans le Top 500
- [ ] Taper un album → fiche ou ajout selon le contexte

---

## H — Journal musique

1. Hub → **Journal** (teaser **Ouvrir** ou raccourci)

- [ ] Titre **Journal musique**
- [ ] Cartes typées : Rolling Stone / Award / Concert (selon données)
- [ ] Concert → lien **Setlist.fm** si artiste connu
- [ ] Sans `TICKETMASTER_API_KEY` : bandeau MusicBrainz ; avec clé : plus de dates Ticketmaster
- [ ] AppBar refresh recharge sans crash

**Ne pas spam-refresh** (voir section Quotas).

---

## I — Mes listes / Tier list

1. Hub → **Listes** **ou** drawer → **Mes listes**
2. FAB → **Tier list** → nommer → **Créer**
3. Ouvrir la liste

- [ ] Rangées S–D (ou custom)
- [ ] Plateau bas : chips catégories + miniatures
- [ ] **Maintien long** sur une mini → glisser dans une rangée
- [ ] Tap sur le label de rangée → **Renommer**
- [ ] AppBar **playlist_add** → ajouter une rangée (max 10)
- [ ] Long-press label rangée → supprimer (sauf dernière)

---

## J — Import Discogs (smoke)

1. Hub → **Import** → pseudo Discogs → **Importer la collection**

- [ ] Progress / résultat sans crash
- [ ] (Optionnel) ne pas re-importer un gros compte en boucle (quota Discogs)

---

## K — Smoke hors musique (~10–15 min)

Parcours express depuis l’accueil :

| Cat | Clic | Check |
|-----|------|-------|
| Films | hub → **À voir** | file s’ouvre |
| JV | hub → file / backlog | s’ouvre |
| Lego | progression montage | visible |
| Warhammer | filtre univers / paint | OK |
| TCG | Desiderata / completion | pas de crash |
| Drawer | **Mes listes** · prêts | OK |
| Social | **Échos** | cartes OK |

- [ ] Smoke hors musique OK (noter les fails)

---

## L — Quotas & perf (obligatoire)

### L0. Ordre de grandeur (référence)

**1 ouverture hub + 1 ouverture Journal** (~20 albums, ~12 artistes, clés Discogs + Ticketmaster) :

| Source | Appels approx. |
|--------|----------------|
| Supabase (média) | ~1 (cache 10 min) |
| Discogs (discover hub) | ~1 |
| Wikidata SPARQL | ~20–30 (**×2** : teaser hub + journal) |
| Ticketmaster | ~16–24 (**×2** idem) |
| MusicBrainz events | 0 si TM on ; sinon ~8–16 + délai 1,1 s/artiste |

**Hotspot :** le teaser hub appelle déjà un `loadFeed` complet ; ouvrir le Journal **refait** le même travail **sans cache**.

### L1. Tests anti-abus (à faire **une fois**, calmement)

| # | Démarche | Succès | Échec quota |
|---|----------|--------|-------------|
| L1 | Hub → pull-to-refresh **2×** seulement | Charge OK | 429 Discogs / SPARQL timeout / TM 429 |
| L2 | Hub (attendre fin load) → Journal **1×** | Fil peuplé | Erreurs réseau en rafale |
| L3 | Journal → refresh AppBar **1×** max | OK | Même symptômes |
| L4 | Découvrir → back → Découvrir **2×** | 4 recherches Discogs/open | Blocage Discogs |
| L5 | Ouvrir **1** fiche marché (pas Stats « valeur musique » globale) | Have/want ou prix | Timeout |
| L6 | Scan / coller **le même** EAN 2× max | Lookup OK | — |

**Interdit pendant la session QA :** spam refresh hub×5, ouvrir Stats → estimation marché **tous** les albums, rafale barcode×10.

### L2. Ce qu’il faudra corriger après QA (opti)

À traiter en follow-up code (pas bloquant pour cocher la QA fonctionnelle) :

1. **Cache journal** — mémoïser `MediaJournalService.loadFeed` (TTL ~10–30 min) partagé hub teaser + écran Journal
2. **Throttle Wikidata / Ticketmaster** — délai entre artistes (comme MB 1,1 s) + plafond plus bas sur le teaser hub
3. **Teaser léger** — `loadTeaser` ne doit pas rejouer un feed `maxPerSource: 24` ; cap artiste/concerts plus bas
4. **Discogs** — file d’attente / backoff 429 sur discover, artist enrich (12 GETs parallèles), market fallback
5. **Stats** — ne jamais lancer `fetchMusicMarketValueEstimate` sur toute la collection sans confirmation + batch limité
6. **MusicBrainz** — éviter N HEAD Cover Art Archive par résultat de search quand Discogs off

Fichiers concernés : [`lib/services/media_journal_service.dart`](../lib/services/media_journal_service.dart), [`lib/widgets/media_hub_body.dart`](../lib/widgets/media_hub_body.dart), [`lib/services/discogs_service.dart`](../lib/services/discogs_service.dart), [`lib/services/collection_stats_service.dart`](../lib/services/collection_stats_service.dart).

---

## M — Rapport de session (à remplir)

```
Date :
Surface : Pages / APK / les deux
OK :
KO (repro en 1–3 clics) :
Quotas (429 / lenteurs) :
Priorité fix :
```

---

## Référence commits (fenêtre « depuis lundi »)

Périmètre musique notable : hubs orbit, rails retirées, favoris hydrate, découvrir in-place, tracklist + cœurs, marché have/want, journal RS/Wikidata/TM/MB, tier drag, À écouter, grades Discogs, scan web Coller/caméra — commits du type `86df055` → `938450d` (voir `git log --since=2026-12-08 --oneline`).
