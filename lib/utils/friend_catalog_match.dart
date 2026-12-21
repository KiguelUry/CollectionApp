import '../models/collection_category.dart';
import '../models/collection_item.dart';
import '../models/friend_choice.dart';
import 'friend_item_overlap.dart';
import 'item_search.dart';

/// Copie d'un objet chez un ami, pour un prêt ou un message.
class FriendCatalogHit {
  final FriendChoice friend;
  final bool shareCollections;
  final CollectionItem item;

  const FriendCatalogHit({
    required this.friend,
    required this.shareCollections,
    required this.item,
  });
}

/// Même objet catalogue : id externe stable, sinon titre + catégorie.
bool catalogItemsMatch(CollectionItem a, CollectionItem b) {
  final left = overlapKeysForItem(a);
  final right = overlapKeysForItem(b);
  return left.any(right.contains);
}

/// Filtre une collection d'ami par catégorie et texte.
bool friendItemMatchesSearch(
  CollectionItem item, {
  CollectionCategory? category,
  String query = '',
}) {
  if (category != null && item.category != category) return false;
  final q = normalizeSearchText(query);
  if (q.isEmpty) return true;
  final title = normalizeSearchText(item.title);
  final original = normalizeSearchText(
    item.metadata?['original_title']?.toString() ?? '',
  );
  return title.contains(q) || original.contains(q);
}

String defaultLoanAskMessage(String title) {
  return 'Salut, j\'ai vu que tu as « $title ». '
      'Est-ce que je pourrais te l\'emprunter ?';
}
