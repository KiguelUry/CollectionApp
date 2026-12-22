import 'package:collection_app/models/card_subcategory.dart';
import 'package:collection_app/models/collection_category.dart';
import 'package:collection_app/models/collection_item.dart';
import 'package:collection_app/models/tcg_set_info.dart';
import 'package:collection_app/screens/cards_collection_screen.dart';
import 'package:collection_app/screens/tcg/tcg_completion_screen.dart';
import 'package:collection_app/screens/tcg/tcg_universe_binder_screen.dart';
import 'package:collection_app/services/tcg_completion_service.dart';
import 'package:collection_app/utils/tcg_binder_layout.dart';
import 'package:collection_app/widgets/tcg/tcg_binder_cover.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

CollectionItem _item({
  required String id,
  required String title,
  required String subcategory,
  Map<String, dynamic>? metadata,
  int quantity = 1,
}) {
  return CollectionItem(
    id: id,
    title: title,
    category: CollectionCategory.card,
    subcategory: subcategory,
    isWishlist: false,
    quantity: quantity,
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

  group('pagination classeur', () {
    test('4+4 / 9+9 sur PC, 4 et 9 sur GSM, saut de page', () {
      expect(TcgBinderPaging.isWide(1440), isTrue);
      expect(TcgBinderPaging.isWide(360), isFalse);
      expect(
        TcgBinderPaging.pocketsPerSpread(wide: true, dense: false),
        8,
      );
      expect(
        TcgBinderPaging.pocketsPerSpread(wide: true, dense: true),
        18,
      );
      expect(
        TcgBinderPaging.pocketsPerSpread(wide: false, dense: false),
        4,
      );
      expect(
        TcgBinderPaging.pocketsPerSpread(wide: false, dense: true),
        9,
      );

      const slots = 20;
      final pages4 = TcgBinderLayout.pageCount(slots, slots: 4);
      expect(pages4, 5);
      expect(
        TcgBinderPaging.indicator(pageIndex: 0, pageCount: pages4, wide: true),
        'Pages 1–2 / 5',
      );
      expect(
        TcgBinderPaging.indicator(pageIndex: 0, pageCount: pages4, wide: false),
        'Page 1 / 5',
      );

      final pages9 = TcgBinderLayout.pageCount(slots, slots: 9);
      expect(pages9, 3);
      expect(
        TcgBinderPaging.pageIndexFromJump(5, pageCount: 5, wide: true),
        4,
      );
      expect(
        TcgBinderPaging.pageIndexFromJump(5, pageCount: 5, wide: false),
        4,
      );
      expect(
        TcgBinderPaging.indicator(
          pageIndex: 4,
          pageCount: 5,
          wide: true,
        ),
        'Page 5 / 5',
      );
    });
  });

  group('complétion TCG', () {
    test('Magic compte ses séries, noms lisibles, singulier 1 carte', () {
      final stats = TcgCompletionService.computeFromItems([
        _item(
          id: 'm1',
          title: 'Lightning Bolt',
          subcategory: 'magic',
          metadata: const {'set_name': 'Dominaria United'},
        ),
        _item(
          id: 'm2',
          title: 'Counterspell',
          subcategory: 'magic',
          metadata: const {'set_name': 'Dominaria United'},
        ),
        _item(
          id: 'm3',
          title: 'Shock',
          subcategory: 'magic',
          metadata: const {'set_name': 'The Brothers\' War'},
        ),
        _item(
          id: 'm4',
          title: 'Opt',
          subcategory: 'magic',
          metadata: const {'set_name': 'The Brothers\' War'},
        ),
        _item(
          id: 'p1',
          title: 'Pikachu',
          subcategory: 'pokemon',
          metadata: const {
            'set_id': 'swsh12.5',
            'set_name': 'swsh12.5',
            'set_total': '160',
          },
        ),
      ]);

      final magic = stats.firstWhere((s) => s.subcategory == CardSubcategory.magic);
      expect(magic.ownedCards, 4);
      expect(magic.setsTouched, 2);
      expect(magic.ownedLabel, '4 cartes');
      expect(
        magic.topSets.map((e) => e.displayName),
        containsAll(['Dominaria United', 'The Brothers\' War']),
      );

      final pokemon =
          stats.firstWhere((s) => s.subcategory == CardSubcategory.pokemon);
      expect(pokemon.ownedCards, 1);
      expect(pokemon.ownedLabel, '1 carte');
      expect(pokemon.setsTouched, 1);

      final enriched = TcgCompletionService.applyCatalog(
        stats: stats,
        catalog: {
          CardSubcategory.pokemon: const [
            TcgSetInfo(
              id: 'swsh12.5',
              name: 'Crown Zenith',
              nameFr: 'Zénith Suprême',
              code: 'CRZ',
              seriesName: 'Sword & Shield',
              totalCards: 160,
            ),
          ],
        },
      );
      final poke = enriched
          .firstWhere((s) => s.subcategory == CardSubcategory.pokemon);
      expect(poke.topSets.single.displayName, 'Zénith Suprême');
      expect(poke.topSets.single.setCode, 'CRZ');
      expect(poke.topSets.single.totalCards, 160);
      expect(poke.topSets.single.percent, 1);
    });
  });

  group('rendu sans overflow', () {
    for (final size in const [Size(360, 800), Size(1440, 900)]) {
      testWidgets(
        'hub Cartes ${size.width.toInt()}×${size.height.toInt()} AppBar + couvertures',
        (tester) async {
          await _setSize(tester, size);
          await tester.pumpWidget(
            MaterialApp(
              home: CardsCollectionScreen(
                debugItems: [
                  _item(id: '1', title: 'Dracaufeu', subcategory: 'pokemon'),
                ],
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(find.text('Cartes'), findsWidgets);
          expect(find.byTooltip('Retour'), findsOneWidget);
          expect(find.byTooltip('Accueil'), findsOneWidget);
          expect(find.text('Extensions & Séries'), findsOneWidget);
          expect(find.byType(TcgBinderCover), findsOneWidget);
          expect(tester.takeException(), isNull);
        },
      );

      testWidgets(
        'classeur ${size.width.toInt()}×${size.height.toInt()} sans overflow',
        (tester) async {
          await _setSize(tester, size);
          await tester.pumpWidget(
            MaterialApp(
              home: TcgUniverseBinderScreen(
                subcategory: CardSubcategory.pokemon,
                debugItems: [
                  for (var i = 0; i < 10; i++)
                    _item(
                      id: 'p$i',
                      title: 'Carte $i',
                      subcategory: 'pokemon',
                    ),
                ],
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(find.text('Extensions & Séries'), findsOneWidget);
          if (size.width >= 900) {
            expect(find.text('9 / page'), findsWidgets);
            expect(find.textContaining('Pages 1–2'), findsOneWidget);
          } else if (size.width >= 720) {
            expect(find.text('4 / page'), findsWidgets);
            expect(find.text('Page 1 / 3'), findsOneWidget);
          } else {
            expect(find.text('4'), findsWidgets);
            expect(find.text('Page 1 / 3'), findsOneWidget);
          }
          expect(tester.takeException(), isNull);
        },
      );

      testWidgets(
        'Complétion TCG ${size.width.toInt()}×${size.height.toInt()}',
        (tester) async {
          await _setSize(tester, size);
          await tester.pumpWidget(
            MaterialApp(
              home: TcgCompletionScreen(
                debugItems: [
                  _item(
                    id: 'm1',
                    title: 'Lightning Bolt',
                    subcategory: 'magic',
                    metadata: const {'set_name': 'Dominaria United'},
                  ),
                  _item(
                    id: 'p1',
                    title: 'Pikachu',
                    subcategory: 'pokemon',
                    metadata: const {
                      'set_id': 'swsh12.5',
                      'set_name': 'Zénith Suprême',
                      'set_code': 'CRZ',
                      'set_total': '160',
                    },
                  ),
                ],
                debugCatalog: const {
                  CardSubcategory.pokemon: [
                    TcgSetInfo(
                      id: 'swsh12.5',
                      name: 'Crown Zenith',
                      nameFr: 'Zénith Suprême',
                      code: 'CRZ',
                      seriesName: 'Sword & Shield',
                      totalCards: 160,
                    ),
                  ],
                },
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(find.text('Complétion TCG'), findsOneWidget);
          expect(find.text('1 carte · 1 série touchée'), findsWidgets);
          expect(find.textContaining('Zénith Suprême'), findsOneWidget);
          expect(find.textContaining('Dominaria United'), findsOneWidget);
          expect(find.textContaining('Autres TCG'), findsOneWidget);
          expect(find.text('Lorcana (Disney)'), findsNothing);
          expect(tester.takeException(), isNull);
        },
      );
    }
  });

  testWidgets('saut direct à la page X et toggle 9 / page', (tester) async {
    await _setSize(tester, const Size(360, 800));
    await tester.pumpWidget(
      MaterialApp(
        home: TcgUniverseBinderScreen(
          subcategory: CardSubcategory.pokemon,
          debugItems: [
            for (var i = 0; i < 10; i++)
              _item(id: 'p$i', title: 'Carte $i', subcategory: 'pokemon'),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Page 1 / 3'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('binder_page_indicator')));
    await tester.pumpAndSettle();
    expect(find.text('Aller à la page…'), findsOneWidget);
    await tester.tap(find.widgetWithText(ActionChip, '3'));
    await tester.pumpAndSettle();
    expect(find.text('Page 3 / 3'), findsOneWidget);

    await tester.tap(find.text('9'));
    await tester.pumpAndSettle();
    expect(find.text('Page 1 / 2'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('grille classeur regroupe les doublons Mentali V', (tester) async {
    await _setSize(tester, const Size(1440, 900));
    await tester.pumpWidget(
      MaterialApp(
        home: TcgUniverseBinderScreen(
          subcategory: CardSubcategory.pokemon,
          debugItems: [
            _item(id: 'a', title: 'Mentali V', subcategory: 'pokemon'),
            _item(id: 'b', title: 'Mentali V', subcategory: 'pokemon'),
            _item(id: 'c', title: 'Pikachu', subcategory: 'pokemon'),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Grille'));
    await tester.pumpAndSettle();
    expect(find.text('Mentali V'), findsOneWidget);
    expect(find.text('×2'), findsOneWidget);
    expect(find.text('Extensions & Séries'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
