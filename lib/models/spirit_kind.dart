import 'package:flutter/material.dart';

enum SpiritKind {
  whisky,
  rum,
  gin,
  cognac,
  wine,
  other;

  String get dbValue => name;

  String get label => switch (this) {
        SpiritKind.whisky => 'Whisky',
        SpiritKind.rum => 'Rhum',
        SpiritKind.gin => 'Gin',
        SpiritKind.cognac => 'Cognac / Armagnac',
        SpiritKind.wine => 'Vin',
        SpiritKind.other => 'Autre spiritueux',
      };

  IconData get icon => switch (this) {
        SpiritKind.whisky => Icons.liquor_outlined,
        SpiritKind.rum => Icons.local_bar_outlined,
        SpiritKind.gin => Icons.science_outlined,
        SpiritKind.cognac => Icons.wine_bar_outlined,
        SpiritKind.wine => Icons.wine_bar,
        SpiritKind.other => Icons.sports_bar_outlined,
      };

  Color get color => switch (this) {
        SpiritKind.whisky => const Color(0xFF8D6E63),
        SpiritKind.rum => const Color(0xFFD84315),
        SpiritKind.gin => const Color(0xFF00838F),
        SpiritKind.cognac => const Color(0xFF6D4C41),
        SpiritKind.wine => const Color(0xFF880E4F),
        SpiritKind.other => Colors.brown,
      };

  static SpiritKind fromDbValue(String? v) {
    if (v == null) return SpiritKind.whisky;
    return SpiritKind.values.firstWhere(
      (e) => e.dbValue == v,
      orElse: () => SpiritKind.other,
    );
  }
}
