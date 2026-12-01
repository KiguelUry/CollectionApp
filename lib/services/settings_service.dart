import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../constants/rating_colors.dart';
import '../theme/card_skins.dart';
import 'profile_cache_service.dart';
import 'profile_service.dart';

enum AppThemePreference { system, light, dark }

/// Préférences locales (thème, notifications, confidentialité affichée).
class SettingsService extends ChangeNotifier {
  SettingsService._();
  static final SettingsService instance = SettingsService._();

  static const _keyDarkModeLegacy = 'settings_dark_mode';
  static const _keyThemePreference = 'settings_theme_preference_v2';
  static const _keyNotifications = 'settings_notifications_enabled';
  static const _keyHideFromNonFriends = 'settings_hide_from_non_friends';
  static const _keyHideFromFriends = 'settings_hide_from_friends';
  static const _keyShareWishlist = 'settings_share_wishlist_with_friends';
  static const _keySharePlays = 'settings_share_plays_with_friends';
  static const _keyTileRatingMode = 'settings_tile_rating_display_mode';
  static const _keyCardSkin = 'settings_card_skin';
  static const _keyScaffoldBackground = 'settings_scaffold_background';

  SharedPreferences? _prefs;
  bool _loaded = false;

  AppThemePreference themePreference = AppThemePreference.system;
  CardSkin cardSkin = CardSkin.byId('slate');
  Color scaffoldBackground = scaffoldBlack;
  bool notificationsEnabled = true;
  /// Masquer ma collection aux non-amis (défaut : oui).
  bool hideCollectionFromNonFriends = true;
  /// Masquer ma collection à mes amis (défaut : non).
  bool hideCollectionFromFriends = false;
  /// Wishlist visible par les amis (défaut : oui).
  bool shareWishlistWithFriends = true;
  /// Toutes les parties visibles (sinon seulement en commun).
  bool sharePlaysWithFriends = true;
  /// Puce ★ sur tuiles : perso / communauté.
  TileRatingDisplayMode tileRatingDisplayMode =
      TileRatingDisplayMode.personalThenCommunity;

  Future<void> load() async {
    if (_loaded) return;
    _prefs = await SharedPreferences.getInstance();
    final stored = _prefs!.getString(_keyThemePreference);
    if (stored != null) {
      themePreference = AppThemePreference.values.firstWhere(
        (p) => p.name == stored,
        orElse: () => AppThemePreference.system,
      );
    } else if (_prefs!.containsKey(_keyDarkModeLegacy)) {
      final legacyDark = _prefs!.getBool(_keyDarkModeLegacy) ?? false;
      themePreference =
          legacyDark ? AppThemePreference.dark : AppThemePreference.light;
    } else {
      themePreference = AppThemePreference.system;
    }
    final skinId = _prefs!.getString(_keyCardSkin);
    if (skinId != null) {
      cardSkin = CardSkin.byId(skinId);
    }
    final background = _prefs!.getInt(_keyScaffoldBackground);
    if (background != null) {
      scaffoldBackground = Color(background);
    }
    notificationsEnabled = _prefs!.getBool(_keyNotifications) ?? true;
    hideCollectionFromNonFriends =
        _prefs!.getBool(_keyHideFromNonFriends) ?? true;
    hideCollectionFromFriends =
        _prefs!.getBool(_keyHideFromFriends) ?? false;
    shareWishlistWithFriends =
        _prefs!.getBool(_keyShareWishlist) ?? true;
    sharePlaysWithFriends = _prefs!.getBool(_keySharePlays) ?? true;
    final ratingMode = _prefs!.getString(_keyTileRatingMode);
    if (ratingMode != null) {
      tileRatingDisplayMode = TileRatingDisplayMode.values.firstWhere(
        (m) => m.name == ratingMode,
        orElse: () => TileRatingDisplayMode.personalThenCommunity,
      );
    }
    _loaded = true;
    notifyListeners();
    await ProfileCacheService.instance.hydrate();
    _syncPrivacyFromProfile();
  }

  Future<void> _syncPrivacyFromProfile() async {
    try {
      final profile = await ProfileService().fetchCurrentProfile();
      shareWishlistWithFriends = profile.shareWishlist;
      sharePlaysWithFriends = profile.sharePlays;
      hideCollectionFromNonFriends = profile.hideCollectionFromNonFriends;
      hideCollectionFromFriends = profile.hideCollectionFromFriends;
      await _prefs?.setBool(_keyShareWishlist, shareWishlistWithFriends);
      await _prefs?.setBool(_keySharePlays, sharePlaysWithFriends);
      await _prefs?.setBool(
        _keyHideFromNonFriends,
        hideCollectionFromNonFriends,
      );
      await _prefs?.setBool(_keyHideFromFriends, hideCollectionFromFriends);
      notifyListeners();
    } catch (_) {
      // Colonne absente ou hors ligne : préférence locale conservée
    }
  }

  Future<void> setThemePreference(AppThemePreference value) async {
    themePreference = value;
    await _prefs?.setString(_keyThemePreference, value.name);
    notifyListeners();
  }

  Future<void> setCardSkin(CardSkin value) async {
    cardSkin = value;
    await _prefs?.setString(_keyCardSkin, value.id);
    notifyListeners();
  }

  Future<void> setScaffoldBackground(Color value) async {
    scaffoldBackground = value;
    await _prefs?.setInt(_keyScaffoldBackground, value.toARGB32());
    notifyListeners();
  }

  Future<void> setDarkMode(bool value) async {
    await setThemePreference(
      value ? AppThemePreference.dark : AppThemePreference.light,
    );
  }

  bool get darkMode => themePreference == AppThemePreference.dark;

  Future<void> setNotificationsEnabled(bool value) async {
    notificationsEnabled = value;
    await _prefs?.setBool(_keyNotifications, value);
    notifyListeners();
  }

  Future<void> setHideFromNonFriends(bool value) async {
    hideCollectionFromNonFriends = value;
    await _prefs?.setBool(_keyHideFromNonFriends, value);
    notifyListeners();
    await _pushCollectionPrivacy();
  }

  Future<void> setHideFromFriends(bool value) async {
    hideCollectionFromFriends = value;
    await _prefs?.setBool(_keyHideFromFriends, value);
    notifyListeners();
    await _pushCollectionPrivacy();
  }

  Future<void> _pushCollectionPrivacy() async {
    try {
      await ProfileService().updateCollectionPrivacy(
        hideFromNonFriends: hideCollectionFromNonFriends,
        hideFromFriends: hideCollectionFromFriends,
      );
    } catch (_) {
      // Migration SQL non appliquée
    }
  }

  Future<void> setShareWishlistWithFriends(bool value) async {
    shareWishlistWithFriends = value;
    await _prefs?.setBool(_keyShareWishlist, value);
    notifyListeners();
    try {
      await ProfileService().updateShareWishlist(value);
    } catch (_) {
      // Profil non synchronisé (migration SQL à exécuter)
    }
  }

  Future<void> setSharePlaysWithFriends(bool value) async {
    sharePlaysWithFriends = value;
    await _prefs?.setBool(_keySharePlays, value);
    notifyListeners();
    try {
      await ProfileService().updateSharePlays(value);
    } catch (_) {
      // Migration schema_profiles_share_plays.sql à exécuter
    }
  }

  Future<void> setTileRatingDisplayMode(TileRatingDisplayMode value) async {
    tileRatingDisplayMode = value;
    await _prefs?.setString(_keyTileRatingMode, value.name);
    notifyListeners();
  }

  ThemeMode get themeMode => switch (themePreference) {
        AppThemePreference.dark => ThemeMode.dark,
        AppThemePreference.light => ThemeMode.light,
        AppThemePreference.system => ThemeMode.system,
      };
}
