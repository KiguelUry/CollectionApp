import 'dart:convert';

import 'package:collection_app/models/boardgame_shelf_config.dart';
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
      );

  testWidgets('un jeu posé sur la table reste proposable pour une case',
      (tester) async {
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
              item('2', 'Eternal Decks'),
              item('3', 'Trio'),
            ],
            totalGamesCount: 3,
            baseGamesCount: 3,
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

    final empty = find.byKey(const Key('shelf-cubby-5'));
    expect(empty, findsOneWidget);
    await tester.tap(empty);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    final dialog = find.byType(Dialog);
    expect(
      find.descendant(of: dialog, matching: find.text('Eternal Decks')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: dialog, matching: find.textContaining('Sur la table')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: dialog, matching: find.text('Trio')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: dialog, matching: find.text('Azul')),
      findsNothing,
    );

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 1));
  });
}
