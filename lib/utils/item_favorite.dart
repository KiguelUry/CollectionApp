import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/collection_item.dart';
import '../services/collection_refresh.dart';
import '../services/favorite_service.dart';
import '../services/inventory_service.dart';

/// Bascule le favori / priorité **personnel** (`user_item_favorites`).
///
/// Même sur un objet de groupe : le cœur n'affecte que **toi**.
/// Visible dans ta grille / filtres ; pas celui des autres membres.
Future<CollectionItem> toggleItemFavorite(CollectionItem item) async {
  final me = Supabase.instance.client.auth.currentUser?.id;
  if (me == null) {
    throw StateError('Non connecté');
  }

  final next = !item.isFavorite;
  try {
    await FavoriteService.instance.setFavorite(item.id, next);
  } catch (_) {
    // Repli si table absente : ancien comportement metadata (owner only).
    final owner = item.addedBy?.trim();
    if (owner != null && owner.isNotEmpty && owner != me) {
      throw StateError('Seul le propriétaire peut modifier ce favori');
    }
    final updated = item.withFavorite(next);
    final res = await Supabase.instance.client
        .from('collection_items')
        .update({'metadata': updated.metadata})
        .eq('id', item.id)
        .eq('added_by', me)
        .select('id')
        .maybeSingle();
    if (res == null) {
      throw StateError('Impossible de mettre à jour le favori');
    }
    InventoryService.patchRow(item.id, (row) {
      row['metadata'] = updated.metadata;
    });
    CollectionRefresh.instance.touch();
    return updated;
  }

  final updated = item.withFavorite(next);
  InventoryService.patchRow(item.id, (row) {
    row['metadata'] = updated.metadata;
  });
  CollectionRefresh.instance.touch();
  return updated;
}
