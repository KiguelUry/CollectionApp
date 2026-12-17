import 'package:collection_app/widgets/boardgame_room_hero.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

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

  test('TableLayoutMode ne contient que Rangé et Éventail', () {
    expect(TableLayoutMode.values, containsAll([
      TableLayoutMode.neat,
      TableLayoutMode.fan,
    ]));
    expect(TableLayoutMode.values.length, 2);
  });
}
