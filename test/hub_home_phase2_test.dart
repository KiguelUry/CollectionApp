import 'package:collection_app/models/collection_category.dart';
import 'package:collection_app/models/collection_item.dart';
import 'package:collection_app/models/user_collection_type.dart';
import 'package:collection_app/utils/category_hub_order.dart';
import 'package:collection_app/utils/collection_grid_layout.dart';
import 'package:collection_app/utils/hub_home_sections.dart';
import 'package:collection_app/widgets/hub/hub_collections_panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

HubTileEntry _cat(CollectionCategory c) => HubTileEntry.category(c);

CollectionItem _item({
  required String id,
  required CollectionCategory category,
  bool wishlist = false,
  String? subcategory,
}) {
  return CollectionItem(
    id: id,
    title: id,
    category: category,
    subcategory: subcategory,
    isWishlist: wishlist,
    quantity: 1,
  );
}

Future<void> _setSize(WidgetTester tester, Size size) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void main() {
  group('splitHubHomeTiles', () {
    test(
      'sépare les catégories peuplées des vides, perso toujours visibles',
      () {
        const custom = UserCollectionType(
          id: 'c1',
          name: 'Figurines maison',
          iconKey: 'toys',
          color: Colors.orange,
        );
        final sections = splitHubHomeTiles(
          tiles: [
            _cat(CollectionCategory.boardgame),
            _cat(CollectionCategory.book),
            _cat(CollectionCategory.movie),
            HubTileEntry.custom(custom),
          ],
          ownedCounts: {
            CollectionCategory.boardgame: 4,
            CollectionCategory.book: 0,
            CollectionCategory.movie: 0,
          },
          wishlistCounts: {
            CollectionCategory.boardgame: 0,
            CollectionCategory.book: 2,
            CollectionCategory.movie: 0,
          },
        );

        expect(sections.populated.map((e) => e.storageKey), [
          'c:boardgame',
          'c:book',
          'u:c1',
        ]);
        expect(sections.empty.map((e) => e.storageKey), ['c:movie']);
      },
    );
  });

  group('countNonEmptyCollections', () {
    test('ignore les catégories vides et compte wishlist + perso', () {
      final n = countNonEmptyCollections(
        items: [
          _item(id: 'g1', category: CollectionCategory.boardgame),
          _item(id: 'b1', category: CollectionCategory.book, wishlist: true),
          _item(
            id: 'x1',
            category: CollectionCategory.custom,
            subcategory: 'c1',
          ),
          _item(id: 'w1', category: CollectionCategory.watch),
        ],
        active: {
          CollectionCategory.boardgame,
          CollectionCategory.book,
          CollectionCategory.movie,
        },
      );
      expect(n, 3);
    });
  });

  test('libellés extra compacts tiennent sur tuile 360px', () {
    expect(
      hubCategoryExtraParts(duplicates: 2, expansions: 21, compact: true)
          .join(' · '),
      '2 doubles · 21 ext.',
    );
    expect(
      hubCategoryExtraParts(duplicates: 2, expansions: 21, compact: false)
          .join(' · '),
      'Double(s) : 2 · 21 extensions',
    );
  });

  test('hubColumnsForWidth : 2 mobile, 3 tablette, 4 desktop', () {
    expect(CollectionGridLayout.hubColumnsForWidth(360), 2);
    expect(CollectionGridLayout.hubColumnsForWidth(800), 3);
    expect(CollectionGridLayout.hubColumnsForWidth(1280), 4);
    expect(CollectionGridLayout.hubColumnsForWidth(1440), 4);
  });

  Future<void> pumpPanel(WidgetTester tester, Size size) async {
    await _setSize(tester, size);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          backgroundColor: const Color(0xFF121214),
          body: SingleChildScrollView(
            child: HubCollectionsPanel(
              tiles: [
                _cat(CollectionCategory.boardgame),
                _cat(CollectionCategory.book),
                _cat(CollectionCategory.movie),
                _cat(CollectionCategory.lego),
              ],
              ownedCounts: const {
                CollectionCategory.boardgame: 12,
                CollectionCategory.book: 0,
                CollectionCategory.movie: 0,
                CollectionCategory.lego: 0,
              },
              wishlistCounts: const {
                CollectionCategory.boardgame: 1,
                CollectionCategory.book: 3,
                CollectionCategory.movie: 0,
                CollectionCategory.lego: 0,
              },
              duplicateCounts: const {CollectionCategory.boardgame: 2},
              boardgameExpansionCount: 21,
              onOpen: (_) {},
              onManage: () {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('accueil : non vides visibles, tiroir vide replié', (
    tester,
  ) async {
    await pumpPanel(tester, const Size(360, 800));

    expect(find.text('Mes collections'), findsOneWidget);
    expect(find.text('Jeux de société'), findsOneWidget);
    expect(find.text('2 doubles · 21 ext.'), findsOneWidget);
    expect(find.textContaining('Double(s)'), findsNothing);
    expect(find.text('Livres'), findsOneWidget);
    expect(find.text('Films (physique)'), findsNothing);
    expect(find.text('Lego & maquettes'), findsNothing);
    expect(find.text('Explorer d’autres collections (2)'), findsOneWidget);
    expect(find.byKey(const Key('hub-manage-collections')), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.byKey(const Key('hub-explorer-toggle')));
    await tester.pumpAndSettle();
    expect(find.text('Films (physique)'), findsOneWidget);
    expect(find.text('Lego & maquettes'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('accueil desktop 1440×900 sans overflow', (tester) async {
    await pumpPanel(tester, const Size(1440, 900));
    expect(find.text('Mes collections'), findsOneWidget);
    expect(find.text('Explorer d’autres collections (2)'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
