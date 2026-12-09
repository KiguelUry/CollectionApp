import 'package:collection_app/models/collection_category.dart';
import 'package:collection_app/models/collection_item.dart';
import 'package:collection_app/services/import_duplicate_service.dart';
import 'package:flutter_test/flutter_test.dart';

CollectionItem _item({
  required String id,
  required String title,
  CollectionCategory category = CollectionCategory.movie,
  Map<String, dynamic>? metadata,
  int quantity = 1,
}) {
  return CollectionItem(
    id: id,
    title: title,
    category: category,
    isWishlist: false,
    quantity: quantity,
    metadata: metadata,
  );
}

void main() {
  test('normalizeTitle strip year + article', () {
    expect(
      ImportDuplicateService.normalizeTitle('The Matrix (1999)'),
      'matrix',
    );
    expect(
      ImportDuplicateService.normalizeTitle('Le Seigneur des anneaux'),
      'seigneur des anneaux',
    );
  });

  test('groupe par tmdb_id', () {
    final groups = ImportDuplicateService.findInList([
      _item(
        id: '1',
        title: 'Film A',
        metadata: {'tmdb_id': '42'},
      ),
      _item(
        id: '2',
        title: 'Film A (Director\'s Cut)',
        metadata: {'tmdb_id': '42'},
      ),
    ]);
    expect(groups.length, 1);
    expect(groups.first.items.length, 2);
    expect(groups.first.reason, contains('tmdb_id'));
  });

  test('groupe par titre proche sans id', () {
    final groups = ImportDuplicateService.findInList([
      _item(id: '1', title: 'Azul'),
      _item(id: '2', title: 'AZUL'),
    ]);
    expect(groups.length, 1);
    expect(groups.first.reason, contains('Titre'));
  });

  test('pas de groupe si titres différents', () {
    final groups = ImportDuplicateService.findInList([
      _item(id: '1', title: 'Azul'),
      _item(id: '2', title: 'Cascadia'),
    ]);
    expect(groups, isEmpty);
  });

  test('ignore fiche fantôme qty 0 (pas un vrai doublon)', () {
    final groups = ImportDuplicateService.findInList([
      _item(
        id: '1',
        title: 'The Vale of Eternity',
        category: CollectionCategory.boardgame,
        metadata: {'bgg_id': '99'},
        quantity: 1,
      ),
      _item(
        id: '2',
        title: 'The Vale of Eternity',
        category: CollectionCategory.boardgame,
        metadata: {'bgg_id': '99'},
        quantity: 0,
      ),
    ]);
    expect(groups, isEmpty);
  });

  test('_isPersonalOwnedCopy refuse copie groupe / autre auteur', () {
    final me = 'user-me';
    final personal = CollectionItem(
      id: '1',
      title: 'Azul',
      category: CollectionCategory.boardgame,
      isWishlist: false,
      quantity: 1,
      addedBy: me,
      metadata: {'bgg_id': '1'},
    );
    final inGroup = CollectionItem(
      id: '2',
      title: 'Azul',
      category: CollectionCategory.boardgame,
      isWishlist: false,
      quantity: 1,
      addedBy: me,
      groupId: 'group-1',
      metadata: {'bgg_id': '1'},
    );
    final otherPerson = CollectionItem(
      id: '3',
      title: 'Azul',
      category: CollectionCategory.boardgame,
      isWishlist: false,
      quantity: 1,
      addedBy: 'someone-else',
      locationUserId: me,
      metadata: {'bgg_id': '1'},
    );
    expect(ImportDuplicateService.isPersonalOwnedCopy(personal, me), isTrue);
    expect(ImportDuplicateService.isPersonalOwnedCopy(inGroup, me), isFalse);
    expect(ImportDuplicateService.isPersonalOwnedCopy(otherPerson, me), isFalse);
  });
}
