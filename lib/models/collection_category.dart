import 'package:flutter/material.dart';

enum CollectionCategory {
  boardgame,
  book,
  card,
  car,
  stamp,
  coin,
  media,
  lego,
  watch,
  videogame,
  movie,
  wildlife,
  restaurant,
  tech,
  miniature,
  sneaker,
  perfume,
  spirit,
  figure,
  custom;

  /// Valeur stockée en base (`animal` pour la catégorie Nature / Pokédex).
  String get dbValue => switch (this) {
        CollectionCategory.wildlife => 'animal',
        _ => name,
      };

  String get label => switch (this) {
        CollectionCategory.boardgame => 'Jeux de société',
        CollectionCategory.book => 'Livres',
        CollectionCategory.card => 'Cartes',
        CollectionCategory.car => 'Voitures',
        CollectionCategory.stamp => 'Timbres',
        CollectionCategory.coin => 'Monnaies',
        CollectionCategory.media => 'Vinyles / CD',
        CollectionCategory.lego => 'Lego & maquettes',
        CollectionCategory.watch => 'Montres',
        CollectionCategory.videogame => 'Jeux vidéo',
        CollectionCategory.movie => 'Films (physique)',
        CollectionCategory.wildlife => 'Animaux observés',
        CollectionCategory.restaurant => 'Restaurants',
        CollectionCategory.tech => 'High-Tech',
        CollectionCategory.miniature => 'Warhammer & miniatures',
        CollectionCategory.sneaker => 'Sneakers',
        CollectionCategory.perfume => 'Parfums',
        CollectionCategory.spirit => 'Spiritueux',
        CollectionCategory.figure => 'Figurines & statues',
        CollectionCategory.custom => 'Collection perso',
      };

  String get description => switch (this) {
        CollectionCategory.boardgame => 'Jeux de plateau & société',
        CollectionCategory.book => 'Manga, BD, romans, essais…',
        CollectionCategory.card => 'Pokémon, Magic, Panini…',
        CollectionCategory.car => 'Kilométrage, entretien, carnet',
        CollectionCategory.stamp => 'Pays, atelier, tirage',
        CollectionCategory.coin => 'Pays, atelier, tirage',
        CollectionCategory.media => 'Vinyle, CD, cassette',
        CollectionCategory.lego => 'Sets, boîte, montage',
        CollectionCategory.watch => 'Montres & bracelets',
        CollectionCategory.videogame => 'Jeux console & PC',
        CollectionCategory.movie => 'Blu-ray, DVD, coffrets',
        CollectionCategory.wildlife => 'Carnet Pokédex · iNaturalist',
        CollectionCategory.restaurant => 'Journal culinaire & carte',
        CollectionCategory.tech => 'Audio, gaming, GSM, TV & garanties',
        CollectionCategory.miniature => '40k, AoS, peinture, armées',
        CollectionCategory.sneaker => 'Marques, pointures, colorways',
        CollectionCategory.perfume => 'Flacons, concentrations, notes',
        CollectionCategory.spirit => 'Whisky, rhum, gin, dégustations',
        CollectionCategory.figure => 'Hot Toys, Nendoroid, statues…',
        CollectionCategory.custom => 'Type personnalisé',
      };

  IconData get icon => switch (this) {
        CollectionCategory.boardgame => Icons.casino,
        CollectionCategory.book => Icons.menu_book,
        CollectionCategory.card => Icons.style,
        CollectionCategory.car => Icons.directions_car,
        CollectionCategory.stamp => Icons.local_post_office,
        CollectionCategory.coin => Icons.paid,
        CollectionCategory.media => Icons.album,
        CollectionCategory.lego => Icons.extension,
        CollectionCategory.watch => Icons.watch,
        CollectionCategory.videogame => Icons.sports_esports,
        CollectionCategory.movie => Icons.movie,
        CollectionCategory.wildlife => Icons.pets,
        CollectionCategory.restaurant => Icons.restaurant,
        CollectionCategory.tech => Icons.devices_other_rounded,
        CollectionCategory.miniature => Icons.sports_martial_arts_outlined,
        CollectionCategory.sneaker => Icons.directions_walk_rounded,
        CollectionCategory.perfume => Icons.spa_outlined,
        CollectionCategory.spirit => Icons.liquor_outlined,
        CollectionCategory.figure => Icons.toys_outlined,
        CollectionCategory.custom => Icons.folder_special_outlined,
      };

  Color get color => switch (this) {
        CollectionCategory.boardgame => Colors.orange,
        CollectionCategory.book => const Color(0xFF00A896),
        CollectionCategory.card => const Color(0xFFE65100),
        CollectionCategory.car => Colors.blue,
        CollectionCategory.stamp => Colors.brown,
        CollectionCategory.coin => Colors.amber,
        CollectionCategory.media => Colors.teal,
        CollectionCategory.lego => Colors.red,
        CollectionCategory.watch => Colors.blueGrey,
        CollectionCategory.videogame => Colors.green,
        CollectionCategory.movie => Colors.pink,
        CollectionCategory.wildlife => const Color(0xFF39FF14),
        CollectionCategory.restaurant => const Color(0xFFD84315),
        CollectionCategory.tech => const Color(0xFF3949AB),
        CollectionCategory.miniature => const Color(0xFF2E7D32),
        CollectionCategory.sneaker => const Color(0xFF1565C0),
        CollectionCategory.perfume => const Color(0xFF8E24AA),
        CollectionCategory.spirit => const Color(0xFF6D4C41),
        CollectionCategory.figure => const Color(0xFFC62828),
        CollectionCategory.custom => Colors.blueGrey,
      };

  bool get supportsBggSearch => this == CollectionCategory.boardgame;

  bool get supportsOpenLibrarySearch => this == CollectionCategory.book;

  bool get usesMetadataForm => switch (this) {
        CollectionCategory.card ||
        CollectionCategory.car ||
        CollectionCategory.stamp ||
        CollectionCategory.coin ||
        CollectionCategory.media ||
        CollectionCategory.lego ||
        CollectionCategory.watch ||
        CollectionCategory.videogame ||
        CollectionCategory.movie ||
        CollectionCategory.wildlife ||
        CollectionCategory.restaurant ||
        CollectionCategory.tech ||
        CollectionCategory.miniature ||
        CollectionCategory.sneaker ||
        CollectionCategory.perfume ||
        CollectionCategory.spirit ||
        CollectionCategory.figure =>
          true,
        _ => false,
      };

  static CollectionCategory fromDbValue(String value) {
    if (value == 'manga') return CollectionCategory.book;
    if (value == 'wildlife' || value == 'animal') {
      return CollectionCategory.wildlife;
    }

    return CollectionCategory.values.firstWhere(
      (c) => c.dbValue == value,
      orElse: () => CollectionCategory.boardgame,
    );
  }

  /// Masquées du menu principal (données existantes conservées en base).
  static const Set<CollectionCategory> hiddenFromMenu = {
    CollectionCategory.car,
    CollectionCategory.stamp,
    CollectionCategory.coin,
    CollectionCategory.custom,
  };

  /// Lab : réactivables dans Gestion des collections.
  static const Set<CollectionCategory> labCategories = {
    CollectionCategory.watch,
    CollectionCategory.tech,
    CollectionCategory.wildlife,
    CollectionCategory.restaurant,
  };

  static List<CollectionCategory> get menuValues =>
      CollectionCategory.values
          .where((c) => !hiddenFromMenu.contains(c))
          .toList();

  /// Hub « focus » : menu sans les catégories lab.
  static List<CollectionCategory> get focusMenuValues =>
      menuValues.where((c) => !labCategories.contains(c)).toList();

  /// Catégories actives par défaut (hub « focus »).
  static Set<CollectionCategory> get defaultActive => focusMenuValues.toSet();

  String countSummary(int total) {
    if (total == 0) return 'Vide';
    final unit = switch (this) {
      CollectionCategory.boardgame => ('jeu', 'jeux'),
      CollectionCategory.book => ('livre', 'livres'),
      CollectionCategory.card => ('carte', 'cartes'),
      CollectionCategory.car => ('voiture', 'voitures'),
      CollectionCategory.stamp => ('timbre', 'timbres'),
      CollectionCategory.coin => ('pièce', 'pièces'),
      CollectionCategory.media => ('album', 'albums'),
      CollectionCategory.lego => ('set', 'sets'),
      CollectionCategory.watch => ('montre', 'montres'),
      CollectionCategory.videogame => ('jeu vidéo', 'jeux vidéo'),
      CollectionCategory.movie => ('film', 'films'),
      CollectionCategory.wildlife => ('espèce', 'espèces'),
      CollectionCategory.restaurant => ('resto', 'restos'),
      CollectionCategory.tech => ('appareil', 'appareils'),
      CollectionCategory.miniature => ('miniature', 'miniatures'),
      CollectionCategory.sneaker => ('paire', 'paires'),
      CollectionCategory.perfume => ('flacon', 'flacons'),
      CollectionCategory.spirit => ('bouteille', 'bouteilles'),
      CollectionCategory.figure => ('figurine', 'figurines'),
      CollectionCategory.custom => ('objet', 'objets'),
    };
    if (total == 1) return '1 ${unit.$1}';
    return '$total ${unit.$2}';
  }
}
