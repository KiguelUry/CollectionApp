import 'package:collection_app/models/card_subcategory.dart';
import 'package:collection_app/models/collection_category.dart';
import 'package:collection_app/models/collection_item.dart';
import 'package:collection_app/screens/cards_collection_screen.dart';
import 'package:collection_app/screens/tcg/tcg_universe_binder_screen.dart';
import 'package:collection_app/services/card_catalog_service.dart';
import 'package:collection_app/utils/tcg_binder_layout.dart';
import 'package:collection_app/utils/tcg_hub_layout.dart';
import 'package:collection_app/utils/tcg_search_ranking.dart';
import 'package:collection_app/widgets/category_collection_tab_pane.dart';
import 'package:collection_app/widgets/tcg/tcg_catalog_card_tile.dart';
import 'package:collection_app/widgets/tcg/tcg_set_cover_card.dart';
import 'package:collection_app/models/collection_view_mode.dart';
import 'package:collection_app/models/tcg_set_info.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

CollectionItem _item({
  required String id,
  required String title,
  required String subcategory,
  bool wishlist = false,
  Map<String, dynamic>? metadata,
  String? imageUrl,
}) {
  return CollectionItem(
    id: id,
    title: title,
    category: CollectionCategory.card,
    subcategory: subcategory,
    isWishlist: wishlist,
    quantity: wishlist ? 0 : 1,
    imageUrl: imageUrl,
    metadata: metadata,
  );
}

Future<void> _setSize(WidgetTester tester, Size size) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({'ux_tip_cards_hub': true});
  });

  group('hub classeurs', () {
    test('partition actifs vs explorer, nouveaux univers dans le tiroir', () {
      final items = [
        _item(id: '1', title: 'Pikachu', subcategory: 'pokemon'),
        _item(
          id: '2',
          title: 'Sierra',
          subcategory: 'other',
          metadata: const {'card_universe': 'altered'},
        ),
      ];
      final part = partitionTcgHub(items);
      expect(part.active.map((e) => e.subcategory), contains(CardSubcategory.pokemon));
      expect(part.active.map((e) => e.subcategory), contains(CardSubcategory.altered));
      final explore = part.explore.map((e) => e.subcategory).toSet();
      expect(explore, contains(CardSubcategory.swu));
      expect(explore, contains(CardSubcategory.dragonball));
      expect(explore, contains(CardSubcategory.digimon));
      expect(explore, contains(CardSubcategory.lorcana));
    });

    test('stockage sans migration : univers hors contrainte → other', () {
      expect(CardSubcategory.altered.storageDbValue, 'other');
      expect(CardSubcategory.swu.storageDbValue, 'other');
      expect(CardSubcategory.pokemon.storageDbValue, 'pokemon');
      expect(
        CardSubcategory.resolve(
          subcategory: 'other',
          metadata: const {'card_universe': 'digimon'},
        ),
        CardSubcategory.digimon,
      );
    });

    testWidgets('hub : classeurs actifs, tiroir replié, zéro doublon d’actions',
        (tester) async {
      await _setSize(tester, const Size(360, 800));
      await tester.pumpWidget(
        MaterialApp(
          home: CardsCollectionScreen(
            debugItems: [
              _item(
                id: '1',
                title: 'Dracaufeu',
                subcategory: 'pokemon',
              ),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Mes classeurs'), findsOneWidget);
      expect(find.text('Cartes'), findsWidgets);
      expect(find.text('Toutes mes cartes'), findsOneWidget);
      expect(find.text('Wishlist'), findsOneWidget);
      expect(find.text('Extensions & Séries'), findsOneWidget);
      expect(find.text('Complétion'), findsOneWidget);
      expect(find.text('Desiderata'), findsOneWidget);
      expect(find.text('Import CSV'), findsOneWidget);
      expect(find.text('Modifs'), findsOneWidget);
      expect(find.text('Rechercher'), findsNothing);
      expect(find.text('Voir toute la collection'), findsNothing);
      expect(find.text('FR'), findsNothing);
      expect(find.byKey(const ValueKey('binder_pokemon')), findsOneWidget);
      expect(find.text('Altered'), findsNothing);

      await tester.ensureVisible(
        find.byKey(const ValueKey('explore_tcg_drawer')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('explore_tcg_drawer')));
      await tester.pumpAndSettle();
      expect(find.text('Altered'), findsOneWidget);
      expect(find.text('Star Wars: Unlimited'), findsOneWidget);
      expect(find.text('Dragon Ball Super'), findsOneWidget);
      expect(find.text('Digimon Card Game'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('hub 1440×900 sans overflow', (tester) async {
      await _setSize(tester, const Size(1440, 900));
      await tester.pumpWidget(
        const MaterialApp(home: CardsCollectionScreen(debugItems: [])),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Toutes mes cartes'), findsOneWidget);
    });
  });

  group('classeur 3×3', () {
    test('isolation, pagination et fusion sans schéma', () {
      final merged = TcgBinderLayout.mergeSlots(
        savedSlots: ['b', '', 'gone', 'a'],
        currentIds: ['a', 'b', 'c'],
      );
      // La carte disparue laisse sa pochette vide.
      expect(merged, ['b', '', '', 'a', 'c']);
      expect(TcgBinderLayout.pageCount(10, slots: 9), 2);
      expect(
        TcgBinderLayout.pageSlots(orderedSlots: merged, pageIndex: 0, slots: 9),
        ['b', null, null, 'a', 'c', null, null, null, null],
      );
      final swapped = TcgBinderLayout.swapSlots(['a', 'b', 'c'], 0, 2);
      expect(swapped, ['c', 'b', 'a']);
    });

    testWidgets('classeur n’affiche que l’univers ouvert', (tester) async {
      await _setSize(tester, const Size(1440, 900));
      await tester.pumpWidget(
        MaterialApp(
          home: TcgUniverseBinderScreen(
            subcategory: CardSubcategory.pokemon,
            debugItems: [
              _item(id: 'p1', title: 'Dracaufeu', subcategory: 'pokemon'),
              _item(id: 'o1', title: 'Luffy', subcategory: 'onepiece'),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Classeur'), findsWidgets);
      expect(find.text('Grille'), findsOneWidget);
      expect(find.text('Page 1 / 1'), findsOneWidget);
      expect(find.text('Luffy'), findsNothing);
      expect(find.byIcon(Icons.add), findsWidgets);
      expect(tester.takeException(), isNull);
    });

    testWidgets('rangement persisté en local', (tester) async {
      SharedPreferences.setMockInitialValues({
        'ux_tip_cards_hub': true,
        'tcg_binder_slots_v1_pokemon': ['p2', 'p1'],
      });
      await _setSize(tester, const Size(390, 800));
      await tester.pumpWidget(
        MaterialApp(
          home: TcgUniverseBinderScreen(
            subcategory: CardSubcategory.pokemon,
            debugItems: [
              _item(id: 'p1', title: 'Bulbizarre', subcategory: 'pokemon'),
              _item(id: 'p2', title: 'Salamèche', subcategory: 'pokemon'),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ranger'));
      await tester.pump();
      expect(find.text('Ranger ✓'), findsOneWidget);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getStringList('tcg_binder_slots_v1_pokemon'), ['p2', 'p1']);
    });
  });

  group('filtres et catalogues sombres', () {
    testWidgets('barre univers dans Toutes mes cartes', (tester) async {
      await _setSize(tester, const Size(360, 800));
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CategoryCollectionTabPane(
              items: [
                _item(id: '1', title: 'Pikachu', subcategory: 'pokemon'),
                _item(id: '2', title: 'Luffy', subcategory: 'onepiece'),
              ],
              category: CollectionCategory.card,
              ownedQuantityIndex: const {},
              groupActivityCounts: const {},
              holderFilterOptions: const [],
              groupNamesById: const {},
              boardgameGroups: const [],
              locations: const [],
              tags: const [],
              viewMode: CollectionViewMode.grid,
              mediaGroupByArtist: false,
              onMediaGroupByArtistChanged: (_) {},
              emptyHint: 'Vide',
              onReload: () async {},
              onDeleteItem: (_) async {},
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.textContaining('Tous'), findsWidgets);
      expect(find.textContaining('Pokémon'), findsWidgets);
      expect(find.textContaining('One Piece'), findsWidgets);
      await tester.tap(find.textContaining('One Piece').first);
      await tester.pump();
      expect(find.text('Luffy'), findsOneWidget);
      expect(find.text('Pikachu'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('tuile catalogue sombre 360 et 1440 sans overflow',
        (tester) async {
      for (final size in const [Size(360, 800), Size(1440, 900)]) {
        await _setSize(tester, size);
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Center(
                child: SizedBox(
                  width: 120,
                  height: 210,
                  child: TcgCatalogCardTile(
                    name: 'Dracaufeu',
                    subtitle: 'Flammes Obsidiennes · 125',
                    accent: Colors.amber,
                    owned: true,
                    onTap: () {},
                    onQuickAdd: () {},
                    onQuickWishlist: () {},
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        expect(tester.takeException(), isNull);
        expect(find.text('Dracaufeu'), findsOneWidget);
      }
    });

    testWidgets('set sans logo : carte sombre stylisée', (tester) async {
      await _setSize(tester, const Size(360, 800));
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 140,
              height: 120,
              child: TcgSetCoverCard(
                subcategory: CardSubcategory.onepiece,
                set: TcgSetInfo(
                  id: 'OP-01',
                  name: 'Romance Dawn',
                  code: 'OP-01',
                  seriesName: 'Boosters (OP)',
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('OP-01'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('recherche', () {
    test('image prioritaire, sous-titre set, fallback FR→EN', () async {
      final sorted = sortCatalogHitsPreferImage([
        {'title': 'Sans image', 'image_url': ''},
        {'title': 'Avec image', 'image_url': 'https://img'},
      ]);
      expect(sorted.first['title'], 'Avec image');
      expect(
        tcgSearchHitSubtitle({
          'set_name': 'Flammes Obsidiennes',
          'card_number': '125',
          'release_year': '2023',
        }),
        'Flammes Obsidiennes · #125 · 2023',
      );

      final calls = <String>[];
      final hits = await searchWithFrEnFallback<String>(
        lang: 'fr',
        searchLang: (lang) async {
          calls.add(lang);
          if (lang == 'fr') return [];
          return ['Charizard'];
        },
      );
      expect(calls, ['fr', 'en']);
      expect(hits, ['Charizard']);
    });

    test('métadonnées catalogue conservent le nom de set', () {
      final card = CardCatalogService.catalogCardFromSearchHit(
        {
          'title': 'Dracaufeu',
          'set_name': 'Set de Base',
          'card_number': '4',
          'tcgdex_id': 'base1-4',
          'image_url': 'https://img',
        },
        CardSubcategory.pokemon,
      );
      expect(card.setName, 'Set de Base');
    });
  });
}
