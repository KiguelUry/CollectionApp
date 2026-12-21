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

  testWidgets('PC : l’image glissée de l’aile droite reste sous le pointeur',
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

    Finder? cubby;
    for (var attempt = 0; attempt < 40; attempt++) {
      await tester.pump(const Duration(milliseconds: 50));
      final candidate = find.byKey(const Key('shelf-cubby-25'));
      if (candidate.evaluate().isNotEmpty &&
          find
              .descendant(
                of: candidate,
                matching: find.byType(Draggable<String>),
              )
              .evaluate()
              .isNotEmpty) {
        cubby = candidate;
        break;
      }
    }
    expect(cubby, isNotNull, reason: 'aile droite sans boîte glissable');

    await tester.ensureVisible(cubby!);
    await tester.pump();
    final box = tester.renderObject<RenderBox>(cubby);
    final start = box.localToGlobal(box.size.center(Offset.zero));
    final gesture = await tester.startGesture(start);
    await tester.pump(const Duration(milliseconds: 16));
    final moved = start + const Offset(-28, 22);
    await gesture.moveTo(moved);
    await tester.pump();

    Rect? feedback;
    for (final element in find.byType(SizedBox).evaluate()) {
      final render = element.renderObject;
      if (render is! RenderBox || !render.hasSize) continue;
      if ((render.size.width - 78).abs() > 0.5 ||
          (render.size.height - 78).abs() > 0.5) {
        continue;
      }
      feedback = render.localToGlobal(Offset.zero) & render.size;
    }
    expect(feedback, isNotNull, reason: 'aperçu de glisser introuvable');
    expect(
      feedback!.inflate(12).contains(moved),
      isTrue,
      reason: 'pointeur $moved, aperçu $feedback (doit rester sous la souris)',
    );

    await gesture.up();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 2400));
  });
}
