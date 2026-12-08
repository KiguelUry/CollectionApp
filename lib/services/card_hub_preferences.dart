import 'package:shared_preferences/shared_preferences.dart';

import '../models/card_subcategory.dart';
import '../models/pokemon_card_lang.dart';

/// Dernier univers / langue utilisés sur le hub Cartes.
abstract final class CardHubPreferences {
  static const _subKey = 'card_hub_search_sub_v1';
  static const _langKey = 'card_hub_pokemon_lang_v1';

  static Future<CardSubcategory> loadSubcategory() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_subKey);
    if (raw == null) return CardSubcategory.pokemon;
    for (final s in CardSubcategory.values) {
      if (s.dbValue == raw && s.supportsCatalogSearch) return s;
    }
    return CardSubcategory.pokemon;
  }

  static Future<String> loadPokemonLang() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_langKey);
    if (raw != null && PokemonCardLang.all.contains(raw)) return raw;
    return PokemonCardLang.fr;
  }

  static Future<void> save({
    required CardSubcategory subcategory,
    required String pokemonLang,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_subKey, subcategory.dbValue);
    await prefs.setString(_langKey, pokemonLang);
  }
}
