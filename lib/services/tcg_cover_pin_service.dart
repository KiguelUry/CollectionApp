import 'package:shared_preferences/shared_preferences.dart';

import '../models/card_subcategory.dart';

/// Carte épinglée en couverture de classeur (locale, aucun schéma Supabase).
abstract final class TcgCoverPinService {
  static String _key(CardSubcategory sub) => 'tcg_cover_pin_v1_${sub.dbValue}';

  static Future<Map<CardSubcategory, String>> loadAll() async {
    final prefs = await SharedPreferences.getInstance();
    return {
      for (final sub in CardSubcategory.values)
        if (prefs.getString(_key(sub)) case final id? when id.isNotEmpty)
          sub: id,
    };
  }

  /// [itemId] `null` = retour au choix automatique.
  static Future<void> save(CardSubcategory sub, String? itemId) async {
    final prefs = await SharedPreferences.getInstance();
    if (itemId == null || itemId.isEmpty) {
      await prefs.remove(_key(sub));
    } else {
      await prefs.setString(_key(sub), itemId);
    }
  }
}
