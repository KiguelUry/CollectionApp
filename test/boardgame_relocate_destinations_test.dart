import 'dart:convert';

import 'package:collection_app/models/boardgame_shelf_config.dart';
import 'package:collection_app/widgets/bgg_network_image.dart';
import 'package:collection_app/widgets/boardgame_room_hero.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  BoardgameTableItem item(String id, String title) => BoardgameTableItem(
        id: id,
        title: title,
        minPlayers: 1,
        maxPlayers: 4,
        playingTime: 45,
        gamesPlayed: 2,
        isFavorite: true,
        imageUrl: 'https://example.com/$id.jpg',
      );

  Future<void> pumpRoom(WidgetTester tester) async {
    final cubbies = List<String?>.filled(32, null);
    cubbies[0] = '1';
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      BoardgameShelfConfig.prefsKey,
      jsonEncode({
        'version': 1,
        'woodTheme': 'rustic',
        'tableTheme': 'greenFelt',
        'cubbyItemIds': cubbies,
        'tableGameIds': ['2'],
        'updatedAt': DateTime.now().toUtc().toIso8601String(),
      }),
    );
    tester.view.physicalSize = const Size(1200, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: BoardgameRoomHero(
            items: [
              item('1', 'Azul'),
              item('2', 'Harmonies'),
            ],
            totalGamesCount: 2,
            baseGamesCount: 2,
            expansionsCount: 0,
            wishlistCount: 0,
            favoritesCount: 1,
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
    await tester.pump(const Duration(milliseconds: 600));
  }

  testWidgets('fiche armoire : couverture entière et Table dans Déplacer vers',
      (tester) async {
    await pumpRoom(tester);

    final cubby = find.byKey(const Key('shelf-cubby-0'));
    expect(cubby, findsOneWidget);
    await tester.tap(cubby);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    final cover = tester.widget<BggNetworkImage>(
      find.descendant(
        of: find.byType(Dialog),
        matching: find.byType(BggNetworkImage),
      ),
    );
    expect(cover.boxedCover, isTrue);
    expect(cover.fit, BoxFit.contain);
    final coverBox = tester.getSize(
      find.descendant(
        of: find.byType(Dialog),
        matching: find.byType(BggNetworkImage),
      ),
    );
    expect(coverBox.width, coverBox.height);

    await tester.tap(find.text('Déplacer vers…'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.widgetWithText(ListTile, 'Table'), findsOneWidget);
    expect(find.widgetWithText(ListTile, 'Gauche'), findsOneWidget);
    expect(find.widgetWithText(ListTile, 'Centre'), findsOneWidget);
    expect(find.widgetWithText(ListTile, 'Droite'), findsOneWidget);

    await tester.pump(const Duration(seconds: 9));
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('fiche table : Déplacer vers propose l’armoire', (tester) async {
    await pumpRoom(tester);

    await tester.tap(find.text('Table'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    await tester.tap(find.byKey(const Key('table-game-2')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Déplacer vers…'), findsOneWidget);
    await tester.tap(find.text('Déplacer vers…'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.widgetWithText(ListTile, 'Gauche'), findsOneWidget);
    expect(find.widgetWithText(ListTile, 'Centre'), findsOneWidget);
    expect(find.widgetWithText(ListTile, 'Droite'), findsOneWidget);
    expect(find.widgetWithText(ListTile, 'Table'), findsNothing);

    await tester.tap(find.widgetWithText(ListTile, 'Centre'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Touche la case cible'), findsOneWidget);

    await tester.pump(const Duration(seconds: 9));
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 1));
  });
}
