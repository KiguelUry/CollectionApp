# Paloma — Inventaire fonctionnel

Source : code réel (`lib/screens/`, `lib/widgets/`, `lib/services/`), décembre 2026. Une ligne par fonctionnalité. Maturité : **abouti** = hub et parcours métier dédiés ; **solide** = hub + files, encore appuyé sur la grille générique ; **basique** = surtout liste / métadonnées.

## Socle transverse

- **Auth** : splash, email/mot de passe, Google, Discord, liaison de comptes, reset mot de passe, finalisation du surnom OAuth, suppression de compte.
- **Accueil** : `CategorySelectionScreen` (« Collections »), salut, hubs, tiroir, stats, cloche de notifications, gestion des collections actives / ordre / lab.
- **Navigation Web/PWA** : historique custom (`PalomaWebBack`), en-tête Retour + Accueil, bannière hors-ligne, prompt de rechargement `version.json`.
- **Recherche globale** : champ « Rechercher un objet… » sur l’accueil, plus recherches catalogue par catégorie (ISBN, EAN, titre).
- **Collection vs wishlist** : même table `collection_items`, drapeau `is_wishlist` ; promotion « Je l’ai » ; grilles Collection / Wishlist.
- **Budget wishlist** : feuille Budget / Prix cible ; budget de complément des tomes manquants sur une série livre.
- **Localisation / rangement** : lieux, détenteur, foyers liés, filtre « Tous les lieux », historique des lieux.
- **Valeurs / doubles / ventes** : prix, état, panneau valeur marché, doublons, « À vendre », Hôtel des ventes / échanges, nettoyage des fiches en double.
- **Images** : collage presse-papiers, URL, compression avant Storage, file de covers, reprise au retour premier plan, covers custom de séries livres.
- **Fiche objet** : note, avis, tags, quantité, prêt, vente, personnalisation de cover, champs métier selon la catégorie.
- **Modifs / historique** : écran Modifs par catégorie (ajouts, lieux), 50 derniers événements.
- **Stats** : tableau de bord global et partage / export depuis les stats.
- **Listes perso** : listes classiques et tier lists S–D, transverses aux catégories.
- **Import / export** : BGG, Letterboxd, Discogs, Steam, AniList, CSV TCG ; export CSV / JSON compte ; partage texte / CSV / lien vitrine.
- **Notifications** : centre in-app (`app_notifications`), sondage 5 min, détail, offres groupées de retrait de groupe. Pas de push OS.
- **Realtime** : un seul canal, synchro LWW de l’armoire jeux (`profiles.boardgame_shelf_config`), démarré à l’ouverture de la pièce JdS.
- **Hors-ligne** : consultation locale si quota / réseau Supabase indisponible ; cache disque des derniers items.
- **Onboarding** : parcours première visite, ignorable.
- **Apparence** : thème, préférences d’affichage, grilles 3 colonnes par défaut sur mobile.

## Social et partage

- **Amis** : demandes, recherche de profils, Échos (flux, amis & groupes, demandes).
- **Profils** : profil perso et profil ami (`FriendCollectionScreen`), panthéon, favoris, confidentialité « qui voit quoi ».
- **Wishlist sociale** : wishlist d’un ami si partagée ; blocs « Amis qui l’ont » (livres, vinyles, jeux vidéo, films).
- **Groupes** : création, invitation, personnalisation, collection / wishlist / mur, règles et wanted de groupe, soirée jeux.
- **Retrait / départ** : retirer un objet du groupe (offre aux membres) ; quitter en `keep_mine`, `copy_all` ou `leave_none` ; suppression réservée au créateur.
- **Synchro groupe** : objets liés par `group_id` et `collection_item_groups` ; caches membres invalidés au départ.
- **Prêts** : prêter / rendre, demande de prêt, Mes prêts, badge tiroir, suivi dans Prêts & échanges.
- **Échanges** : onglet Échanges, desiderata TCG, marketplace de groupe.
- **Forum** : templates de score, règles communauté, contributeurs.
- **Notes d’amis** : notes et avis des amis sur le même objet catalogue ; recommandations.

## 1. Jeux de société — maturité : abouti

- Hub Ludothèque Interactive : caméras Table / Ludothèque, bento dernières parties, à sortir, prêts ou coups de cœur.
- **Écrans des parties** (issus de l’essai « 2.0 ») : historique (`GlobalPlayHistoryScreen`) avec séparation par mois, filtre « Joueurs » qui se déplie et bande des jeux (flèches sur grand écran). Page de partie : joueurs à la table dans la couleur de leur colonne (couleur au choix, confirmation avant de retirer des points saisis, règles dépliées dans la page, un seul bloc « Comment on gagne ? » mêlant conditions calculées avec les points (vertes dès qu’atteintes) et conditions à cocher écrites librement, liées par ET/OU et modifiables sur place ; une condition à points remplie désigne le gagnant, la coupe de la grille suit ces mêmes conditions, une victoire à cocher seule demande de le toucher dans le VS), pavé de points sur téléphone, face-à-face sobre, partie en pause, écran de fin. Les feuilles personnalisées, leurs conditions, les couleurs préférées et les groupes suivent le compte (`PartiesTrialStore` : `collection_items.metadata.parties_v2` et métadonnées utilisateur ; la partie en pause reste sur l’appareil) ; couleur d’équipe au choix ; photo de profil des joueurs reliés à un compte, pion coloré sinon. Amis de l’app proposés à l’ajout, coopératif à plusieurs équipes, duplication d’une feuille, couleur préférée par personne (conflit : « moi » puis l’ordre à la table), groupes gardés et tablées habituelles. Le classement de l’essai (podium, barre de victoires par joueur, records et moyennes pour un seul jeu choisi) suit les mêmes filtres et ouvre une fiche joueur. Ses cartes de parties montrent une étiquette par joueur ou par équipe (couleur, photo ou pion, score, gagnant). L’enregistrement reste celui d’avant : la page (`PlayV2TestPage`, ouverte par `openPlay`) rend la partie à l’écran appelant ; en modification, un champ non touché garde sa valeur (`mergePlayEdit`). « Enregistrer sans finir » garde une partie en cours. L’ancienne page reste accessible : Paramètres → Parties → « Ancien écran des parties » (par appareil). Le forum communautaire est partagé entre comptes (`supabase/schema_community_forum.sql`), repli sur l’appareil sinon; les identités joueurs sont relues sur le compte (`PlayerAliasService`, au plus toutes les 5 min).
- **Identités joueurs** : confirmation avant de lier, renommage des anciennes parties au choix (l’ancien nom redevient alors libre), annulation immédiate, recherche.
- Armoire Kallax en U (32 cases), portes, bois, vitrine d’étagère ; layout synchronisé.
- Table : surface, boîtes 3D, disposition Éventail / rangé, sablier, dés.
- Collection / wishlist, extensions liées au jeu parent, favoris.
- Catalogue BGG : recherche, grille, découverte par genre, import de collection.
- Parties : historique global, fiche de session, grille de scores, templates communauté.
- Parties sans grille : même bloc « Joueurs à la table » (équipes, « Qui commence ? ») et scène « VS » ; un tap sur une carte désigne le gagnant.
- Règles perso : lecture sur la fiche, éditeur plein écran (sections réordonnables, gras / couleur, images, aperçu, auto-sauvegarde) ; règles communauté (partagées via `community_posts`, repli local), à ajouter à la fiche depuis l’écran « Règles de la commu ».
- Tirage : « À quoi on joue ce soir ? » et jeu du doigt.
- Valeur marché (BoardGamePrices) et budget wishlist.
- Classement jeux de société.

## 2. Livres / Mangas / BD — maturité : abouti

- Hub bibliothèque : en cours, pile à lire, étagère, prochain tome, bientôt en librairie, ajouts récents.
- Étagère compacte : tomes 1 → dernier possédé, trous en pointillés, case `+ T.n`, reste en `+N`.
- Destinations hub : Ma collection, Wishlist, Pile à lire, Trous, Découvrir, Mes listes, Modifs. L’écran Hub Lecture existe encore, hors tuiles du hub.
- Suivi de lecture : lu / non lu, premier tome possédé non lu aligné sur la pile.
- Séries et tomes : dossier série, frise, grille, fiche auteur, resynchro catalogue sans écraser les stats.
- Sous-types : manga, BD, comics, roman, autre.
- Catalogues : Google Books, iTunes, Open Library, AniList, MangaDex ; scan ISBN.
- Import AniList ; covers custom ; « Amis qui l’ont » sur série / tome.
- Wishlist séries et one-shots ; budget pour compléter les tomes manquants.

## 3. Cartes TCG — maturité : abouti

- Hub : classeurs par univers, extensions & séries, cartes vedettes, sets en cours.
- Classeur : couverture, poches, vue feuilletable ou grille, éventail au survol, drag de rangement.
- Cartes vedettes épinglées sur la couverture de classeur.
- Navigateur d’extensions : Pokémon (TCGdex), Magic, Yu-Gi-Oh!, One Piece, Lorcana, Riftbound, Altered, SWU, Dragon Ball, Digimon.
- Autres sous-catégories : Topps, Panini, autre (univers en métadonnée).
- Complétion par set / univers, calculée depuis la collection locale.
- Desiderata : wishlist ami ↔ collection.
- Recherche catalogue toutes séries ; recherche rapide ; historique local.
- Import CSV Dragon Shield / TCGPlayer / générique.
- Logos de set uniquement depuis l’URL API ; pas d’URL TCGdex inventée.

## 4. Vinyles et musique — maturité : abouti

- Hub orbite : Ma collection, Wishlist, Découvrir, Chercher, Import.
- Mur d’accroches : arranger, accrocher, cimaise sur écran étroit ; layout local par compte.
- Fiche : pochette + disque qui sort (vinyle ou CD), tracklist, valeur Discogs.
- Files et suivi : À écouter, Écoutés récemment, Cette semaine, Favoris.
- Journal musique ; rails Découvrir ; Top 500 Rolling Stone.
- Aperçu artiste et albums de l’artiste.
- Catalogues : Discogs d’abord, repli MusicBrainz (1 req/s) ; scan EAN en direct (aperçu Web ouvert en HD, choix de l’objectif s’il y en a plusieurs, zoom 2× quand l’appareil le permet) (lecteur natif du navigateur, sinon ZXing sur le centre de l’image) ; bouton « Scanner » sur le hub, le format vient du code-barres ; un catalogue saturé est distingué d’un album introuvable, avec réessai du code.
- Token Discogs personnel (Paramètres) : recherches et scan sur le quota de l’utilisateur.
- Import Discogs par pseudo.
- Formats : vinyle, CD, cassette.

## 5. Jeux vidéo — maturité : solide

- Hub : Mes jeux, Wishlist, À jouer, Import Steam, Populaires, ajouts des amis, classement, PC & Steam, Consoles, Modifs.
- File À jouer / En cours ; statuts À jouer, En cours, Terminé, Abandonné.
- Classement personnel.
- Catalogue RAWG (+ Steam dans l’Edge Function) ; plateformes.
- Heures / sessions et pourcentage sur la fiche (métadonnées métier).
- « Amis qui l’ont ».
- Import bibliothèque Steam publique (XML ou CSV).

## 6. Films — maturité : solide

- Périmètre réel : **films physiques** (Blu-ray, DVD, Steelbook, coffrets). Pas de catalogue séries TV.
- Hub : Ma collection, Wishlist, À voir, Import Letterboxd, Découvrir, formats, Modifs.
- File À voir / À revoir ; statuts vu / à voir sur tuiles et fiche.
- Catalogue TMDB, repli iTunes.
- Import Letterboxd CSV / ZIP.
- « Amis qui l’ont ».

## 7. Lego et maquettes — maturité : basique à solide

- Hub : Tous les sets, Wishlist, À monter, Lego, Maquettes, Rechercher, Modifs.
- File À monter ; pourcentage de montage en métadonnée.
- Catalogue Rebrickable si clé disponible, sinon wiki Lego Fandom.
- Pas d’import bulk ; pas de pièce « salle » comparable à l’armoire, l’étagère ou le mur.

## Autres collections présentes dans le code

- **Miniatures** : hub manuel, listes d’armée, file À peindre — plus avancées que les autres cats secondaires.
- **Sneakers / Parfums / Spiritueux / Figurines** : hub manuel, filtres métier ; sneakers = file Rotation ; spiritueux = bouteilles ouvertes.
- **Lab** : Montres, High-Tech, Animaux (Pokédex + carte), Restaurants (recherche + carte). Entrée Montres / High-Tech = grille générique.
- **Masquées** : Voitures, Timbres, Monnaies, Collection perso.
- Écrans orphelins encore dans le dépôt : `InventoryManageScreen`, `ProfileEditScreen` (le profil vivant passe par `FriendCollectionScreen`).

## Maturité comparée

| Domaine | Niveau | Pourquoi |
|---|---|---|
| Jeux de société | Abouti | Pièce, table, parties, BGG |
| Livres | Abouti | Hub, étagère, séries, lecture |
| Cartes | Abouti | Classeurs, sets, complétion |
| Vinyles | Abouti | Mur, journal, Discogs |
| Jeux vidéo | Solide | Hub et files, grille encore centrale |
| Films | Solide | Hub et file À voir, films physiques seulement |
| Lego | Basique à solide | Hub + À monter, peu de métaphore spatiale |
| Autres cats | Basique à moyen | Listes et filtres, catalogues souvent manuels |
