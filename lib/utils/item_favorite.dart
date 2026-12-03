import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/collection_item.dart';
import '../services/collection_refresh.dart';

/// Bascule le favori / priorité wishlist (`metadata.is_favorite`) et notifie la grille.
///
/// **Seul le propriétaire (`added_by`) peut modifier** — un ami sur ton profil
/// ne peut pas basculer ton cœur (même si une ancienne policy RLS le permettait).
Future<CollectionItem> toggleItemFavorite(CollectionItem item) async {
  final me = Supabase.instance.client.auth.currentUser?.id;
  if (me == null) {
    throw StateError('Non connecté');
  }
  final owner = item.addedBy?.trim();
  if (owner != null && owner.isNotEmpty && owner != me) {
    throw StateError('Seul le propriétaire peut modifier ce favori');
  }

  final next = !item.isFavorite;
  final updated = item.withFavorite(next);
  final res = await Supabase.instance.client
      .from('collection_items')
      .update({'metadata': updated.metadata})
      .eq('id', item.id)
      .eq('added_by', me)
      .select('id')
      .maybeSingle();
  if (res == null) {
    throw StateError('Seul le propriétaire peut modifier ce favori');
  }
  CollectionRefresh.instance.bump();
  return updated;
}
