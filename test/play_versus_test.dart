import 'package:collection_app/models/boardgame_play_session.dart';
import 'package:collection_app/models/boardgame_score_grid.dart';
import 'package:collection_app/widgets/boardgame_play_history_panel.dart';
import 'package:collection_app/widgets/play_versus_scene.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

BoardgamePlaySession? _result;

/// Ouvre l'édition d'une partie « sans grille » en 360×800.
Future<void> _open(WidgetTester tester, BoardgamePlaySession initial) async {
  tester.view.physicalSize = const Size(360, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  _result = null;
  await tester.pumpWidget(
    MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () async {
              _result = await Navigator.push<BoardgamePlaySession>(
                context,
                MaterialPageRoute(
                  builder: (_) => BoardgamePlaySessionPage(initial: initial),
                ),
              );
            },
            child: const Text('Ouvrir'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Ouvrir'));
  await tester.pumpAndSettle();
}

/// Ancien format : noms seuls, pas de grille.
BoardgamePlaySession _legacy(List<String> players, {String? winner}) =>
    BoardgamePlaySession.fromJson({
      'date': '2026-05-01',
      'players': players,
      'winner': ?winner,
      'track_scores': false,
      'status': 'finished',
    });

Future<void> _scrollTo(WidgetTester tester, Finder finder) async {
  await tester.scrollUntilVisible(
    finder,
    200,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.pumpAndSettle();
}

Future<void> _save(WidgetTester tester) async {
  await tester.tap(
    find.descendant(
      of: find.byType(AppBar),
      matching: find.byTooltip('Enregistrer'),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await initializeDateFormatting('fr_FR');
    await Supabase.initialize(
      url: 'http://localhost:1',
      publishableKey: 'test',
      debug: false,
    );
  });

  testWidgets('2 joueurs : face-à-face, couronne au tap', (tester) async {
    await _open(tester, _legacy(['Alice', 'Bob']));
    expect(find.text('Joueurs à la table'), findsOneWidget);
    expect(find.text('Ajouter un joueur'), findsOneWidget);
    expect(find.text('Joueurs'), findsNothing);

    final bob = find.byKey(const ValueKey('fighter-Bob'));
    await _scrollTo(tester, bob);
    expect(find.byKey(const ValueKey('versus_badge')), findsOneWidget);
    expect(find.byKey(const ValueKey('winner_crown')), findsNothing);
    await tester.tap(bob);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('winner_crown')), findsOneWidget);
    expect(tester.takeException(), isNull);

    await _save(tester);
    expect(_result!.players, ['Alice', 'Bob']);
    expect(_result!.effectiveWinner, 'Bob');
    final reloaded = BoardgamePlaySession.fromJson(_result!.toJson());
    expect(reloaded.effectiveWinner, 'Bob');
    expect(reloaded.trackScores, isFalse);
    expect(reloaded.scoreGrid!.hasScores, isFalse);
  });

  testWidgets('3+ joueurs : grille sans VS, gagnant existant puis égalité',
      (tester) async {
    await _open(
      tester,
      _legacy(['Alice', 'Bob', 'Chloé', 'Dan'], winner: 'Chloé'),
    );
    await _scrollTo(tester, find.text('Aucun / Égalité'));
    expect(find.byType(PlayVersusScene), findsOneWidget);
    expect(find.byKey(const ValueKey('versus_badge')), findsNothing);
    for (final name in ['Alice', 'Bob', 'Chloé', 'Dan']) {
      expect(find.byKey(ValueKey('fighter-$name')), findsOneWidget);
    }
    expect(find.byKey(const ValueKey('winner_crown')), findsOneWidget);
    await tester.tap(find.text('Aucun / Égalité'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('winner_crown')), findsNothing);
    expect(tester.takeException(), isNull);

    await _save(tester);
    expect(_result!.effectiveWinner, isNull);
    expect(_result!.winnerLine, 'Aucun / Égalité');
  });

  testWidgets('« Ajouter un joueur » alimente la scène et le retire du duel',
      (tester) async {
    await _open(tester, _legacy(['Alice', 'Bob']));
    await _scrollTo(tester, find.text('Ajouter un joueur'));
    await tester.tap(find.text('Ajouter un joueur'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Nom'), 'Zoé');
    await tester.tap(find.widgetWithText(FilledButton, 'Ajouter'));
    await tester.pumpAndSettle();
    await _scrollTo(tester, find.byKey(const ValueKey('fighter-Zoé')));
    expect(find.byKey(const ValueKey('versus_badge')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('2 équipes : deux cartes avec leurs membres', (tester) async {
    await _open(
      tester,
      BoardgamePlaySession(
        date: DateTime(2026, 5, 1),
        players: const ['Alice', 'Bob', 'Chloé', 'Dan'],
        winCondition: BoardgameWinCondition.noScore,
        confrontationType: BoardgameConfrontationType.teams,
        useTeams: true,
        scoreGrid: const BoardgameScoreGrid(
          players: ['Alice', 'Bob', 'Chloé', 'Dan'],
          teams: ['Rouges', 'Rouges', 'Bleus', 'Bleus'],
          rounds: [],
        ),
      ),
    );
    final blues = find.byKey(const ValueKey('fighter-Bleus'));
    await _scrollTo(tester, blues);
    expect(find.byKey(const ValueKey('versus_badge')), findsOneWidget);
    expect(find.text('Chloé, Dan'), findsOneWidget);
    await tester.tap(blues);
    await tester.pumpAndSettle();
    await _save(tester);
    expect(_result!.effectiveWinner, 'Bleus');
    expect(_result!.winnerLine, '🏆 Bleus · Chloé et Dan');
    expect(tester.takeException(), isNull);
  });
}
