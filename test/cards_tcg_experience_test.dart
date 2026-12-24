import 'package:collection_app/models/card_subcategory.dart';
import 'package:collection_app/models/collection_category.dart';
import 'package:collection_app/models/collection_item.dart';
import 'package:collection_app/models/tcg_set_info.dart';
import 'package:collection_app/screens/cards_collection_screen.dart';
import 'package:collection_app/screens/tcg/tcg_universe_binder_screen.dart';
import 'package:collection_app/services/tcg_binder_layout_service.dart';
import 'package:collection_app/services/tcg_completion_service.dart';
import 'package:collection_app/services/tcg_cover_pin_service.dart';
import 'package:collection_app/utils/pokemon_block_logos.dart';
import 'package:collection_app/utils/tcg_binder_layout.dart';
import 'package:collection_app/utils/tcg_hub_home.dart';
import 'package:collection_app/utils/tcg_hub_layout.dart';
import 'package:collection_app/utils/tcg_set_image_url.dart';
import 'package:collection_app/widgets/tcg/tcg_hub_search.dart';
import 'package:collection_app/widgets/tcg/tcg_hub_sections.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _slotsKey = 'tcg_binder_slots_v1_pokemon';

CollectionItem _item(
  String id, {
  String? title,
  String subcategory = 'pokemon',
  bool wishlist = false,
  String? imageUrl,
  double? price,
  Map<String, dynamic>? metadata,
}) {
  return CollectionItem(
    id: id,
    title: title ?? 'Carte $id',
    category: CollectionCategory.card,
    subcategory: subcategory,
    isWishlist: wishlist,
    quantity: wishlist ? 0 : 1,
    imageUrl: imageUrl,
    purchasePrice: price,
    metadata: metadata,
  );
}

TcgSetInfo _set(String id) =>
    TcgSetInfo(id: id, name: id, code: id, seriesName: '');

TcgSeriesBlock _block(String id, List<String> setIds, {String? imageUrl}) =>
    TcgSeriesBlock(
      id: id,
      name: id,
      imageUrl: imageUrl,
      sets: [for (final s in setIds) _set(s)],
    );

List<String> _logos(TcgSeriesBlock block) => tcgBlockLogoCandidates(
      subcategory: CardSubcategory.pokemon,
      block: block,
    );

void _setSize(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Future<List<String>?> _savedSlots() async =>
    (await SharedPreferences.getInstance()).getStringList(_slotsKey);

Future<void> _pumpBinder(
  WidgetTester tester,
  Size size,
  List<CollectionItem> items,
) async {
  _setSize(tester, size);
  await tester.pumpWidget(
    MaterialApp(
      home: TcgUniverseBinderScreen(
        subcategory: CardSubcategory.pokemon,
        debugItems: items,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Finder _pocket(int index) => find.byKey(ValueKey('binder_pocket_$index'));

/// Glisser à la souris, avec une étape intermédiaire.
Future<void> _mouseDrag(WidgetTester tester, Offset from, Offset to) async {
  final gesture =
      await tester.startGesture(from, kind: PointerDeviceKind.mouse);
  await gesture.moveBy(const Offset(12, 12));
  await tester.pump();
  await gesture.moveTo(to);
  await tester.pump();
  await gesture.up();
  await tester.pumpAndSettle();
}

/// La plateforme de test est Android par défaut ; la souris suppose un PC.
void _desktopTest(String description, WidgetTesterCallback body) {
  testWidgets(description, (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      await body(tester);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({'ux_tip_cards_hub': true});
  });

  group('logos des blocs Pokémon', () {
    test('Épée et Bouclier : swsh1, jamais Célébrations', () {
      final urls = _logos(_block('swsh', ['cel25', 'swsh1', 'swsh2', 'swshp']));
      expect(urls.first, contains('swsh1'));
      expect(urls.join(), isNot(contains('cel25')));
      expect(urls.join(), isNot(contains('assets.tcgdex.net')));
    });

    test('Soleil et Lune : sm1, jamais Détective Pikachu', () {
      final urls = _logos(_block('sm', ['det1', 'sm1', 'sm115', 'smp']));
      expect(urls.first, contains('sm1'));
      expect(urls.join(), isNot(contains('det1')));
      expect(urls.join(), isNot(contains('assets.tcgdex.net')));
    });

    test('XY : xy1, jamais Double Danger', () {
      final urls = _logos(_block('xy', ['dc1', 'g1', 'xy0', 'xy1', 'xyp']));
      expect(urls.first, contains('xy1'));
      expect(urls.join(), isNot(contains('dc1')));
      expect(urls.join(), isNot(contains('assets.tcgdex.net')));
    });

    test('POP et blocs sans logo : tuile stylisée, jamais PROMO', () {
      for (final id in ['pop', 'tk', 'mc', 'misc', 'tcgp']) {
        final block = _block(
          id,
          ['np', '${id}1'],
          imageUrl: 'https://assets.tcgdex.net/fr/pop/np/logo',
        );
        expect(_logos(block), isEmpty, reason: id);
        expect(
          PokemonBlockLogos.primaryUrl(
            seriesId: id,
            sets: block.sets,
            lang: 'fr',
          ),
          isNull,
          reason: id,
        );
      }
    });

    test('logo de série hors sujet ignoré au profit du set canonique', () {
      final url = PokemonBlockLogos.primaryUrl(
        seriesId: 'swsh',
        sets: [_set('cel25'), _set('swsh1')],
        lang: 'fr',
        apiSeriesLogo: 'https://assets.tcgdex.net/fr/swsh/cel25/logo',
      );
      expect(url, isNull);
    });

    test('Méga-Évolution : me01 ; Base : base1 sans repli sur Jungle', () {
      expect(_logos(_block('me', ['me02', 'me01'])).first, contains('me01'));
      final base = _logos(_block('base', ['base2', 'base1', 'basep', 'wp']));
      expect(base.join(), isNot(contains('base2')));
      expect(base, contains('https://images.pokemontcg.io/base1/logo.png'));
    });

    test('repli : premier set principal, sans mini-set ni promo', () {
      for (final side in [
        'cel25',
        'det1',
        'dc1',
        'fut20',
        'mcd19',
        'tk1',
        'pop1',
        'swshp',
        'basep',
        'np',
      ]) {
        expect(PokemonBlockLogos.isSideSet(side), isTrue, reason: side);
      }
      expect(
        PokemonBlockLogos.fallbackSetId('swsh', [
          _set('cel25'),
          _set('fut20'),
          _set('swshp'),
          _set('swsh10'),
          _set('swsh2'),
          _set('swsh1'),
        ]),
        'swsh2',
      );
    });
  });

  group('pochettes du classeur', () {
    test('échange de deux cartes', () {
      expect(TcgBinderLayout.swapSlots(['a', 'b', 'c'], 0, 2), ['c', 'b', 'a']);
    });

    test('déplacement vers une pochette vide : le trou reste', () {
      final moved = TcgBinderLayout.swapSlots(['a', 'b', 'c'], 0, 5);
      expect(moved, ['', 'b', 'c', '', '', 'a']);
      expect(
        TcgBinderLayout.mergeSlots(
          savedSlots: moved,
          currentIds: ['a', 'b', 'c'],
        ),
        moved,
      );
    });

    test('carte supprimée : sa pochette se vide sans décaler les autres', () {
      expect(
        TcgBinderLayout.mergeSlots(
          savedSlots: ['a', '', 'b', 'c'],
          currentIds: ['a', 'c', 'd'],
        ),
        ['a', '', '', 'c', 'd'],
      );
    });

    test('persistance par univers', () async {
      await TcgBinderLayoutService.save(CardSubcategory.pokemon, ['', 'a']);
      expect(
        await TcgBinderLayoutService.load(CardSubcategory.pokemon),
        ['', 'a'],
      );
      expect(await TcgBinderLayoutService.load(CardSubcategory.magic), isEmpty);
    });

    testWidgets('nettoyage enregistré à l’ouverture', (tester) async {
      SharedPreferences.setMockInitialValues({
        _slotsKey: ['gone', 'p1', '', 'p2'],
      });
      await _pumpBinder(tester, const Size(1440, 900), [
        _item('p1'),
        _item('p2'),
      ]);
      expect(await _savedSlots(), ['', 'p1', '', 'p2']);
    });
  });

  group('glisser-déposer', () {
    final cards = [_item('a'), _item('b'), _item('c')];

    _desktopTest('PC : échange deux cartes', (tester) async {
      await _pumpBinder(tester, const Size(1440, 900), cards);
      await _mouseDrag(
        tester,
        tester.getCenter(_pocket(0)),
        tester.getCenter(_pocket(2)),
      );
      expect(await _savedSlots(), ['c', 'b', 'a']);
      expect(tester.takeException(), isNull);
    });

    _desktopTest('PC : déplace vers une pochette vide de la page de droite',
        (tester) async {
      await _pumpBinder(tester, const Size(1440, 900), cards);
      await _mouseDrag(
        tester,
        tester.getCenter(_pocket(0)),
        tester.getCenter(_pocket(10)),
      );
      final saved = await _savedSlots();
      expect(saved!.length, 11);
      expect(saved.first, '');
      expect(saved.last, 'a');
      expect(tester.takeException(), isNull);
    });

    _desktopTest('PC : survol de la flèche, la page tourne et reçoit la carte',
        (tester) async {
      await _pumpBinder(tester, const Size(1440, 900), cards);
      final gesture = await tester.startGesture(
        tester.getCenter(_pocket(0)),
        kind: PointerDeviceKind.mouse,
      );
      await gesture.moveBy(const Offset(12, 12));
      await tester.pump();
      await gesture.moveTo(
        tester.getCenter(find.byIcon(Icons.chevron_right_rounded)),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 550));
      expect(find.textContaining('Pages 3–4'), findsOneWidget);
      await gesture.moveTo(tester.getCenter(_pocket(18)));
      await tester.pump();
      await gesture.up();
      await tester.pumpAndSettle();
      final saved = await _savedSlots();
      expect(saved!.indexOf('a'), 18);
      expect(tester.takeException(), isNull);
    });

    testWidgets('GSM : appui long pour déplacer', (tester) async {
      await _pumpBinder(tester, const Size(360, 800), cards);
      final gesture =
          await tester.startGesture(tester.getCenter(_pocket(0)));
      await tester.pump(const Duration(milliseconds: 320));
      expect(find.byKey(const ValueKey('binder_drag_feedback')), findsOneWidget);
      await gesture.moveTo(tester.getCenter(_pocket(3)));
      await tester.pump();
      await gesture.up();
      await tester.pumpAndSettle();
      expect(await _savedSlots(), ['', 'b', 'c', 'a']);
      expect(tester.takeException(), isNull);
    });

    testWidgets('GSM : le swipe feuillette sans déplacer de carte',
        (tester) async {
      await _pumpBinder(tester, const Size(360, 800), [
        for (var i = 0; i < 10; i++) _item('p$i'),
      ]);
      await tester.fling(_pocket(0), const Offset(-220, 0), 1200);
      await tester.pumpAndSettle();
      expect(find.text('Page 2 / 3'), findsOneWidget);
      expect(await _savedSlots(), isNull);
    });
  });

  group('accueil Cartes', () {
    final items = [
      _item(
        '1',
        title: 'Dracaufeu',
        price: 80,
        metadata: const {
          'set_id': 'base1',
          'set_name': 'Set de Base',
          'set_total': '102',
          'is_favorite': true,
        },
        imageUrl: 'https://example.com/1.png',
      ),
      _item(
        '2',
        title: 'Luffy',
        subcategory: 'onepiece',
        metadata: const {'set_id': 'OP01', 'set_name': 'Romance Dawn'},
        imageUrl: 'https://www.optcgapi.com/OP01-024.jpg',
      ),
    ];

    test('couverture : sans SAMPLE d’abord, épinglée avant tout', () {
      final list = [
        _item('s', imageUrl: 'https://www.optcgapi.com/a.jpg'),
        _item('c', imageUrl: 'https://img/clean.jpg'),
      ];
      String cover(Map<CardSubcategory, List<String>> pins) =>
          partitionTcgHub(list, pinnedIds: pins)
              .active
              .single
              .featuredImageUrls
              .first;
      expect(cover(const {}), 'https://img/clean.jpg');
      expect(
        cover(const {
          CardSubcategory.pokemon: ['s'],
        }),
        'https://www.optcgapi.com/a.jpg',
      );
    });

    test('deux exemplaires comptent pour une carte du set', () {
      final stats = TcgCompletionService.computeFromItems([
        _item(
          'a',
          title: 'Pikachu',
          metadata: const {'set_id': 'base1', 'card_number': '58'},
        ),
        _item(
          'b',
          title: 'Pikachu',
          metadata: const {'set_id': 'base1', 'card_number': '58'},
        ),
        _item(
          'c',
          title: 'Raichu',
          metadata: const {'set_id': 'base1', 'card_number': '14'},
        ),
      ]);
      final pokemon =
          stats.firstWhere((s) => s.subcategory == CardSubcategory.pokemon);
      expect(pokemon.ownedCards, 3);
      expect(pokemon.topSets.single.owned, 2);
    });

    test('stats, vitrine et sets en cours', () {
      final completion = TcgCompletionService.computeFromItems(items);
      final stats = computeTcgHubStats(
        items: items,
        binders: 2,
        completion: completion,
      );
      expect(stats.summary, '2 cartes · 2 classeurs · 2 sets touchés');
      expect(stats.estimatedValue, 80);
      expect(pickShowcaseCards(items).first.id, '1');
      final sets = pickSetsInProgress(completion);
      expect(sets.first.row.percentLabel, '1 %');
      expect(sets, hasLength(2));
    });

    for (final size in const [Size(360, 800), Size(1440, 900)]) {
      testWidgets(
          'hub ${size.width.toInt()}×${size.height.toInt()} : AppBar, '
          'recherche, vitrine, sets, sans overflow', (tester) async {
        _setSize(tester, size);
        await tester.pumpWidget(
          MaterialApp(
            home: CardsCollectionScreen(
              debugItems: items,
              debugSearch: (q, sub) async => [
                {
                  'title': 'Pikachu ${sub.label}',
                  'set_name': 'Set de Base',
                  'card_number': '58',
                },
              ],
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));

        for (final tooltip in ['Retour', 'Accueil']) {
          final rect = tester.getRect(find.byTooltip(tooltip));
          expect(rect.top, greaterThanOrEqualTo(0));
          expect(rect.left, greaterThanOrEqualTo(0));
          expect(rect.right, lessThanOrEqualTo(size.width));
        }
        expect(find.text('Cartes'), findsOneWidget);
        expect(find.text('2'), findsWidgets);
        expect(find.text('cartes'), findsOneWidget);
        expect(find.text('Mes cartes vedettes'), findsOneWidget);
        expect(find.byType(TcgHubShowcase), findsOneWidget);
        expect(find.text('Sets en cours'), findsOneWidget);
        expect(find.text('Tout voir'), findsOneWidget);

        await tester.enterText(
          find.byKey(const ValueKey('hub_search_field')),
          'pika',
        );
        await tester.pump(const Duration(milliseconds: 400));
        await tester.pump();
        expect(find.byKey(const ValueKey('hub_search_panel')), findsOneWidget);
        // « Mes TCG » interroge les deux univers actifs.
        expect(find.text('Pikachu Pokémon'), findsOneWidget);
        expect(find.text('Pikachu One Piece'), findsOneWidget);
        expect(tester.takeException(), isNull);

        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pump();
        expect(find.byKey(const ValueKey('hub_search_panel')), findsNothing);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('épingler une couverture et revenir en automatique',
        (tester) async {
      _setSize(tester, const Size(1440, 900));
      await tester.pumpWidget(
        MaterialApp(home: CardsCollectionScreen(debugItems: items)),
      );
      await tester.pump();

      await tester.tap(find.byKey(const ValueKey('binder_pin_pokemon')));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(find.byKey(const ValueKey('picker_card_1')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('picker_save')));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(
        await TcgCoverPinService.loadAll(),
        {
          CardSubcategory.pokemon: ['1'],
        },
      );

      await tester.tap(find.byKey(const ValueKey('binder_pin_pokemon')));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(find.byKey(const ValueKey('picker_auto')));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(await TcgCoverPinService.loadAll(), isEmpty);
      expect(tester.takeException(), isNull);
    });
  });

  group('recherche inline', () {
    Future<void> pumpSearch(
      WidgetTester tester, {
      required List<String> calls,
      List<CardSubcategory> added = const [],
      List<bool> wished = const [],
    }) async {
      _setSize(tester, const Size(1440, 900));
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: TcgHubSearch(
                activeUniverses: const [
                  CardSubcategory.pokemon,
                  CardSubcategory.magic,
                ],
                items: const [],
                search: (q, sub) async {
                  calls.add('${sub.dbValue}:$q');
                  return [
                    {'title': 'Sans image ${sub.dbValue}'},
                    {
                      'title': 'Avec image ${sub.dbValue}',
                      'image_url': 'https://example.com/a.png',
                    },
                  ];
                },
                onAdd: (_, sub, _) async {
                  added.add(sub);
                  return true;
                },
                onToggleWishlist: (_, _, _, current) async {
                  wished.add(current);
                  return true;
                },
              ),
            ),
          ),
        ),
      );
    }

    testWidgets('debounce, filtres et ajout en un clic', (tester) async {
      final calls = <String>[];
      final added = <CardSubcategory>[];
      final wished = <bool>[];
      await pumpSearch(tester, calls: calls, added: added, wished: wished);
      final field = find.byKey(const ValueKey('hub_search_field'));

      await tester.enterText(field, 'p');
      await tester.pump(const Duration(milliseconds: 500));
      expect(calls, isEmpty);

      await tester.enterText(field, 'pi');
      await tester.pump(const Duration(milliseconds: 100));
      await tester.enterText(field, 'pik');
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump();
      expect(calls, ['pokemon:pik', 'magic:pik']);
      expect(
        tester.getTopLeft(find.text('Avec image pokemon')).dy,
        lessThan(tester.getTopLeft(find.text('Sans image pokemon')).dy),
      );

      calls.clear();
      await tester.tap(find.byKey(const ValueKey('hub_scope_Magic')));
      await tester.pump();
      await tester.pump();
      expect(calls, ['magic:pik']);

      await tester.tap(find.text('Collection').first);
      await tester.pump();
      expect(added, [CardSubcategory.magic]);
      expect(find.text('Dans ta collection ×1'), findsOneWidget);

      await tester.tap(find.text('Wishlist').first);
      await tester.pump();
      await tester.tap(find.text('Wishlist').first);
      await tester.pump();
      expect(wished, [false, true]);

      calls.clear();
      await tester.tap(find.byKey(const ValueKey('hub_scope_Tous')));
      await tester.pump();
      await tester.pump();
      expect(
        calls.length,
        CardSubcategory.values.where((s) => s.supportsCatalogSearch).length,
      );

      await tester.tap(find.byKey(const ValueKey('hub_search_panel_close')));
      await tester.pump();
      expect(find.byKey(const ValueKey('hub_search_panel')), findsNothing);
      await tester.pump(const Duration(seconds: 5));
      expect(tester.takeException(), isNull);
    });
  });
}
