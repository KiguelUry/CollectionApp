import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Retour à l'ancien écran des parties (1.0), propre à cet appareil.
abstract final class ClassicPlaysStore {
  static const _key = 'parties_classic_enabled';

  static final ValueNotifier<bool> enabled = ValueNotifier(false);

  static Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    enabled.value = prefs.getBool(_key) ?? false;
  }

  static Future<void> set(bool value) async {
    enabled.value = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_key, value);
  }
}
