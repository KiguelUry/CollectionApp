import 'package:shared_preferences/shared_preferences.dart';

/// Token Discogs personnel, saisi dans les Paramètres.
///
/// Gardé sur l'appareil uniquement (jamais dans Supabase ni dans le build),
/// et effacé à la déconnexion. Avec lui, les appels partent directement chez
/// Discogs, sur le quota de l'utilisateur et non sur celui du proxy partagé.
abstract final class DiscogsTokenStore {
  static const _key = 'discogs_user_token';
  static String? _token;

  static String? get token => _token;
  static bool get hasToken => _token != null;

  static Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    _token = _clean(prefs.getString(_key));
  }

  static Future<void> save(String value) async {
    final cleaned = _clean(value);
    if (cleaned == null) return clear();
    _token = cleaned;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, cleaned);
  }

  static Future<void> clear() async {
    _token = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_key);
  }

  static String? _clean(String? value) {
    final t = value?.trim() ?? '';
    return t.isEmpty ? null : t;
  }
}
