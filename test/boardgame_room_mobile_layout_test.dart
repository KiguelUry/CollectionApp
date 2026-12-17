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
        gamesPlayed: 0,
        isFavorite: id == '1',
      );

  testWidgets('layout mobile 360×800 sans overflow RenderFlex', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);

    FlutterErrorDetails? overflow;
    final old = FlutterError.onError;
    FlutterError.onError = (d) {
      if (d.exceptionAsString().contains('overflowed')) {
        overflow ??= d;
      }
      old?.call(d);
    };
    addTearDown(() => FlutterError.onError = old);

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
              baseGamesCount: 12,
              expansionsCount: 2,
              wishlistCount: 3,
              favoritesCount: 1,
              totalPlaysCount: 4,
              loanedCount: 0,
              onOpenGame: (_) {},
              onOpenCollection: () {},
              onOpenWishlist: () {},
              onOpenDiscover: () {},
              onOpenPlays: () {},
              onOpenSearch: () {},
            ),
          ),
        ),
      ),
    );

    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    // Vue Ludothèque : portes fermées compactes → 4 cartes visibles sans scroll.
    final ludotheque = find.text('Ludothèque');
    if (ludotheque.evaluate().isNotEmpty) {
      await tester.tap(ludotheque.first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 450));
    }

    final details = overflow;
    if (details != null) {
      final buf = StringBuffer();
      details.informationCollector?.call().forEach(buf.writeln);
      // ignore: avoid_print
      print('OVERFLOW: ${details.exceptionAsString()}\n$buf');
    }

    expect(details, isNull, reason: details?.exceptionAsString());
    expect(find.textContaining('Toucher pour ouvrir'), findsOneWidget);
    expect(find.text('Ma collection'), findsOneWidget);
    expect(find.textContaining('Tendances BGG'), findsOneWidget);
    expect(find.textContaining('Scores & podium'), findsOneWidget);
    expect(find.textContaining('Tirez 3'), findsNothing);
    expect(find.text('Son'), findsNothing);
  });
}
