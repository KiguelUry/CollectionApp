import 'package:flutter/material.dart';

enum CardSubcategory {
  pokemon,
  magic,
  yugioh,
  onepiece,
  lorcana,
  riftbound,
  altered,
  swu,
  dragonball,
  digimon,
  topps,
  panini,
  other;

  String get dbValue => name;

  /// Valeurs déjà autorisées par la contrainte `collection_items_subcategory_check`.
  /// Les univers ajoutés ensuite sont stockés en `other` + `metadata.card_universe`.
  static const schemaNativeValues = {
    'pokemon',
    'magic',
    'yugioh',
    'onepiece',
    'lorcana',
    'riftbound',
    'topps',
    'panini',
    'other',
  };

  /// Valeur écrite dans la colonne `subcategory` (sans migration SQL).
  String get storageDbValue =>
      schemaNativeValues.contains(dbValue) ? dbValue : CardSubcategory.other.dbValue;

  String get label => switch (this) {
        CardSubcategory.pokemon => 'Pokémon',
        CardSubcategory.magic => 'Magic',
        CardSubcategory.yugioh => 'Yu-Gi-Oh!',
        CardSubcategory.onepiece => 'One Piece',
        CardSubcategory.lorcana => 'Lorcana (Disney)',
        CardSubcategory.riftbound => 'Riftbound',
        CardSubcategory.altered => 'Altered',
        CardSubcategory.swu => 'Star Wars: Unlimited',
        CardSubcategory.dragonball => 'Dragon Ball Super',
        CardSubcategory.digimon => 'Digimon Card Game',
        CardSubcategory.topps => 'Topps',
        CardSubcategory.panini => 'Panini',
        CardSubcategory.other => 'Autre',
      };

  String get description => switch (this) {
        CardSubcategory.pokemon => 'Par bloc & série (TCGdex FR)',
        CardSubcategory.magic => 'Par bloc & série (Scryfall)',
        CardSubcategory.yugioh => 'Par ère & extension (YGOProDeck)',
        CardSubcategory.onepiece => 'Par type de booster (OPTCG)',
        CardSubcategory.lorcana => 'Par chapitre (Lorcast)',
        CardSubcategory.riftbound => 'Par extension (RiftScribe)',
        CardSubcategory.altered => 'Par extension (Altered Core)',
        CardSubcategory.swu => 'Par extension (SWU-DB)',
        CardSubcategory.dragonball => 'Par série (Fusion World)',
        CardSubcategory.digimon => 'Par booster (DigimonCard.io)',
        CardSubcategory.topps => 'Saisie manuelle — pas de catalogue',
        CardSubcategory.panini => 'Albums & stickers',
        CardSubcategory.other => 'Saisie manuelle',
      };

  IconData get icon => switch (this) {
        CardSubcategory.pokemon => Icons.catching_pokemon,
        CardSubcategory.magic => Icons.auto_fix_high,
        CardSubcategory.yugioh => Icons.auto_awesome,
        CardSubcategory.onepiece => Icons.sailing,
        CardSubcategory.lorcana => Icons.auto_awesome_motion,
        CardSubcategory.riftbound => Icons.bolt,
        CardSubcategory.altered => Icons.auto_stories,
        CardSubcategory.swu => Icons.rocket_launch_outlined,
        CardSubcategory.dragonball => Icons.sports_martial_arts,
        CardSubcategory.digimon => Icons.pets,
        CardSubcategory.topps => Icons.sports_baseball_outlined,
        CardSubcategory.panini => Icons.collections_bookmark_outlined,
        CardSubcategory.other => Icons.style_outlined,
      };

  Color get color => switch (this) {
        CardSubcategory.pokemon => Colors.amber.shade800,
        CardSubcategory.magic => const Color(0xFF283593),
        CardSubcategory.yugioh => const Color(0xFF4527A0),
        CardSubcategory.onepiece => const Color(0xFFB3143C),
        CardSubcategory.lorcana => Colors.lightBlue,
        CardSubcategory.riftbound => const Color(0xFF455A64),
        CardSubcategory.altered => const Color(0xFF6A1B9A),
        CardSubcategory.swu => const Color(0xFF1565C0),
        CardSubcategory.dragonball => const Color(0xFFE65100),
        CardSubcategory.digimon => const Color(0xFF00838F),
        CardSubcategory.topps => Colors.blue,
        CardSubcategory.panini => Colors.orange,
        CardSubcategory.other => Colors.blueGrey,
      };

  static List<CardSubcategory> get hubOrder => const [
        CardSubcategory.pokemon,
        CardSubcategory.magic,
        CardSubcategory.yugioh,
        CardSubcategory.onepiece,
        CardSubcategory.lorcana,
        CardSubcategory.riftbound,
        CardSubcategory.altered,
        CardSubcategory.swu,
        CardSubcategory.dragonball,
        CardSubcategory.digimon,
        CardSubcategory.topps,
        CardSubcategory.panini,
        CardSubcategory.other,
      ];

  bool get hasSetBrowser => switch (this) {
        CardSubcategory.pokemon ||
        CardSubcategory.magic ||
        CardSubcategory.yugioh ||
        CardSubcategory.onepiece ||
        CardSubcategory.lorcana ||
        CardSubcategory.riftbound ||
        CardSubcategory.altered ||
        CardSubcategory.swu ||
        CardSubcategory.dragonball ||
        CardSubcategory.digimon =>
          true,
        _ => false,
      };

  bool get supportsCatalogSearch => switch (this) {
        CardSubcategory.pokemon ||
        CardSubcategory.magic ||
        CardSubcategory.yugioh ||
        CardSubcategory.onepiece ||
        CardSubcategory.lorcana ||
        CardSubcategory.riftbound ||
        CardSubcategory.altered ||
        CardSubcategory.swu ||
        CardSubcategory.dragonball ||
        CardSubcategory.digimon =>
          true,
        _ => false,
      };

  /// Catalogue TCGdex multi-langues (filtre discret dans la recherche).
  bool get hasCatalogLanguageFilter => this == CardSubcategory.pokemon;

  /// Flux 100 % manuel (saisie + photo perso).
  bool get isManualOnly => !supportsCatalogSearch && !hasSetBrowser;

  static CardSubcategory fromDbValue(String? value) {
    if (value == null) return CardSubcategory.other;
    return CardSubcategory.values.firstWhere(
      (s) => s.dbValue == value,
      orElse: () => CardSubcategory.other,
    );
  }

  /// Univers réel d’une carte (colonne native ou `metadata.card_universe`).
  static CardSubcategory resolve({
    String? subcategory,
    Map<String, dynamic>? metadata,
  }) {
    final universe = metadata?['card_universe']?.toString().trim();
    if (universe != null && universe.isNotEmpty) {
      for (final s in CardSubcategory.values) {
        if (s.dbValue == universe) return s;
      }
    }
    return fromDbValue(subcategory);
  }

  bool matchesStored({
    String? subcategory,
    Map<String, dynamic>? metadata,
  }) =>
      resolve(subcategory: subcategory, metadata: metadata) == this;
}
