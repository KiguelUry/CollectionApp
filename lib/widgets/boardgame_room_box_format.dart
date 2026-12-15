import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Formats de boîtes Kallax / table (persistés par item.id).
enum BoxFormat {
  pouch,
  small,
  standard,
  bigBox;

  String get label => switch (this) {
        BoxFormat.pouch => 'Sachet',
        BoxFormat.small => 'Petite',
        BoxFormat.standard => 'Standard',
        BoxFormat.bigBox => 'Grosse',
      };

  String get longLabel => switch (this) {
        BoxFormat.pouch => 'Sachet / Mini-ext.',
        BoxFormat.small => 'Petite boîte',
        BoxFormat.standard => 'Boîte moyenne',
        BoxFormat.bigBox => 'Grosse boîte',
      };

  /// Épaisseur relative d'une tranche horizontale Kallax.
  double get spineFlex => switch (this) {
        BoxFormat.pouch => 0.55,
        BoxFormat.small => 0.85,
        BoxFormat.standard => 1.15,
        BoxFormat.bigBox => 1.85,
      };

  /// Profondeur 3D (côté) sur la table, en fraction de la largeur face.
  double get sideDepthRatio => switch (this) {
        BoxFormat.pouch => 0.06,
        BoxFormat.small => 0.10,
        BoxFormat.standard => 0.16,
        BoxFormat.bigBox => 0.24,
      };

  /// Hauteur face relative (aspect).
  double get faceAspect => switch (this) {
        BoxFormat.pouch => 1.05,
        BoxFormat.small => 1.22,
        BoxFormat.standard => 1.38,
        BoxFormat.bigBox => 1.48,
      };

  /// Pitch relatif pour les bruitages carton.
  double get soundPitch => switch (this) {
        BoxFormat.pouch => 1.35,
        BoxFormat.small => 1.18,
        BoxFormat.standard => 1.0,
        BoxFormat.bigBox => 0.78,
      };
}

class BoxFormatStore {
  BoxFormatStore._();

  static const prefsKey = 'bg_box_formats_v1';
  static final Map<String, BoxFormat> _cache = {};

  static BoxFormat? overrideOf(String id) => _cache[id];

  static BoxFormat resolve({
    required String id,
    required String title,
    required bool isExpansion,
    int? playingTime,
  }) {
    final ov = _cache[id];
    if (ov != null) return ov;
    return detect(
      title: title,
      isExpansion: isExpansion,
      playingTime: playingTime,
    );
  }

  static BoxFormat detect({
    required String title,
    required bool isExpansion,
    int? playingTime,
  }) {
    final t = title.toLowerCase();
    if (isExpansion ||
        t.contains('extra') ||
        t.contains('promo') ||
        t.contains('pack') ||
        t.contains('mini-ext') ||
        t.contains('mini ext')) {
      return BoxFormat.pouch;
    }

    const smallTitles = [
      'faraway',
      'flip 7',
      'flip7',
      'sea salt',
      'skyjo',
      'pickomino',
      'trio',
    ];
    if (smallTitles.any(t.contains) || (playingTime ?? 999) <= 20) {
      return BoxFormat.small;
    }

    const bigTitles = [
      'gloomhaven',
      'dune: imperium',
      'dune imperium',
      'everdell',
      'heroscape',
      'talisman',
      'abyss',
    ];
    if (bigTitles.any(t.contains) || (playingTime ?? 0) >= 90) {
      return BoxFormat.bigBox;
    }

    return BoxFormat.standard;
  }

  static Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(prefsKey);
      if (raw == null || raw.isEmpty) return;
      final map = jsonDecode(raw) as Map<String, dynamic>;
      _cache
        ..clear()
        ..addAll({
          for (final e in map.entries)
            if (e.value is String)
              e.key: BoxFormat.values.firstWhere(
                (f) => f.name == e.value,
                orElse: () => BoxFormat.standard,
              ),
        });
    } catch (_) {}
  }

  static Future<void> set(String id, BoxFormat format) async {
    _cache[id] = format;
    await save();
  }

  static Future<void> save() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        prefsKey,
        jsonEncode({for (final e in _cache.entries) e.key: e.value.name}),
      );
    } catch (_) {}
  }
}
