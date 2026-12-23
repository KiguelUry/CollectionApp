import 'package:shared_preferences/shared_preferences.dart';

import '../models/card_subcategory.dart';

/// Cartes épinglées en couverture de classeur (locales, aucun schéma Supabase).
abstract final class TcgCoverPinService {
  static const maxPins = 5;

  static String _key(CardSubcategory sub) => 'tcg_cover_pins_v2_${sub.dbValue}';

  /// Ancienne épingle unique, reprise tant que la liste n'est pas enregistrée.
  static String _legacyKey(CardSubcategory sub) =>
      'tcg_cover_pin_v1_${sub.dbValue}';

  static Future<Map<CardSubcategory, List<String>>> loadAll() async {
    final prefs = await SharedPreferences.getInstance();
    final out = <CardSubcategory, List<String>>{};
    for (final sub in CardSubcategory.values) {
      var ids = prefs.getStringList(_key(sub));
      if (ids == null) {
        final legacy = prefs.getString(_legacyKey(sub));
        if (legacy != null && legacy.isNotEmpty) ids = [legacy];
      }
      if (ids != null && ids.isNotEmpty) out[sub] = ids;
    }
    return out;
  }

  /// Liste vide = retour au choix automatique.
  static Future<void> save(CardSubcategory sub, List<String> itemIds) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_legacyKey(sub));
    if (itemIds.isEmpty) {
      await prefs.remove(_key(sub));
    } else {
      await prefs.setStringList(_key(sub), itemIds.take(maxPins).toList());
    }
  }
}

/// « Mes cartes vedettes » choisies à la main, dans l'ordre choisi.
abstract final class TcgShowcaseService {
  static const maxCards = 12;
  static const _key = 'tcg_showcase_v1';

  static Future<List<String>> load() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getStringList(_key) ?? const [];
  }

  /// Liste vide = sélection automatique.
  static Future<void> save(List<String> itemIds) async {
    final prefs = await SharedPreferences.getInstance();
    if (itemIds.isEmpty) {
      await prefs.remove(_key);
    } else {
      await prefs.setStringList(_key, itemIds.take(maxCards).toList());
    }
  }
}
