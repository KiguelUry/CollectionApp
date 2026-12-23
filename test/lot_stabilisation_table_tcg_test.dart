import 'dart:convert';

import 'package:collection_app/models/boardgame_shelf_config.dart';
import 'package:collection_app/models/card_subcategory.dart';
import 'package:collection_app/models/collection_category.dart';
import 'package:collection_app/models/collection_item.dart';
import 'package:collection_app/models/tcg_completion_summary.dart';
import 'package:collection_app/models/tcg_set_info.dart';
import 'package:collection_app/screens/book_series_detail_screen.dart';
import 'package:collection_app/screens/tcg/tcg_completion_screen.dart';
import 'package:collection_app/screens/tcg/tcg_universe_binder_screen.dart';
import 'package:collection_app/utils/tcg_set_image_url.dart';
import 'package:collection_app/widgets/boardgame_room_hero.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

CollectionItem _card({
  required String id,
  required String title,
  int quantity = 1,
  Map<String, dynamic>? metadata,
}) {
  return CollectionItem(
    id: id,
    title: title,
    category: CollectionCategory.card,
    subcategory: 'pokemon',
    isWishlist: false,
    quantity: quantity,
    metadata: metadata,
  );
}

BoardgameTableItem _game(
  String id,
  String title, {
  bool favorite = false,
  int plays = 2,
  int? minutes = 45,
}) {
  return BoardgameTableItem(
    id: id,
    title: title,
    minPlayers: 1,
    maxPlayers: 4,
    playingTime: minutes,
    gamesPlayed: plays,
    isFavorite: favorite,
  );
}

Future<void> _seedShelf({
  required List<String?> cubbies,
  required List<String> table,
}) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  await prefs.setString(
    BoardgameShelfConfig.prefsKey,
    jsonEncode({
      'version': 1,
      'woodTheme': 'rustic',
      'tableTheme': 'greenFelt',
      'cubbyItemIds': cubbies,
      'tableGameIds': table,
      'updatedAt': DateTime.now().toUtc().toIso8601String(),
    }),
  );
}

Future<void> _pumpRoom(
  WidgetTester tester, {
  required List<BoardgameTableItem> items,
}) async {
  tester.view.physicalSize = const Size(1200, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: BoardgameRoomHero(
          items: items,
          totalGamesCount: items.length,
          baseGamesCount: items.length,
          expansionsCount: 0,
          wishlistCount: 0,
          favoritesCount: items.where((e) => e.isFavorite).length,
          totalPlaysCount: 2,
          loanedCount: 0,
          onOpenGame: (_) {},
          onOpenCollection: () {},
          onOpenWishlist: () {},
          onOpenDiscover: () {},
          onOpenPlays: () {},
        ),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 700));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('complétion : < 1 % dès qu’une carte est possédée', () {
    const row = TcgSetProgressRow(
      setKey: 'stk',
      setName: 'Star Trek Commander',
      owned: 1,
      totalCards: 556,
    );
    expect(row.percent, 0);
    expect(row.percentLabel, '< 1 %');
  });

  test('blocs Pokémon : récent → ancien, hors-séries en fin', () {
    final blocks = [
      const TcgSeriesBlock(id: 'base', name: 'Base', sets: []),
      const TcgSeriesBlock(id: 'pop', name: 'POP', sets: []),
      const TcgSeriesBlock(id: 'sv', name: 'Scarlet & Violet', sets: []),
      const TcgSeriesBlock(id: 'misc', name: 'Other', sets: []),
      const TcgSeriesBlock(id: 'me', name: 'Mega Evolution', sets: []),
      const TcgSeriesBlock(id: 'mc', name: "McDonald's", sets: []),
      const TcgSeriesBlock(id: 'swsh', name: 'Sword & Shield', sets: []),
      const TcgSeriesBlock(id: 'tk', name: 'Trainer kits', sets: []),
      const TcgSeriesBlock(id: 'tcgp', name: 'Pokémon Pocket', sets: []),
    ];
    sortPokemonBlocks(blocks);
    expect(
      blocks.map((b) => b.id).toList(),
      ['me', 'sv', 'swsh', 'base', 'tcgp', 'mc', 'tk', 'pop', 'misc'],
    );
  });

  test('logo du bloc Base ne reprend pas le set Jungle', () {
    final url = pokemonBlockLogoUrl(
      seriesId: 'base',
      lang: 'fr',
      apiLogo: 'https://assets.tcgdex.net/fr/base/base2/logo',
      canonicalSetId: 'base1',
    );
    expect(url, isNot(contains('base2')));
    expect(url, contains('base1'));
  });

  testWidgets('ajout vers la table depuis un jeton filtre va dans Ma table',
      (tester) async {
    final cubbies = List<String?>.filled(32, null);
    cubbies[0] = '1';
    await _seedShelf(cubbies: cubbies, table: const []);
    await _pumpRoom(
      tester,
      items: [
        _game('1', 'Azul', favorite: true),
        _game('2', 'Skyjo', favorite: false, plays: 0, minutes: 20),
      ],
    );

    await tester.tap(find.text('Table'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(
      find.textContaining('Glisse un jeu depuis la ludothèque'),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const Key('poker-chip-favorites')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1200));

    await tester.tap(find.text('Sur la table'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    final dialog = find.byType(Dialog);
    expect(dialog, findsOneWidget);
    await tester.tap(
      find.descendant(
        of: dialog,
        matching: find.byIcon(Icons.table_restaurant_rounded),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.textContaining('Skyjo ajouté à Ma table'), findsOneWidget);
    expect(find.text('Voir'), findsOneWidget);
    expect(find.byKey(const Key('table-game-2')), findsWidgets);

    await tester.pump(const Duration(seconds: 3));
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('Ouvrir la boîte depuis la feuille de la table', (tester) async {
    final cubbies = List<String?>.filled(32, null);
    await _seedShelf(cubbies: cubbies, table: const ['1']);
    await _pumpRoom(
      tester,
      items: [_game('1', 'Take Time')],
    );

    await tester.tap(find.text('Table'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    await tester.tap(find.byKey(const Key('table-game-1')).first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Ouvrir la boîte'), findsOneWidget);

    await tester.tap(find.text('Ouvrir la boîte'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('Ranger la boîte'), findsOneWidget);
    expect(find.text('Déplace les pièces sur la table !'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('classeur : 9 / page sur PC, 4 / page sur mobile', (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    Future<void> pump(Size size) async {
      tester.view.physicalSize = size;
      await tester.pumpWidget(
        MaterialApp(
          home: TcgUniverseBinderScreen(
            subcategory: CardSubcategory.pokemon,
            debugItems: [
              for (var i = 0; i < 10; i++)
                _card(id: 'p$i', title: 'Carte $i'),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    await pump(const Size(1440, 900));
    expect(find.text('9 / page'), findsWidgets);
    expect(find.textContaining('Pages 1–2'), findsOneWidget);
    expect(find.byTooltip('Page suivante'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    await pump(const Size(390, 800));
    expect(find.text('4'), findsWidgets);
    expect(find.text('Page 1 / 3'), findsOneWidget);
  });

  testWidgets('classeur regroupe Mentali V avec ×2', (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: TcgUniverseBinderScreen(
          subcategory: CardSubcategory.pokemon,
          debugItems: [
            _card(id: 'a', title: 'Mentali V'),
            _card(id: 'b', title: 'Mentali V'),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Mentali V'), findsOneWidget);
    expect(find.text('×2'), findsOneWidget);
  });

  testWidgets('Complétion TCG affiche < 1 % et les chiffres clés',
      (tester) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: TcgCompletionScreen(
          debugItems: [
            _card(
              id: 'st1',
              title: 'Command Tower',
              metadata: const {
                'set_name': 'Star Trek Commander',
                'set_total': '556',
              },
            ),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('< 1 %'), findsOneWidget);
    expect(find.text('sets commencés'), findsOneWidget);
    expect(find.text('sets complets'), findsOneWidget);
  });

  testWidgets('puce tome livre : curseur click', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: BookVolumeActionChip(
            label: '+ Possédé',
            color: Colors.white12,
            onTap: () {},
          ),
        ),
      ),
    );
    final regions = tester.widgetList<MouseRegion>(
      find.descendant(
        of: find.byType(BookVolumeActionChip),
        matching: find.byType(MouseRegion),
      ),
    );
    expect(
      regions.any((region) => region.cursor == SystemMouseCursors.click),
      isTrue,
    );
    expect(find.text('+ Possédé'), findsOneWidget);
  });
}
