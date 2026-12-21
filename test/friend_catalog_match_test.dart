import 'package:collection_app/models/app_notification.dart';
import 'package:collection_app/models/collection_category.dart';
import 'package:collection_app/models/collection_item.dart';
import 'package:collection_app/utils/friend_catalog_match.dart';
import 'package:collection_app/utils/notification_grouping.dart';
import 'package:flutter_test/flutter_test.dart';

CollectionItem _item(
  String id,
  String title, {
  CollectionCategory category = CollectionCategory.boardgame,
  String? bgg,
}) {
  return CollectionItem(
    id: id,
    title: title,
    category: category,
    metadata: bgg == null ? null : {'bgg_id': bgg},
    isWishlist: false,
  );
}

void main() {
  test('deux copies du même bgg_id se reconnaissent malgré un titre différent', () {
    expect(
      catalogItemsMatch(
        _item('a', 'Radlands', bgg: '329839'),
        _item('b', 'Radlands FR', bgg: '329839'),
      ),
      isTrue,
    );
  });

  test('la recherche ami ignore accents et filtre la catégorie', () {
    final item = _item('a', 'Éclipse');
    expect(friendItemMatchesSearch(item, query: 'eclipse'), isTrue);
    expect(
      friendItemMatchesSearch(
        item,
        category: CollectionCategory.book,
        query: 'eclipse',
      ),
      isFalse,
    );
  });

  test('un message ami n’est pas une recommandation à accepter', () {
    final n = AppNotification(
      id: '1',
      recipientId: 'me',
      senderId: 'ami',
      type: AppNotificationType.itemRecommendation,
      createdAt: DateTime(2026, 12, 21),
      payload: const {
        'kind': 'friend_message',
        'sender_username': 'Lea',
        'title': 'Radlands',
        'message': 'On peut se le prêter ?',
      },
    );
    expect(n.isFriendMessage, isTrue);
    expect(n.isInformational, isTrue);
    expect(notificationTitle(n), 'Lea t\'a écrit à propos de « Radlands »');
  });
}
