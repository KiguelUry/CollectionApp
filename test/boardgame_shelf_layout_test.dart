import 'dart:convert';

import 'package:collection_app/models/boardgame_shelf_config.dart';
import 'package:collection_app/widgets/boardgame_room_hero.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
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

  Future<void> pumpHero(WidgetTester tester, {int count = 40}) async {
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
                for (var i = 1; i <= count; i++) item('$i', 'Jeu $i'),
              ],
              totalGamesCount: count,
              baseGamesCount: count,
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
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      if (find.byKey(const Key('shelf-panel-center')).evaluate().isNotEmpty) {
        return;
      }
    }
  }

  testWidgets('ailes et armoire centrale restent alignées', (tester) async {
    await pumpHero(tester);
    final leftPanel = tester.renderObject<RenderBox>(
      find.byKey(const Key('shelf-panel-left')),
    );
    final rightPanel = tester.renderObject<RenderBox>(
      find.byKey(const Key('shelf-panel-right')),
    );
    final centerPanel = tester.renderObject<RenderBox>(
      find.byKey(const Key('shelf-panel-center')),
    );
    final leftHingeTop = leftPanel.localToGlobal(Offset(leftPanel.size.width, 0));
    final leftHingeBottom = leftPanel.localToGlobal(
      Offset(leftPanel.size.width, leftPanel.size.height),
    );
    final rightHingeTop = rightPanel.localToGlobal(Offset.zero);
    final rightHingeBottom = rightPanel.localToGlobal(
      Offset(0, rightPanel.size.height),
    );
    final centerTop = centerPanel.localToGlobal(Offset.zero);
    final centerBottom = centerPanel.localToGlobal(
      Offset(0, centerPanel.size.height),
    );

    expect(leftHingeTop.dy, closeTo(centerTop.dy, 3));
    expect(rightHingeTop.dy, closeTo(centerTop.dy, 3));
    expect(leftHingeBottom.dy, closeTo(centerBottom.dy, 3));
    expect(rightHingeBottom.dy, closeTo(centerBottom.dy, 3));
    expect(leftPanel.size.height, closeTo(centerPanel.size.height, 1));
    expect(rightPanel.size.height, closeTo(centerPanel.size.height, 1));
    expect(
      leftPanel.size.width / centerPanel.size.width,
      closeTo(4 / 9, 0.02),
    );
    expect(
      tester.getSize(find.byKey(const Key('shelf-cubby-1'))).height,
      lessThanOrEqualTo(
        tester.getSize(find.byKey(const Key('shelf-cubby-8'))).height + 1,
      ),
    );

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('vue table : glisser un jeu vers l’armoire le range',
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
              item('2', 'Harmonies'),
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

    await tester.tap(find.text('Table'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    final game = find.byKey(const Key('table-game-2'));
    final shelf = find.byKey(const Key('table-shelf-drop'));
    expect(game, findsOneWidget);
    expect(shelf, findsOneWidget);

    final start = tester.getCenter(game);
    final end = tester.getCenter(shelf);
    final gesture = await tester.startGesture(start);
    await tester.pump(const Duration(milliseconds: 16));
    await gesture.moveTo(Offset.lerp(start, end, 0.5)!);
    await tester.pump();
    await gesture.moveTo(end);
    await tester.pump();
    await gesture.up();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.textContaining('Rangé dans la ludothèque'), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 2400));
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 1));
  });
}
