import 'package:flutter/material.dart';

/// Univers Warhammer / miniatures (stocké en `subcategory`).
enum MiniatureSystem {
  wh40k,
  aos,
  necromunda,
  horusHeresy,
  killTeam,
  other;

  String get dbValue => switch (this) {
        MiniatureSystem.horusHeresy => 'horus_heresy',
        MiniatureSystem.killTeam => 'kill_team',
        _ => name,
      };

  String get label => switch (this) {
        MiniatureSystem.wh40k => 'Warhammer 40,000',
        MiniatureSystem.aos => 'Age of Sigmar',
        MiniatureSystem.necromunda => 'Necromunda',
        MiniatureSystem.horusHeresy => 'Horus Heresy',
        MiniatureSystem.killTeam => 'Kill Team',
        MiniatureSystem.other => 'Autre miniature',
      };

  String get shortLabel => switch (this) {
        MiniatureSystem.wh40k => '40k',
        MiniatureSystem.aos => 'AoS',
        MiniatureSystem.necromunda => 'Necromunda',
        MiniatureSystem.horusHeresy => 'HH',
        MiniatureSystem.killTeam => 'Kill Team',
        MiniatureSystem.other => 'Autre',
      };

  IconData get icon => switch (this) {
        MiniatureSystem.wh40k => Icons.rocket_launch_outlined,
        MiniatureSystem.aos => Icons.shield_moon_outlined,
        MiniatureSystem.necromunda => Icons.factory_outlined,
        MiniatureSystem.horusHeresy => Icons.history_edu_outlined,
        MiniatureSystem.killTeam => Icons.groups_outlined,
        MiniatureSystem.other => Icons.sports_martial_arts_outlined,
      };

  Color get color => switch (this) {
        MiniatureSystem.wh40k => const Color(0xFF1B5E20),
        MiniatureSystem.aos => const Color(0xFF6A1B9A),
        MiniatureSystem.necromunda => const Color(0xFFBF360C),
        MiniatureSystem.horusHeresy => const Color(0xFF4E342E),
        MiniatureSystem.killTeam => const Color(0xFF00695C),
        MiniatureSystem.other => Colors.blueGrey,
      };

  static MiniatureSystem fromDbValue(String? v) {
    if (v == null) return MiniatureSystem.wh40k;
    return MiniatureSystem.values.firstWhere(
      (e) => e.dbValue == v,
      orElse: () => MiniatureSystem.other,
    );
  }

  static List<MiniatureSystem> get hubOrder => values;
}
