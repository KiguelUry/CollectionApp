import '../models/collection_item.dart';
import '../models/friend_choice.dart';
import '../utils/friend_catalog_match.dart';
import 'friend_service.dart';

/// Cherche, chez les amis dont la collection est visible, qui possède un objet.
class FriendLoanLookup {
  FriendLoanLookup({FriendService? friends})
      : _friends = friends ?? FriendService();

  final FriendService _friends;
  List<Map<String, dynamic>>? _rows;
  final Map<String, List<CollectionItem>> _collections = {};

  Future<List<Map<String, dynamic>>> friendRows() async {
    return _rows ??= await _friends.fetchFriends();
  }

  Future<List<FriendCatalogHit>> visibleCatalog() async {
    final rows = await friendRows();
    final hits = <FriendCatalogHit>[];
    for (final row in rows) {
      final id = row['profile_id'] as String? ?? '';
      if (id.isEmpty) continue;
      if (!await _friends.canViewFriendCollection(id)) continue;
      try {
        final items = _collections[id] ??=
            await _friends.fetchFriendCollectionItems(id);
        final friend = FriendChoice.fromFriendRow(row);
        final shared = row['share_collections'] == true;
        for (final item in items) {
          hits.add(
            FriendCatalogHit(
              friend: friend,
              shareCollections: shared,
              item: item,
            ),
          );
        }
      } catch (_) {
        // Collection devenue illisible : on passe à l'ami suivant.
      }
    }
    return hits;
  }

  Future<List<FriendCatalogHit>> ownersOf(CollectionItem item) async {
    final catalog = await visibleCatalog();
    return [
      for (final hit in catalog)
        if (catalogItemsMatch(item, hit.item)) hit,
    ];
  }
}
