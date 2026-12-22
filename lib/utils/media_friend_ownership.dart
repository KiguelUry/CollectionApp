import '../models/collection_item.dart';
import 'friend_catalog_match.dart';

/// Amis (catalogue déjà filtré partage / masquage) qui possèdent [item].
List<FriendCatalogHit> friendsWhoOwnItem(
  CollectionItem item,
  List<FriendCatalogHit> catalog,
) {
  final seen = <String>{};
  return [
    for (final hit in catalog)
      if (!hit.item.isWishlist &&
          !hit.item.isSold &&
          catalogItemsMatch(item, hit.item) &&
          seen.add(hit.friend.profileId))
        hit,
  ];
}

/// Puce de carte : un ami → pseudo, plusieurs → `N amis`. `null` si aucun.
String? friendWhoHaveBadgeLabel(List<FriendCatalogHit> hits) {
  if (hits.isEmpty) return null;
  if (hits.length == 1) return hits.first.friend.username;
  return '${hits.length} amis';
}
