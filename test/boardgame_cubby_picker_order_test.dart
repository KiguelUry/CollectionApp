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

  testWidgets('le choix de jeu d’une case est proposé par ordre alphabétique',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(1200, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: BoardgameRoomHero(
            items: [
              for (var i = 1; i <= 32; i++) item('$i', 'Jeu $i'),
              item('33', 'Zelda'),
              item('34', 'Mysterium'),
              item('35', 'azul'),
              item('36', 'Dixit'),
              item('37', 'Cascadia'),
              item('38', 'Bang'),
            ],
            totalGamesCount: 38,
            baseGamesCount: 38,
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
    await tester.pump(const Duration(milliseconds: 500));

    Finder? empty;
    for (var c = 0; c < 32; c++) {
      final cubby = find.byKey(Key('shelf-cubby-$c'));
      if (cubby.evaluate().isEmpty) continue;
      if (find
          .descendant(of: cubby, matching: find.byIcon(Icons.add_rounded))
          .evaluate()
          .isNotEmpty) {
        empty = cubby;
        break;
      }
    }
    expect(empty, isNotNull, reason: 'aucune case vide');
    await tester.tap(empty!);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    expect(find.text('Choisir un jeu pour cette case'), findsOneWidget);
    final titles = tester
        .widgetList<ListTile>(find.byType(ListTile))
        .map((tile) => (tile.title! as Text).data!)
        .toList();
    expect(titles, isNotEmpty);
    expect(titles.first, 'azul');
    final sorted = [...titles]
      ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    expect(titles, sorted);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 1));
  });
}
