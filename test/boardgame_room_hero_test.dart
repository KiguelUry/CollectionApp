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
    expect(find.textContaining('Tirez 3'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('Ranger layouts restent dans le tapis (2 à 12 boîtes)', () {
    const xMin = 0.07, xMax = 0.93, yMin = 0.08, yMax = 0.66;
    for (var layout = 0; layout < 3; layout++) {
      for (var n = 2; n <= 12; n++) {
        final poses = computeFreeTableTidyPoses(layout: layout, count: n);
        expect(poses.length, n, reason: 'layout $layout n=$n');
        for (final p in poses) {
          expect(p.nx, inInclusiveRange(xMin, xMax), reason: 'nx l=$layout n=$n');
          expect(p.ny, inInclusiveRange(yMin, yMax), reason: 'ny l=$layout n=$n');
        }
      }
    }
  });
}
