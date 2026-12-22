import 'package:collection_app/models/collection_category.dart';
import 'package:collection_app/models/collection_item.dart';
import 'package:collection_app/navigation/category_entry.dart';
import 'package:collection_app/screens/cards_collection_screen.dart';
import 'package:collection_app/screens/home_screen.dart';
import 'package:collection_app/screens/lego_collection_screen.dart';
import 'package:collection_app/screens/movie_collection_screen.dart';
import 'package:collection_app/screens/videogame_collection_screen.dart';
import 'package:collection_app/utils/collection_grid_layout.dart';
import 'package:collection_app/utils/tcg_card_display.dart';
import 'package:collection_app/widgets/collection_item_tile.dart';
import 'package:collection_app/widgets/wishlist_suggestions_banner.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

CollectionItem _card({
  int quantity = 1,
  bool wishlist = false,
  Map<String, dynamic>? metadata,
  double? purchasePrice,
}) {
  return CollectionItem(
    id: 'c1',
    title: 'Dracaufeu',
    category: CollectionCategory.card,
    subcategory: 'pokemon',
    isWishlist: wishlist,
    quantity: wishlist ? 0 : quantity,
    purchasePrice: purchasePrice,
    metadata: metadata ??
        const {
          'set_name': 'Flammes Obsidiennes',
          'card_number': '125',
          'set_total': '197',
          'condition': 'near_mint',
          'rarity': 'Holo Rare',
        },
  );
}

Future<void> _setSize(WidgetTester tester, Size size) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Size _cardTileSize(Size screen, {required int columns}) {
  const padding = 24.0;
  const spacing = CollectionGridLayout.gridCrossSpacing;
  final cellW = (screen.width - padding - spacing * (columns - 1)) / columns;
  final cellH = cellW / CollectionGridLayout.tcgCardArtAspect +
      CollectionGridLayout.tcgCardMaxFooterHeight;
  return Size(cellW, cellH);
}

Future<void> _pumpTile(
  WidgetTester tester, {
  required Size screen,
  required CollectionItem item,
  int ownedQuantity = 1,
  bool showDuplicateBadge = false,
  VoidCallback? onDelete,
}) async {
  await _setSize(tester, screen);
  final columns = screen.width < 640 ? 2 : 7;
  final tileSize = _cardTileSize(screen, columns: columns);
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Center(
          child: SizedBox(
            width: tileSize.width,
            height: tileSize.height,
            child: CollectionItemTile(
              item: item,
              category: CollectionCategory.card,
              totalQuantity: ownedQuantity,
              ownedQuantity: ownedQuantity,
              showDuplicateBadge: showDuplicateBadge,
              onDelete: onDelete,
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({
      'ux_tip_cards_hub': true,
    });
  });

  group('routage accueil → hubs dédiés', () {
    test('Cartes, Jeux vidéo, Films et Lego ouvrent leur hub', () {
      expect(
        collectionCategoryEntryScreen(CollectionCategory.card),
        isA<CardsCollectionScreen>(),
      );
      expect(
        collectionCategoryEntryScreen(CollectionCategory.videogame),
        isA<VideogameCollectionScreen>(),
      );
      expect(
        collectionCategoryEntryScreen(CollectionCategory.movie),
        isA<MovieCollectionScreen>(),
      );
      expect(
        collectionCategoryEntryScreen(CollectionCategory.lego),
        isA<LegoCollectionScreen>(),
      );
      expect(
        collectionCategoryEntryScreen(CollectionCategory.card),
        isNot(isA<HomeScreen>()),
      );
    });

    testWidgets(
      'tap catégorie Cartes pousse le hub, pas la grille brute',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            home: Builder(
              builder: (context) => Scaffold(
                body: TextButton(
                  onPressed: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => collectionCategoryEntryScreen(
                          CollectionCategory.card,
                        ),
                      ),
                    );
                  },
                  child: const Text('Ouvrir Cartes'),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Ouvrir Cartes'));
        await tester.pumpAndSettle();

        expect(find.byType(CardsCollectionScreen), findsOneWidget);
        expect(find.byType(HomeScreen), findsNothing);
        expect(find.text('Toutes mes cartes'), findsOneWidget);
        expect(find.text('Wishlist'), findsOneWidget);
        expect(find.text('Complétion'), findsOneWidget);
        expect(find.text('Import CSV'), findsOneWidget);
      },
    );
  });

  group('tuiles Cartes TCG', () {
    test('ligne secondaire Set / n°', () {
      expect(
        tcgCardTileSecondaryLine(_card()),
        'Flammes Obsidiennes · 125/197',
      );
      expect(
        tcgCardTileSecondaryLine(
          _card(metadata: const {}),
        ),
        'Pokémon',
      );
    });

    test('suggestions wishlist cartes repliées par défaut', () {
      expect(
        wishlistSuggestionsStartExpanded(CollectionCategory.card),
        isFalse,
      );
    });

    testWidgets(
      'pas de bandeau blanc ni poubelle, badge ×N seulement si > 1',
      (tester) async {
        await _pumpTile(
          tester,
          screen: const Size(360, 800),
          item: _card(),
          onDelete: () {},
        );

        expect(tester.takeException(), isNull);
        expect(find.byIcon(Icons.delete_outline), findsNothing);
        expect(find.byKey(const ValueKey('tcg_qty_badge')), findsNothing);
        expect(find.text('×1'), findsNothing);
        expect(find.text('Dracaufeu'), findsOneWidget);
        expect(find.text('Flammes Obsidiennes · 125/197'), findsOneWidget);
        expect(find.byKey(const ValueKey('tcg_card_footer')), findsOneWidget);

        final shell = tester.widget<AnimatedContainer>(
          find.byKey(const ValueKey('tcg_card_shell')),
        );
        final deco = shell.decoration! as BoxDecoration;
        expect(deco.color, const Color(0xFF16161B));
        expect(
          find.descendant(
            of: find.byType(CollectionItemTile),
            matching: find.byType(SingleChildScrollView),
          ),
          findsNothing,
        );
      },
    );

    testWidgets('badge ×2 si quantité > 1, sans overflow 360×800',
        (tester) async {
      await _pumpTile(
        tester,
        screen: const Size(360, 800),
        item: _card(quantity: 2),
        ownedQuantity: 2,
        showDuplicateBadge: true,
        onDelete: () {},
      );
      expect(tester.takeException(), isNull);
      expect(find.text('×2'), findsOneWidget);
      expect(find.byIcon(Icons.delete_outline), findsNothing);
    });

    testWidgets('tuile carte desktop 1440×900 sans overflow', (tester) async {
      await _pumpTile(
        tester,
        screen: const Size(1440, 900),
        item: _card(
          quantity: 3,
          metadata: const {
            'set_name': 'Flammes Obsidiennes',
            'card_number': '125',
            'set_total': '197',
            'condition': 'near_mint',
            'is_graded': true,
            'grading_company': 'psa',
            'grade': '10',
            'rarity': 'Reverse Holo',
          },
          purchasePrice: 42,
        ),
        ownedQuantity: 3,
        showDuplicateBadge: true,
        onDelete: () {},
      );
      expect(tester.takeException(), isNull);
      expect(find.text('×3'), findsOneWidget);
      expect(find.text('PSA 10'), findsOneWidget);
      expect(find.byIcon(Icons.delete_outline), findsNothing);
    });

    testWidgets('wishlist carte 360×800 sans overflow', (tester) async {
      await _pumpTile(
        tester,
        screen: const Size(360, 800),
        item: _card(wishlist: true, purchasePrice: 18),
        ownedQuantity: 0,
      );
      expect(tester.takeException(), isNull);
      expect(find.byIcon(Icons.delete_outline), findsNothing);
      expect(find.text('×1'), findsNothing);
    });
  });

  group('hubs sans overflow', () {
    Future<void> pumpHub(WidgetTester tester, Widget hub, Size size) async {
      await _setSize(tester, size);
      await tester.pumpWidget(MaterialApp(home: hub));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }

    for (final size in const [Size(360, 800), Size(1440, 900)]) {
      testWidgets('hub Cartes ${size.width.toInt()}×${size.height.toInt()}',
          (tester) async {
        await pumpHub(tester, const CardsCollectionScreen(), size);
        expect(find.text('Cartes'), findsWidgets);
        expect(find.text('Toutes mes cartes'), findsOneWidget);
        expect(find.text('Wishlist'), findsOneWidget);
        expect(find.text('Extensions & Séries'), findsOneWidget);
        expect(find.text('Import CSV'), findsOneWidget);
      });

      testWidgets('hub Jeux vidéo ${size.width.toInt()}×${size.height.toInt()}',
          (tester) async {
        await pumpHub(tester, const VideogameCollectionScreen(), size);
        expect(find.text('Mes jeux vidéo'), findsOneWidget);
        expect(find.text('À jouer'), findsOneWidget);
        expect(find.text('Import Steam'), findsOneWidget);
      });

      testWidgets('hub Films ${size.width.toInt()}×${size.height.toInt()}',
          (tester) async {
        await pumpHub(tester, const MovieCollectionScreen(), size);
        expect(find.text('Ma collection'), findsOneWidget);
        expect(find.text('À voir'), findsOneWidget);
        expect(find.text('Import Letterboxd'), findsOneWidget);
      });

      testWidgets('hub Lego ${size.width.toInt()}×${size.height.toInt()}',
          (tester) async {
        await pumpHub(tester, const LegoCollectionScreen(), size);
        expect(find.text('Tous les sets'), findsOneWidget);
        expect(find.text('À monter'), findsOneWidget);
        expect(find.text('Wishlist'), findsOneWidget);
      });
    }
  });
}
