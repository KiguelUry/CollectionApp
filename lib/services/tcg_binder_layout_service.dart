import 'package:shared_preferences/shared_preferences.dart';

import '../models/card_subcategory.dart';
import '../utils/tcg_binder_layout.dart';

/// Persistance locale du rangement classeur (aucun schéma Supabase).
abstract final class TcgBinderLayoutService {
  static String _key(CardSubcategory sub) =>
      'tcg_binder_slots_v1_${sub.dbValue}';

  static Future<List<String>> load(CardSubcategory sub) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getStringList(_key(sub)) ?? const [];
  }

  static Future<void> save(CardSubcategory sub, List<String> slots) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_key(sub), slots);
  }

  static Future<List<String>> loadMerged({
    required CardSubcategory sub,
    required List<String> currentIds,
  }) async {
    final saved = await load(sub);
    return TcgBinderLayout.mergeSlots(savedSlots: saved, currentIds: currentIds);
  }
}
