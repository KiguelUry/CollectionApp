import 'package:collection_app/models/collection_category.dart';
import 'package:collection_app/models/collection_item.dart';
import 'package:collection_app/navigation/add_flow_navigation.dart';
import 'package:collection_app/services/collection_display_preferences.dart';
import 'package:collection_app/services/cover_image_recovery.dart';
import 'package:collection_app/utils/collection_grid_layout.dart';
import 'package:collection_app/widgets/collection_item_tile.dart';
import 'package:collection_app/widgets/fail_safe_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> _setSize(WidgetTester tester, Size size) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

CollectionItem _game() {
  return CollectionItem(
    id: 'g1',
    title: '7 Wonders',
    category: CollectionCategory.boardgame,
    isWishlist: false,
    quantity: 1,
    minPlayers: 2,
    maxPlayers: 7,
    playingTime: 30,
    locationLabel: 'Braine-l\'Alleud',
    metadata: const {'bgg_avg_rating': 7.8},
  );
}

CollectionItem _album() {
  return CollectionItem(
    id: 'a1',
    title: 'Night Visions',
    category: CollectionCategory.media,
    isWishlist: false,
    quantity: 1,
    locationLabel: 'Braine-l\'Alleud',
    metadata: const {'artist': 'Imagine Dragons', 'format': 'vinyl'},
  );
}

CollectionItem _book() {
  return CollectionItem(
    id: 'b1',
    title: 'Le Nom du vent',
    category: CollectionCategory.book,
    isWishlist: false,
    quantity: 1,
  );
}

CollectionItem _card() {
  return CollectionItem(
    id: 'c1',
    title: 'Dracaufeu',
    category: CollectionCategory.card,
    isWishlist: false,
    quantity: 1,
    metadata: const {
      'set_name': 'Flammes Obsidiennes',
      'card_number': '125/197',
    },
  );
}

double _cellWidth(double screen, int columns) {
  const padding = 24.0;
  const spacing = CollectionGridLayout.gridCrossSpacing;
  return (screen - padding - spacing * (columns - 1)) / columns;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'après un ajout, on reste sur Collection ou Wishlist sans revenir au hub',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (hubContext) => Scaffold(
              body: TextButton(
                onPressed: () {
                  Navigator.push(
                    hubContext,
                    MaterialPageRoute<void>(
                      builder: (_) => const _CollectionHost(wishlist: true),
                    ),
                  );
                },
                child: const Text('Hub jeux'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Hub jeux'));
      await tester.pumpAndSettle();
      expect(find.text('Wishlist jeux'), findsOneWidget);

      await tester.tap(find.text('Ajouter'));
      await tester.pumpAndSettle();
      expect(find.text('Recherche BGG'), findsOneWidget);

      await tester.tap(find.text('Choisir'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Valider'));
      await tester.pumpAndSettle();

      expect(find.text('Wishlist jeux'), findsOneWidget);
      expect(find.text('Hub jeux'), findsNothing);
      expect(find.text('Recherche BGG'), findsNothing);
    },
  );

  test('échec image : éviction du coupe-circuit et retry limité', () {
    clearFailedImageUrls();
    markImageUrlFailed('https://example.com/cover.jpg', soft: true);
    expect(isImageUrlFailed('https://example.com/cover.jpg'), isTrue);

    evictFailedCoverImages(urls: const ['https://example.com/cover.jpg']);
    expect(isImageUrlFailed('https://example.com/cover.jpg'), isFalse);
    expect(coverMaxRetries, 2);
    expect(coverRetryDelays, hasLength(2));
    expect(coverRetryDelays.first < coverRetryDelays.last, isTrue);
  });

  test('densité mobile : 3 colonnes par défaut, toggle persisté', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = CollectionDisplayPreferences.instance;
    prefs.resetForTest();
    await prefs.load();
    expect(prefs.gridMobileColumns, 3);

    await prefs.setGridMobileColumns(2);
    expect(prefs.gridMobileColumns, 2);
    final stored = await SharedPreferences.getInstance();
    expect(stored.getInt('collection_grid_mobile_columns_v2'), 2);

    await prefs.toggleGridMobileColumns();
    expect(prefs.gridMobileColumns, 3);
  });

  testWidgets('grilles GSM 360×800 : 3 colonnes, puces lisibles, sans overflow',
      (tester) async {
    await _setSize(tester, const Size(360, 800));
    late int boardCols;
    late int mediaCols;
    late int cardCols;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) {
            boardCols = CollectionGridLayout.columns(context, mobile: 3);
            mediaCols = CollectionGridLayout.mediaMobileColumns(context, 3);
            cardCols = CollectionGridLayout.tcgMobileColumns(context, 3);
            return const SizedBox();
          },
        ),
      ),
    );
    expect(boardCols, 3);
    expect(mediaCols, 3);
    expect(cardCols, 3);

    Future<void> pumpTile(CollectionItem item, CollectionCategory category,
        double height) async {
      final width = _cellWidth(360, 3);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: width,
                height: height,
                child: CollectionItemTile(
                  item: item,
                  category: category,
                  boardgameQuickEditGroups: const [],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(find.byIcon(Icons.delete_outline), findsNothing);
    }

    final boardW = _cellWidth(360, 3);
    await pumpTile(
      _game(),
      CollectionCategory.boardgame,
      boardW + CollectionGridLayout.boardgameMaxFooterHeight,
    );
    expect(find.text('Braine-l\'Alleud'), findsOneWidget);
    expect(find.byIcon(Icons.place_outlined), findsOneWidget);

    final mediaW = _cellWidth(360, 3);
    await pumpTile(
      _album(),
      CollectionCategory.media,
      mediaW + CollectionGridLayout.mediaMaxFooterHeight,
    );
    expect(find.byKey(const ValueKey('media_chip_place')), findsOneWidget);
    expect(find.text('Braine-l\'Alleud'), findsOneWidget);

    await pumpTile(_book(), CollectionCategory.book, boardW / 0.68);
    await pumpTile(
      _card(),
      CollectionCategory.card,
      boardW / CollectionGridLayout.tcgCardArtAspect +
          CollectionGridLayout.tcgCardMaxFooterHeight,
    );

    // 2 colonnes : toujours sans overflow.
    final wide = _cellWidth(360, 2);
    await pumpTile(
      _game(),
      CollectionCategory.boardgame,
      wide + CollectionGridLayout.boardgameMaxFooterHeight,
    );
    await pumpTile(
      _album(),
      CollectionCategory.media,
      wide + CollectionGridLayout.mediaMaxFooterHeight,
    );
  });
}

class _CollectionHost extends StatelessWidget {
  const _CollectionHost({required this.wishlist});

  final bool wishlist;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(wishlist ? 'Wishlist jeux' : 'Tous les jeux')),
      body: Center(
        child: TextButton(
          onPressed: () {
            showDialog<void>(
              context: context,
              builder: (searchContext) => AlertDialog(
                title: const Text('Recherche BGG'),
                actions: [
                  TextButton(
                    onPressed: () {
                      showDialog<void>(
                        context: searchContext,
                        builder: (optionsContext) => AlertDialog(
                          title: const Text('Options'),
                          actions: [
                            TextButton(
                              onPressed: () => popBackToHostPage(context),
                              child: const Text('Valider'),
                            ),
                          ],
                        ),
                      );
                    },
                    child: const Text('Choisir'),
                  ),
                ],
              ),
            );
          },
          child: const Text('Ajouter'),
        ),
      ),
    );
  }
}
