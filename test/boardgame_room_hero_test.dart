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

  testWidgets('BoardgameRoomHero monte la ludothèque', (tester) async {
    tester.view.physicalSize = const Size(1200, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          backgroundColor: const Color(0xFF121214),
          body: SingleChildScrollView(
            child: BoardgameRoomHero(
              items: [
                item('1', 'Everdell'),
                item('2', 'Dixit'),
                item('3', '7 Wonders'),
              ],
              totalGamesCount: 3,
              baseGamesCount: 3,
              expansionsCount: 0,
              wishlistCount: 1,
              favoritesCount: 2,
              totalPlaysCount: 4,
              loanedCount: 0,
              onOpenGame: (_) {},
              onOpenCollection: () {},
              onOpenWishlist: () {},
              onOpenDiscover: () {},
              onOpenPlays: () {},
            ),
          ),
        ),
      ),
    );

    await tester.pump();
    expect(find.text('Ma collection'), findsOneWidget);
    expect(find.textContaining('jeux'), findsWidgets);
    expect(find.textContaining('Appui long dé'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('PC : glisser une boîte de l’armoire sans appui long',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    await (await SharedPreferences.getInstance()).clear();
    tester.view.physicalSize = const Size(1200, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          backgroundColor: const Color(0xFF121214),
          body: SingleChildScrollView(
            child: BoardgameRoomHero(
              items: [
                for (var i = 1; i <= 14; i++) item('$i', 'Jeu $i'),
              ],
              totalGamesCount: 14,
              baseGamesCount: 14,
              expansionsCount: 0,
              wishlistCount: 0,
              favoritesCount: 2,
              totalPlaysCount: 4,
              loanedCount: 0,
              onOpenGame: (_) {},
              onOpenCollection: () {},
              onOpenWishlist: () {},
              onOpenDiscover: () {},
              onOpenPlays: () {},
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    Finder? filled;
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      for (var c = 0; c < 32; c++) {
        final cubby = find.byKey(Key('shelf-cubby-$c'));
        if (cubby.evaluate().isEmpty) continue;
        if (find
            .descendant(of: cubby, matching: find.byType(Draggable<String>))
            .evaluate()
            .isNotEmpty) {
          filled = cubby;
          break;
        }
      }
      if (filled != null) break;
    }
    expect(filled, isNotNull, reason: 'aucune boîte glissable dans l’armoire');

    final empty = find.byKey(const Key('shelf-cubby-20'));
    expect(empty, findsOneWidget);
    await tester.ensureVisible(filled!);
    await tester.ensureVisible(empty);
    await tester.pump();

    final start = tester.getCenter(filled);
    final end = tester.getCenter(empty);
    final gesture = await tester.startGesture(start);
    await tester.pump(const Duration(milliseconds: 16));
    await gesture.moveTo(Offset.lerp(start, end, 0.45)!);
    await tester.pump();
    await gesture.moveTo(end);
    await tester.pump();
    await gesture.up();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(
      find.textContaining('Boîte rangée').evaluate().isNotEmpty ||
          find.textContaining('Cases échangées').evaluate().isNotEmpty,
      isTrue,
    );
    await tester.pump(const Duration(milliseconds: 2400));
  });

  test('TableLayoutMode ne contient que Rangé et Éventail', () {
    expect(TableLayoutMode.values, containsAll([
      TableLayoutMode.neat,
      TableLayoutMode.fan,
    ]));
    expect(TableLayoutMode.values.length, 2);
  });
}
