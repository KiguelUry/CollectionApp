import 'package:collection_app/models/collection_category.dart';
import 'package:collection_app/models/collection_item.dart';
import 'package:collection_app/services/wishlist_suggestion_service.dart';
import 'package:collection_app/utils/barcode_code.dart';
import 'package:collection_app/utils/collection_grid_layout.dart';
import 'package:collection_app/widgets/collection_item_tile.dart';
import 'package:collection_app/widgets/wishlist_suggestions_banner.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

CollectionItem _album({
  bool wishlist = false,
  double? rating,
  String? location,
}) {
  return CollectionItem(
    id: 'a1',
    title: 'Night Visions',
    category: CollectionCategory.media,
    isWishlist: wishlist,
    quantity: wishlist ? 0 : 1,
    rating: rating,
    locationLabel: location,
    metadata: const {
      'artist': 'Imagine Dragons',
      'format': 'vinyl',
    },
  );
}

Future<void> _setSize(WidgetTester tester, Size size) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void main() {
  test('EAN : normalise espaces, ISBN et rejette le trop court', () {
    expect(extractBarcode(' 359697 4065826 '), '3596974065826');
    expect(extractBarcode('ISBN 978-2-07-036822-8'), '9782070368228');
    expect(extractBarcode('123'), isNull);
    expect(extractCode('ABCS 1502', allowCatalogNumber: true), 'ABCS 1502');
    expect(extractCode('ABCS 1502'), isNull);
    expect(extractCode('12', allowCatalogNumber: true), isNull);
  });

  test('suggestions Discogs repliées par défaut', () {
    expect(
      wishlistSuggestionsStartExpanded(CollectionCategory.media),
      isFalse,
    );
    expect(
      wishlistSuggestionsStartExpanded(CollectionCategory.book),
      isTrue,
    );
    expect(mediaWishlistSuggestionsTitle(8), 'Suggestions Discogs (8)');
  });

  testWidgets('grille vinyles : 2 colonnes sous 640 px', (tester) async {
    await _setSize(tester, const Size(360, 800));
    late int mobileCols;
    late int desktopCols;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) {
            mobileCols = CollectionGridLayout.mediaMobileColumns(context, 3);
            return const SizedBox();
          },
        ),
      ),
    );
    expect(mobileCols, 2);

    await _setSize(tester, const Size(1440, 900));
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) {
            desktopCols = CollectionGridLayout.mediaMobileColumns(context, 3);
            return const SizedBox();
          },
        ),
      ),
    );
    expect(desktopCols, 3);
  });

  testWidgets(
    'carte vinyle : puces vides cliquables, sans scroll horizontal ni poubelle',
    (tester) async {
      await _setSize(tester, const Size(360, 800));
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 168,
                height: 281,
                child: CollectionItemTile(
                  item: _album(),
                  category: CollectionCategory.media,
                  boardgameQuickEditGroups: const [],
                  onDelete: () {},
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(tester.takeException(), isNull);
      expect(find.byKey(const ValueKey('media_chip_rating')), findsOneWidget);
      expect(find.byKey(const ValueKey('media_chip_place')), findsOneWidget);
      expect(find.byKey(const ValueKey('media_chip_pressing')), findsOneWidget);
      expect(find.text('★ —'), findsNothing);
      expect(find.text('Lieu'), findsOneWidget);
      expect(find.text('Pressage'), findsOneWidget);
      expect(find.text('État'), findsOneWidget);
      expect(find.byIcon(Icons.delete_outline), findsNothing);
      expect(
        find.descendant(
          of: find.byType(CollectionItemTile),
          matching: find.byType(SingleChildScrollView),
        ),
        findsNothing,
      );

      await tester.tap(find.byKey(const ValueKey('media_chip_rating')));
      await tester.pumpAndSettle();
      expect(find.text('Ma note'), findsOneWidget);
    },
  );

  testWidgets('carte vinyle desktop 1440 : pas d’overflow', (tester) async {
    await _setSize(tester, const Size(1440, 900));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 190,
              height: 303,
              child: CollectionItemTile(
                item: _album(rating: 4.5, location: 'Salon'),
                category: CollectionCategory.media,
                boardgameQuickEditGroups: const [],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.text('4.5'), findsOneWidget);
    expect(find.text('Salon'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(CollectionItemTile),
        matching: find.byType(SingleChildScrollView),
      ),
      findsNothing,
    );
  });

  testWidgets('wishlist vinyle : puce Vu à… même vide', (tester) async {
    await _setSize(tester, const Size(360, 800));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 168,
            height: 281,
            child: CollectionItemTile(
              item: _album(wishlist: true),
              category: CollectionCategory.media,
              boardgameQuickEditGroups: const [],
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.byKey(const ValueKey('media_chip_seen')), findsOneWidget);
    expect(find.text('€ —'), findsOneWidget);
    expect(find.byKey(const ValueKey('media_chip_rating')), findsOneWidget);
  });

  testWidgets('suggestions Discogs masquées jusqu’au dépliage', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: WishlistSuggestionsBanner(
            category: CollectionCategory.media,
            debugSuggestions: [
              WishlistSuggestion(
                title: 'The Dark Side of the Moon',
                reason: 'Populaire sur Discogs',
                category: CollectionCategory.media,
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Suggestions Discogs (1)'), findsOneWidget);
    expect(find.text('The Dark Side of the Moon'), findsNothing);

    await tester.tap(find.text('Suggestions Discogs (1)'));
    await tester.pumpAndSettle();
    expect(find.text('The Dark Side of the Moon'), findsOneWidget);
    expect(find.text('Populaire sur Discogs'), findsOneWidget);
  });
}
