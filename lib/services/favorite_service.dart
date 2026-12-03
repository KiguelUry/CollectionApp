import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/collection_item.dart';

/// Favoris **personnels** (`user_item_favorites`) — indépendants du groupe.
class FavoriteService {
  FavoriteService._();
  static final instance = FavoriteService._();

  SupabaseClient get _client => Supabase.instance.client;
  String? get _uid => _client.auth.currentUser?.id;

  /// IDs favoris de l'utilisateur connecté.
  Future<Set<String>> fetchFavoriteIds() async {
    final uid = _uid;
    if (uid == null) return {};
    try {
      final rows = await _client
          .from('user_item_favorites')
          .select('item_id')
          .eq('user_id', uid);
      return {
        for (final r in rows as List)
          if ((r as Map)['item_id'] != null) r['item_id'].toString(),
      };
    } catch (_) {
      // Table absente tant que le SQL n'est pas joué.
      return {};
    }
  }

  /// Applique les favoris perso sur une liste (écrase le bool metadata partagé).
  Future<List<CollectionItem>> hydrate(List<CollectionItem> items) async {
    if (items.isEmpty) return items;
    final ids = await fetchFavoriteIds();
    if (ids.isEmpty) {
      // Sans table : retombe sur metadata (migration pas jouée).
      return items;
    }
    return [
      for (final item in items) item.withFavorite(ids.contains(item.id)),
    ];
  }

  Future<CollectionItem> hydrateOne(CollectionItem item) async {
    final list = await hydrate([item]);
    return list.first;
  }

  Future<void> setFavorite(String itemId, bool favorite) async {
    final uid = _uid;
    if (uid == null) throw StateError('Non connecté');
    if (favorite) {
      await _client.from('user_item_favorites').upsert({
        'user_id': uid,
        'item_id': itemId,
      });
    } else {
      await _client
          .from('user_item_favorites')
          .delete()
          .eq('user_id', uid)
          .eq('item_id', itemId);
    }
  }
}
