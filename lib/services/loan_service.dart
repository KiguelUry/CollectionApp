import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/collection_item.dart';
import '../utils/collection_item_scope.dart';
import '../utils/supabase_embeds.dart';
import 'inventory_service.dart';

class LoanService {
  final _client = Supabase.instance.client;

  static const _select = SupabaseEmbeds.collectionItemWithLoan;

  /// Objets actuellement prêtés (par toi).
  Future<List<CollectionItem>> fetchActiveLoans() async {
    final userId = CollectionItemScope.currentUserId;
    if (userId == null) return [];

    // Réutilise le cache inventaire (0 SQL si le hub a déjà chargé).
    final items = await InventoryService().fetchOwnedItems();
    return items
        .where(
          (i) =>
              (i.loanedToId != null && i.loanedToId!.isNotEmpty) ||
              (i.loanedToName != null && i.loanedToName!.trim().isNotEmpty),
        )
        .toList()
      ..sort((a, b) {
        // Plus vieux d'abord (à récupérer en tête).
        final aa = a.loanedAt;
        final bb = b.loanedAt;
        if (aa == null && bb == null) return 0;
        if (aa == null) return 1;
        if (bb == null) return -1;
        return aa.compareTo(bb);
      });
  }

  Future<CollectionItem> lendToFriend({
    required String itemId,
    required String profileId,
    required String displayName,
  }) async {
    final row = await _client
        .from('collection_items')
        .update({
          'loaned_to_id': profileId,
          'loaned_to_name': displayName.trim(),
          'loaned_at': DateTime.now().toUtc().toIso8601String(),
        })
        .eq('id', itemId)
        .select(_select)
        .single();

    return CollectionItem.fromJson(Map<String, dynamic>.from(row));
  }

  Future<CollectionItem> lendToExternal({
    required String itemId,
    required String name,
  }) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      throw Exception('Indique le nom de la personne');
    }

    final row = await _client
        .from('collection_items')
        .update({
          'loaned_to_id': null,
          'loaned_to_name': trimmed,
          'loaned_at': DateTime.now().toUtc().toIso8601String(),
        })
        .eq('id', itemId)
        .select(_select)
        .single();

    return CollectionItem.fromJson(Map<String, dynamic>.from(row));
  }

  Future<CollectionItem> returnItem(String itemId) async {
    final row = await _client
        .from('collection_items')
        .update({
          'loaned_to_id': null,
          'loaned_to_name': null,
          'loaned_at': null,
        })
        .eq('id', itemId)
        .select(_select)
        .single();

    return CollectionItem.fromJson(Map<String, dynamic>.from(row));
  }
}
