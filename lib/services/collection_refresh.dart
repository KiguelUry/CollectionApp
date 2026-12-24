import 'package:flutter/foundation.dart';

import 'book_series_service.dart';
import 'books_collection_cache.dart';
import 'favorite_service.dart';
import 'inventory_service.dart';
import 'supabase_read_cache.dart';

/// Notifie les écrans collection qu'un ajout/suppression a eu lieu.
class CollectionRefresh extends ChangeNotifier {
  CollectionRefresh._();
  static final instance = CollectionRefresh._();

  /// Préviens les écrans sans vider le cache inventaire (patch mémoire déjà fait).
  void touch() => notifyListeners();

  /// [category] : invalidation ciblée (Livres / Films / Jeux vidéo…).
  /// Sans catégorie : purge complète (suppressions, imports, prêts…).
  void bump({String? category}) {
    final cat = category?.trim() ?? '';
    if (cat.isEmpty) {
      InventoryService.invalidateCache();
      FavoriteService.instance.invalidateCache();
      BookSeriesService.invalidateSeriesCache();
      BookSeriesService.invalidateVolumeCache();
      BooksCollectionCache.instance.markStale();
      SupabaseReadCache.invalidate('collection_items_cat:');
      SupabaseReadCache.invalidate('my_groups:');
      SupabaseReadCache.invalidate('group_members:');
      SupabaseReadCache.invalidate('friendships:');
      SupabaseReadCache.invalidate('profile_privacy:');
      SupabaseReadCache.invalidate('card_meta:');
    } else {
      InventoryService.invalidateCategory(cat);
      if (cat == 'book') {
        BookSeriesService.invalidateSeriesCache();
        BookSeriesService.invalidateVolumeCache();
        BooksCollectionCache.instance.markStale();
      }
    }
    notifyListeners();
  }
}
