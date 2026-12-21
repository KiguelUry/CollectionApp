import 'package:collection_app/models/collection_category.dart';
import 'package:collection_app/models/collection_item.dart';
import 'package:collection_app/utils/collection_pick_dedupe.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('déduplique par id, bgg_id et titre', () {
    final items = [
      CollectionItem(
        id: 'a',
        title: 'The Vale of Eternity',
        category: CollectionCategory.boardgame,
        isWishlist: false,
        metadata: {'bgg_id': '100'},
        imageUrl: 'https://img/a.jpg',
      ),
      CollectionItem(
        id: 'b',
        title: 'The Vale of Eternity',
        category: CollectionCategory.boardgame,
        isWishlist: false,
        metadata: {'bgg_id': '100'},
        imageUrl: 'https://img/b.jpg',
      ),
      CollectionItem(
        id: 'c',
        title: 'Zenith',
        category: CollectionCategory.boardgame,
        isWishlist: false,
      ),
    ];
    final out = dedupeCollectionItemsForPick(items);
    expect(out, hasLength(2));
    expect(out.map((i) => i.id), ['a', 'c']);
  });

  test('ludothèque : retire quantité 0 et garde le jeu de groupe', () {
    final items = [
      CollectionItem(
        id: 'ghost',
        title: 'The Vale of Eternity',
        category: CollectionCategory.boardgame,
        isWishlist: false,
        quantity: 0,
        metadata: {'bgg_id': '385529'},
      ),
      CollectionItem(
        id: 'owned',
        title: 'The Vale of Eternity',
        category: CollectionCategory.boardgame,
        isWishlist: false,
        quantity: 1,
        groupId: 'group-1',
        metadata: {'bgg_id': '385529'},
      ),
      CollectionItem(
        id: 'trio',
        title: 'Trio',
        category: CollectionCategory.boardgame,
        isWishlist: false,
        quantity: 0,
        groupId: 'group-1',
      ),
      CollectionItem(
        id: 'eternal',
        title: 'Eternal Decks',
        category: CollectionCategory.boardgame,
        isWishlist: false,
        quantity: 1,
        groupId: 'group-1',
        addedBy: 'mom',
      ),
    ];
    final out = boardgameLudothequeItems(items);
    expect(out.map((i) => i.id), ['owned', 'eternal']);
  });
}
