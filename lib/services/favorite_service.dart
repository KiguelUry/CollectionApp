import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/collection_item.dart';

/// Favoris **personnels** (`user_item_favorites`) — indépendants du groupe.
class FavoriteService {
  FavoriteService._();
  static final instance = FavoriteService._();

  SupabaseClient get _client => Supabase.instance.client;
  String? get _uid => _client.auth.currentUser?.id;

  Set<String>? _cachedIds;
  String? _cachedForUser;
  /// Table / RLS indisponible (403) : ne plus marteler l’API.
  bool _unavailable = false;
  Future<Set<String>>? _inFlight;

  void invalidateCache() {
    // Garde le coupe-circuit : sinon chaque bump() → 403 en boucle.
    if (_unavailable) return;
    _cachedIds = null;
    _cachedForUser = null;
  }

  /// Remet le coupe-circuit (ex. après migration SQL jouée).
  void resetAvailability() {
    _unavailable = false;
    _cachedIds = null;
    _cachedForUser = null;
    _inFlight = null;
  }

  bool get isUnavailable => _unavailable;

  /// IDs favoris de l'utilisateur connecté.
  Future<Set<String>> fetchFavoriteIds({bool force = false}) async {
    final uid = _uid;
    if (uid == null) return {};
    if (_unavailable && !force) {
      return _cachedIds ?? {};
    }
    if (!force && _cachedIds != null && _cachedForUser == uid) {
      return _cachedIds!;
    }
    if (!force && _inFlight != null) {
      return _inFlight!;
    }

    final future = _fetchFavoriteIdsUncached(uid);
    _inFlight = future;
    try {
      return await future;
    } finally {
      if (identical(_inFlight, future)) _inFlight = null;
    }
  }

  Future<Set<String>> _fetchFavoriteIdsUncached(String uid) async {
    try {
      final rows = await _client
          .from('user_item_favorites')
          .select('item_id')
          .eq('user_id', uid);
      final ids = {
        for (final r in rows as List)
          if ((r as Map)['item_id'] != null) r['item_id'].toString(),
      };
      _cachedIds = ids;
      _cachedForUser = uid;
      _unavailable = false;
      return ids;
    } on PostgrestException catch (e) {
      if (kDebugMode) {
        debugPrint('FavoriteService fetch: ${e.code} ${e.message}');
      }
      // 403/404/42P01 → table absente ou RLS : stop storm.
      _unavailable = true;
      _cachedIds = {};
      _cachedForUser = uid;
      return {};
    } catch (e) {
      if (kDebugMode) debugPrint('FavoriteService fetch: $e');
      _unavailable = true;
      _cachedIds = {};
      _cachedForUser = uid;
      return {};
    }
  }

  /// Applique les favoris perso sur une liste (écrase le bool metadata partagé).
  Future<List<CollectionItem>> hydrate(List<CollectionItem> items) async {
    if (items.isEmpty) return items;
    final ids = await fetchFavoriteIds();
    if (_unavailable || ids.isEmpty) {
      // Sans table : retombe sur metadata (migration pas jouée).
      return items;
    }
    return [
      for (final item in items) item.withFavorite(ids.contains(item.id)),
    ];
  }

  /// Même logique sur des rows brutes (`fetchRows` / cache catégorie).
  Future<List<Map<String, dynamic>>> hydrateRows(
    List<Map<String, dynamic>> rows,
  ) async {
    if (rows.isEmpty) return rows;
    final ids = await fetchFavoriteIds();
    if (_unavailable || ids.isEmpty) return rows;
    for (final row in rows) {
      final id = row['id']?.toString() ?? '';
      final rawMeta = row['metadata'];
      final meta = rawMeta is Map
          ? Map<String, dynamic>.from(rawMeta)
          : <String, dynamic>{};
      if (ids.contains(id)) {
        meta['is_favorite'] = true;
      } else {
        meta.remove('is_favorite');
      }
      row['metadata'] = meta;
    }
    return rows;
  }

  Future<CollectionItem> hydrateOne(CollectionItem item) async {
    final list = await hydrate([item]);
    return list.first;
  }

  Future<void> setFavorite(String itemId, bool favorite) async {
    final uid = _uid;
    if (uid == null) throw StateError('Non connecté');
    if (_unavailable) {
      throw StateError('Favoris cloud indisponibles (SQL / RLS)');
    }
    if (favorite) {
      await _client.from('user_item_favorites').upsert({
        'user_id': uid,
        'item_id': itemId,
      });
      final ids = _cachedIds ?? <String>{};
      ids.add(itemId);
      _cachedIds = ids;
      _cachedForUser = uid;
    } else {
      await _client
          .from('user_item_favorites')
          .delete()
          .eq('user_id', uid)
          .eq('item_id', itemId);
      _cachedIds?.remove(itemId);
      _cachedForUser = uid;
    }
  }
}
