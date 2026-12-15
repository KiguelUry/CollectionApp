import 'package:collection_app/models/collection_category.dart';
import 'package:collection_app/models/collection_item.dart';
import 'package:collection_app/widgets/boardgame_room/boardgame_room_hero.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  CollectionItem _item(
    String id,
    String title, {
    bool favorite = false,
    int? gamesPlayed,
    int? playingTime,
  }) {
    return CollectionItem(
      id: id,
      title: title,
      category: CollectionCategory.boardgame,
      isWishlist: false,
      gamesPlayed: gamesPlayed,
      playingTime: playingTime,
      minPlayers: 1,
      maxPlayers: 4,
      metadata: favorite ? {'is_favorite': true} : null,
    );
  }

  testWidgets('BoardgameRoomHero monte la scène Paloma', (tester) async {
    tester.view.physicalSize = const Size(900, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);

    final owned = [
      _item('1', 'Everdell', favorite: true, playingTime: 45, gamesPlayed: 3),
      _item('2', 'Dune: Imperium', favorite: true, playingTime: 120),
      _item('3', '7 Wonders', playingTime: 30, gamesPlayed: 0),
      _item('4', 'Zenith', playingTime: 60),
      _item('5', 'Faraway', playingTime: 25, gamesPlayed: 0),
    ];

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: BoardgameRoomHero(
            owned: owned,
            onOpenItem: (_) {},
            onOpenFingerPick: () {},
          ),
        ),
      ),
    );

    expect(find.byKey(const ValueKey('boardgame_room_hero')), findsOneWidget);

    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.textContaining('Astuce'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('BoardgameRoomHero hauteur mobile ~400', (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: BoardgameRoomHero(
            owned: [
              _item('a', 'Catan', favorite: true),
            ],
            onOpenItem: (_) {},
            onOpenFingerPick: () {},
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    final box = tester.renderObject<RenderBox>(
      find.byKey(const ValueKey('boardgame_room_hero')),
    );
    expect(box.size.height, 400);
    expect(tester.takeException(), isNull);
  });
}
