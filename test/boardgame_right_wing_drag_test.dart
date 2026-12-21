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

  testWidgets('PC : glisser une boîte depuis le bord visible de l’aile droite',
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
                for (var i = 1; i <= 40; i++) item('$i', 'Jeu $i'),
              ],
              totalGamesCount: 40,
              baseGamesCount: 40,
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

    final right = find.byKey(const Key('shelf-cubby-25'));
    var ready = false;
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      if (right.evaluate().isNotEmpty &&
          find
              .descendant(of: right, matching: find.byType(Draggable<String>))
              .evaluate()
              .isNotEmpty) {
        ready = true;
        break;
      }
    }
    expect(ready, isTrue, reason: 'aile droite sans boîte glissable');

    final target = find.byKey(const Key('shelf-cubby-20'));
    await tester.ensureVisible(right);
    await tester.pump();
    final visual = tester.getRect(right);
    // Le bord droit visible sortait de la boîte de layout après la rotation 3D.
    final start = Offset(visual.right - 6, visual.center.dy);
    final end = tester.getCenter(target);
    final gesture = await tester.startGesture(start);
    await tester.pump(const Duration(milliseconds: 16));
    await gesture.moveTo(Offset.lerp(start, end, 0.5)!);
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
}
