import 'dart:convert';
import 'dart:math' as math;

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
    final wingCell = tester.renderObject<RenderBox>(
      find.byKey(const Key('shelf-cubby-1')),
    );
    final centerCell = tester.renderObject<RenderBox>(
      find.byKey(const Key('shelf-cubby-8')),
    );
    expect(wingCell.size.width, closeTo(wingCell.size.height, 0.6));
    expect(centerCell.size.width, closeTo(centerCell.size.height, 0.6));
    expect(wingCell.size.width, closeTo(centerCell.size.width, 0.6));

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('PC : cases carrées et ailes proches du centre', (tester) async {
    for (final width in [768.0, 1024.0, 1440.0, 1920.0]) {
      SharedPreferences.setMockInitialValues({});
      await (await SharedPreferences.getInstance()).clear();
      tester.view.physicalSize = Size(width, 1200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: BoardgameRoomHero(
              items: [
                for (var i = 1; i <= 8; i++) item('$i', 'Jeu $i'),
              ],
              totalGamesCount: 8,
              baseGamesCount: 8,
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
      for (var i = 0; i < 30; i++) {
        await tester.pump(const Duration(milliseconds: 50));
        if (find.byKey(const Key('shelf-panel-center')).evaluate().isNotEmpty) {
          break;
        }
      }

      final center = tester.renderObject<RenderBox>(
        find.byKey(const Key('shelf-panel-center')),
      );
      final left = tester.renderObject<RenderBox>(
        find.byKey(const Key('shelf-panel-left')),
      );
      final right = tester.renderObject<RenderBox>(
        find.byKey(const Key('shelf-panel-right')),
      );
      final cell = tester.renderObject<RenderBox>(
        find.byKey(const Key('shelf-cubby-8')),
      );
      expect(cell.size.width, closeTo(cell.size.height, 0.6), reason: '$width');

      double edge(RenderBox box, {required bool leftSide}) {
        final xs = [
          for (final o in [
            Offset.zero,
            Offset(box.size.width, 0),
            Offset(0, box.size.height),
            Offset(box.size.width, box.size.height),
          ])
            box.localToGlobal(o).dx,
        ];
        return leftSide ? xs.reduce(math.min) : xs.reduce(math.max);
      }
      final leftOuter = edge(left, leftSide: true);
      final rightOuter = edge(right, leftSide: false);
      final layout = tester.renderObject<RenderBox>(
        find.byKey(const Key('shelf-u-layout')),
      );
      final layoutLeft = layout.localToGlobal(Offset.zero).dx;
      final fill = (rightOuter - leftOuter) / layout.size.width;
      final centerLeft = center.localToGlobal(Offset.zero).dx;
      final centerRight =
          center.localToGlobal(Offset(center.size.width, 0)).dx;
      final leftHinge = left.localToGlobal(Offset(left.size.width, 0)).dx;
      final rightHinge = right.localToGlobal(Offset.zero).dx;
      final leftGap = centerLeft - leftHinge;
      final rightGap = rightHinge - centerRight;
      expect(fill, inInclusiveRange(0.84, 0.90), reason: 'fill $width $fill');
      expect(leftOuter, greaterThanOrEqualTo(layoutLeft - 1), reason: 'clip $width');
      expect(
        rightOuter,
        lessThanOrEqualTo(layoutLeft + layout.size.width + 1),
        reason: 'clip droit $width',
      );
      for (final index in [0, 7, 8, 23, 24, 31]) {
        final cubby = tester.renderObject<RenderBox>(
          find.byKey(Key('shelf-cubby-$index')),
        );
        final topLeft = cubby.localToGlobal(Offset.zero);
        final bottomRight = cubby.localToGlobal(
          Offset(cubby.size.width, cubby.size.height),
        );
        expect(topLeft.dx, greaterThanOrEqualTo(-1), reason: 'x $index $width');
        expect(topLeft.dy, greaterThanOrEqualTo(-1), reason: 'y $index $width');
        expect(bottomRight.dx, lessThanOrEqualTo(width + 1));
        expect(bottomRight.dy, lessThanOrEqualTo(1201));
      }

      expect(leftGap, inInclusiveRange(16, 36), reason: 'gap gauche $width');
      expect(rightGap, inInclusiveRange(16, 36), reason: 'gap droite $width');

      final plant = find.byKey(const Key('shelf-ledge-plant'));
      expect(plant, findsOneWidget, reason: 'plante $width');
      final plantBox = tester.renderObject<RenderBox>(plant);
      final plantBottom = plantBox.localToGlobal(
        Offset(0, plantBox.size.height),
      );
      final centerTop = center.localToGlobal(Offset.zero);
      expect(
        plantBottom.dy,
        closeTo(centerTop.dy, 3),
        reason: 'pot sur la corniche $width',
      );
      expect(plantBox.size.width, closeTo(center.size.width, 1));

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 1));
    }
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
