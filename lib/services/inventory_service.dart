import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/collection_item.dart';
import '../services/favorite_service.dart';
import '../utils/collection_grid_grouper.dart';
import '../utils/collection_item_scope.dart';
import '../utils/supabase_embeds.dart';

/// Source unique de lecture `collection_items` (hub, drawer, prêts, social…).
///
/// Un GET réseau + `inFlight` : les compteurs / wishlists / doublons /
/// labels de lieux se dérivent en mémoire.
///
/// Les hubs catégorie peuvent charger **uniquement** leur catégorie si le
/// cache global n’est pas encore chaud (moins d’egress à l’ouverture).
class InventoryService {
  final _client = Supabase.instance.client;

  /// Une lecture pour le hub et les grilles de catégorie.
  ///
  /// Colonnes explicites (pas de `*`) : voir [SupabaseEmbeds.collectionItemList].
  static const hubSelect = SupabaseEmbeds.collectionItemList;

  /// Taille d’une page PostgREST (range inclusif).
  static const _pageSize = 400;

  /// Garde-fou : évite une boucle infinie sur un compte monstrueux.
  static const _maxRows = 8000;

  static const _ttl = Duration(minutes: 10);

  static List<CollectionItem>? _cache;
  static List<Map<String, dynamic>>? _rawCache;
  static DateTime? _cacheAt;
  static String? _cacheUserId;
  static Future<List<CollectionItem>>? _inFlight;

  /// Cache partiel par catégorie (ouverture hub sans GET global).
  static final Map<String, List<Map<String, dynamic>>> _catRaw = {};
  static final Map<String, DateTime> _catAt = {};
  static final Map<String, Future<List<Map<String, dynamic>>>> _catInFlight = {};

  /// Catégories retirées du cache global : le prochain GET ne recharge qu’elles.
  static final Set<String> _staleCategories = {};

  /// Compteur tests : lectures PostgREST `collection_items` (pages + groupes).
  @visibleForTesting
  static int debugNetworkReads = 0;

  /// Invalide le cache (après vente / rendu prêt / mutation structurelle).
  static void invalidateCache() {
    _cache = null;
    _rawCache = null;
    _cacheAt = null;
    _cacheUserId = null;
    _inFlight = null;
    _catRaw.clear();
    _catAt.clear();
    _catInFlight.clear();
    _staleCategories.clear();
  }

  /// Invalide une seule catégorie : les autres hubs réutilisent leur cache.
  static void invalidateCategory(String category) {
    final cat = category.trim();
    if (cat.isEmpty) {
      invalidateCache();
      return;
    }
    _catRaw.remove(cat);
    _catAt.remove(cat);
    _catInFlight.remove(cat);
    _staleCategories.add(cat);
    final rows = _rawCache;
    if (rows != null) {
      rows.removeWhere((row) => row['category']?.toString() == cat);
      _rebuildItemsFromRaw();
    }
  }

  static void _rebuildItemsFromRaw() {
    final rows = _rawCache;
    if (rows == null) {
      _cache = null;
      return;
    }
    final favoriteIds = {
      for (final item in _cache ?? const <CollectionItem>[])
        if (item.isFavorite) item.id,
    };
    _cache = [
      for (final row in rows)
        () {
          final item = CollectionItem.fromJson(Map<String, dynamic>.from(row));
          return favoriteIds.contains(item.id) ? item.withFavorite(true) : item;
        }(),
    ];
  }

  @visibleForTesting
  static bool debugCanServeCategoryFromGlobal(String category) =>
      _rawCache != null &&
      _isFresh(_cacheAt) &&
      !_staleCategories.contains(category);

  @visibleForTesting
  static void debugSeedCache({
    required String userId,
    List<Map<String, dynamic>>? globalRows,
    Map<String, List<Map<String, dynamic>>> categoryRows = const {},
  }) {
    invalidateCache();
    _cacheUserId = userId;
    final now = DateTime.now();
    if (globalRows != null) {
      _rawCache = [
        for (final row in globalRows) Map<String, dynamic>.from(row),
      ];
      _rebuildItemsFromRaw();
      _cacheAt = now;
    }
    for (final e in categoryRows.entries) {
      _catRaw[e.key] = [
        for (final row in e.value) Map<String, dynamic>.from(row),
      ];
      _catAt[e.key] = now;
    }
  }

  @visibleForTesting
  static bool debugCategoryFresh(String category) =>
      _catRaw.containsKey(category) && _isFresh(_catAt[category]);

  @visibleForTesting
  static bool debugGlobalFresh() =>
      _rawCache != null && _isFresh(_cacheAt) && _staleCategories.isEmpty;

  static bool _isFresh(DateTime? at) =>
      at != null && DateTime.now().difference(at) < _ttl;

  /// Met à jour une ligne déjà en cache, sans nouveau SELECT.
  static void patchRow(String id, void Function(Map<String, dynamic> row) edit) {
    final favoriteIds = {
      for (final item in _cache ?? const <CollectionItem>[])
        if (item.isFavorite) item.id,
    };

    void apply(List<Map<String, dynamic>> rows) {
      for (final row in rows) {
        if (row['id']?.toString() == id) {
          edit(row);
          break;
        }
      }
    }

    final rows = _rawCache;
    if (rows != null) {
      apply(rows);
      _cache = [
        for (final row in rows)
          () {
            final item =
                CollectionItem.fromJson(Map<String, dynamic>.from(row));
            return favoriteIds.contains(item.id)
                ? item.withFavorite(true)
                : item;
          }(),
      ];
    }

    for (final catRows in _catRaw.values) {
      apply(catRows);
    }
  }

  /// Tous les objets perso + groupes (1 requête collection_items).
  Future<List<CollectionItem>> fetchOwnedItems({bool force = false}) =>
      _fetchAll(force: force);

  /// Même lecture, en maps, pour les grilles qui filtrent par catégorie.
  ///
  /// Si [category] est fourni et que le cache global est froid, charge
  /// uniquement cette catégorie (egress réduit à l’ouverture d’un hub).
  Future<List<Map<String, dynamic>>> fetchRows({
    bool force = false,
    String? category,
  }) async {
    if (category == null || category.isEmpty) {
      await _fetchAll(force: force);
      return [
        for (final row in _rawCache ?? const <Map<String, dynamic>>[])
          Map<String, dynamic>.from(row),
      ];
    }

    final userId = CollectionItemScope.currentUserId;
    if (userId == null) return [];

    if (!force &&
        _rawCache != null &&
        _cacheUserId == userId &&
        _isFresh(_cacheAt) &&
        !_staleCategories.contains(category)) {
      return [
        for (final row in _rawCache!)
          if (row['category']?.toString() == category)
            Map<String, dynamic>.from(row),
      ];
    }

    if (!force &&
        _cacheUserId == userId &&
        _catRaw.containsKey(category) &&
        _isFresh(_catAt[category])) {
      return [
        for (final row in _catRaw[category]!) Map<String, dynamic>.from(row),
      ];
    }

    if (!force && _catInFlight.containsKey(category)) {
      final rows = await _catInFlight[category]!;
      return [for (final row in rows) Map<String, dynamic>.from(row)];
    }

    _cacheUserId = userId;
    final future = _fetchCategory(userId, category);
    _catInFlight[category] = future;
    try {
      final rows = await future;
      return [for (final row in rows) Map<String, dynamic>.from(row)];
    } finally {
      if (identical(_catInFlight[category], future)) {
        _catInFlight.remove(category);
      }
    }
  }

  Future<List<Map<String, dynamic>>> _fetchCategory(
    String userId,
    String category,
  ) async {
    final groupIds = await CollectionItemScope.myGroupIds(userId);
    final filter = groupIds.isEmpty
        ? CollectionItemScope.personalOrFilter(userId)
        : '${CollectionItemScope.personalOrFilter(userId)},'
            'group_id.in.(${groupIds.join(',')})';

    final rows = await _pagedHubRows(orFilter: filter, category: category);

    final seen = <String>{};
    final raw = <Map<String, dynamic>>[];
    for (final row in rows) {
      try {
        final map = Map<String, dynamic>.from(row);
        final id = map['id']?.toString() ?? '';
        if (id.isNotEmpty && !seen.add(id)) continue;
        raw.add(map);
      } catch (_) {}
    }
    await _appendGroupLinkedRows(
      groupIds: groupIds,
      raw: raw,
      seen: seen,
      category: category,
    );
    await FavoriteService.instance.hydrateRows(raw);
    _catRaw[category] = raw;
    _catAt[category] = DateTime.now();
    _staleCategories.remove(category);
    final global = _rawCache;
    if (global != null && _cacheUserId == userId) {
      global.removeWhere((row) => row['category']?.toString() == category);
      global.addAll([
        for (final row in raw) Map<String, dynamic>.from(row),
      ]);
      _rebuildItemsFromRaw();
    }
    return raw;
  }

  /// Objets liés à un groupe via `collection_item_groups` même si
  /// `collection_items.group_id` pointe ailleurs.
  Future<void> _appendGroupLinkedRows({
    required List<String> groupIds,
    required List<Map<String, dynamic>> raw,
    required Set<String> seen,
    String? category,
  }) async {
    if (groupIds.isEmpty) return;
    try {
      final linked = await _client
          .from('collection_item_groups')
          .select('item_id')
          .inFilter('group_id', groupIds);
      final missing = <String>[
        for (final row in linked as List)
          if ((row['item_id']?.toString() ?? '').isNotEmpty &&
              !seen.contains(row['item_id'].toString()))
            row['item_id'].toString(),
      ];
      if (missing.isEmpty) return;
      const chunkSize = 80;
      for (var i = 0; i < missing.length; i += chunkSize) {
        final chunk = missing.sublist(
          i,
          i + chunkSize > missing.length ? missing.length : i + chunkSize,
        );
        var query = _client
            .from('collection_items')
            .select(hubSelect)
            .inFilter('id', chunk);
        if (category != null && category.isNotEmpty) {
          query = query.eq('category', category);
        }
        debugNetworkReads++;
        final extra = await query as List;
        for (final row in extra) {
          final map = Map<String, dynamic>.from(row as Map);
          final id = map['id']?.toString() ?? '';
          if (id.isEmpty || !seen.add(id)) continue;
          raw.add(map);
        }
      }
    } catch (_) {
      // Le filtre group_id principal reste la source si la liaison échoue.
    }
  }

  /// Charge l’inventaire par pages `.range` (évite un seul GET géant).
  Future<List<Map<String, dynamic>>> _pagedHubRows({
    required String orFilter,
    String? category,
  }) async {
    final out = <Map<String, dynamic>>[];
    var from = 0;
    while (from < _maxRows) {
      final to = from + _pageSize - 1;
      var query = _client.from('collection_items').select(hubSelect);
      if (category != null && category.isNotEmpty) {
        query = query.eq('category', category);
      }
      debugNetworkReads++;
      final chunk = await query.or(orFilter).range(from, to) as List;
      for (final row in chunk) {
        out.add(Map<String, dynamic>.from(row as Map));
      }
      if (chunk.length < _pageSize) break;
      from += _pageSize;
    }
    return out;
  }

  Future<List<CollectionItem>> _fetchAll({bool force = false}) async {
    final userId = CollectionItemScope.currentUserId;
    if (userId == null) return [];

    final now = DateTime.now();
    if (!force &&
        _cache != null &&
        _cacheUserId == userId &&
        _cacheAt != null &&
        now.difference(_cacheAt!) < _ttl &&
        _staleCategories.isEmpty) {
      return _cache!;
    }
    // Déduplique strictement avant la 1re réponse.
    if (!force && _inFlight != null && _cacheUserId == userId) {
      return _inFlight!;
    }

    _cacheUserId = userId;
    final future = () async {
      final groupIds = await CollectionItemScope.myGroupIds(userId);
      final filter = groupIds.isEmpty
          ? CollectionItemScope.personalOrFilter(userId)
          : '${CollectionItemScope.personalOrFilter(userId)},'
              'group_id.in.(${groupIds.join(',')})';

      final rows = await _pagedHubRows(orFilter: filter);

      final seen = <String>{};
      final raw = <Map<String, dynamic>>[];
      for (final row in rows) {
        try {
          final map = Map<String, dynamic>.from(row);
          final id = map['id']?.toString() ?? '';
          if (id.isNotEmpty && !seen.add(id)) continue;
          raw.add(map);
        } catch (_) {}
      }
      await _appendGroupLinkedRows(
        groupIds: groupIds,
        raw: raw,
        seen: seen,
      );
      final parsed = <CollectionItem>[
        for (final map in raw) CollectionItem.fromJson(map),
      ];
      final items = await FavoriteService.instance.hydrate(parsed);
      await FavoriteService.instance.hydrateRows(raw);
      _rawCache = raw;
      _cache = items;
      _cacheAt = DateTime.now();
      _cacheUserId = userId;
      // Le global remplace les caches catégorie.
      _catRaw.clear();
      _catAt.clear();
      _staleCategories.clear();
      return items;
    }();
    _inFlight = future;
    try {
      return await future;
    } finally {
      if (identical(_inFlight, future)) _inFlight = null;
    }
  }

  /// Doublons : même titre + catégorie, ou quantité > 1 (hors wishlist / vendus).
  Future<List<GroupedCollectionItem>> fetchDuplicates() async {
    final items = (await _fetchAll())
        .where((i) => !i.isWishlist && !i.isSold)
        .toList();
    return CollectionGridGrouper.group(items)
        .where((g) => g.hasDuplicates)
        .toList();
  }

  Future<List<CollectionItem>> fetchForSale() async {
    return (await _fetchAll())
        .where((i) => i.isForSale && !i.isSold && !i.isWishlist)
        .toList()
      ..sort((a, b) => a.title.compareTo(b.title));
  }

  Future<List<CollectionItem>> fetchSold() async {
    return (await _fetchAll())
        .where((i) => i.isSold)
        .toList()
      ..sort((a, b) => a.title.compareTo(b.title));
  }

  Future<void> setForSale(String itemId, bool value) async {
    await _client.from('collection_items').update({
      'is_for_sale': value,
      if (value) 'is_sold': false,
    }).eq('id', itemId);
    invalidateCache();
  }

  Future<void> setSold(String itemId, bool value) async {
    await _client.from('collection_items').update({
      'is_sold': value,
      if (value) 'is_for_sale': false,
    }).eq('id', itemId);
    invalidateCache();
  }
}
