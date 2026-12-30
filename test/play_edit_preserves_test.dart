import 'package:collection_app/models/boardgame_play_session.dart';
import 'package:collection_app/models/collection_item.dart';
import 'package:collection_app/widgets/boardgame/play_v2_test_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Anciennes parties de formes variées : les rouvrir et enregistrer sans rien
/// toucher ne doit rien changer.
final _plays = <String, Map<String, dynamic>>{
  'scores anciens sans grille': {
    'date': '2023-02-01',
    'players': ['Kiki', 'Maman'],
    'winner': 'Kiki',
    'scores': {'Kiki': 42, 'Maman': 30},
    'track_scores': true,
  },
  'sans points, motif écrit à la main': {
    'date': '2024-03-02',
    'players': ['Kiki', 'Maman'],
    'winner': 'Maman',
    'win_reason': 'Conquête du donjon',
    'track_scores': false,
    'win_condition': 'no_score',
    'notes': 'Belle soirée',
    'created_at': '2024-03-02T20:00:00.000Z',
    'share_id': 'abc',
  },
  'feuille personnalisée avec gagnant forcé': {
    'date': '2025-05-05',
    'players': ['Kiki', 'Maman'],
    'winner': 'Maman',
    'winner_manually_forced': true,
    'track_scores': true,
    'win_condition': 'custom_template',
    'preset_name': 'Duel',
    'score_template': {
      'lines': ['Villes', 'Routes'],
      'rules': [
        {'target': 'total', 'op': 'gte', 'value': 5},
      ],
    },
    'score_grid': {
      'players': ['Kiki', 'Maman'],
      'rounds': [
        {
          'label': 'Villes',
          'scores': [9, 1],
        },
        {
          'label': 'Routes',
          'scores': [2, null],
        },
      ],
    },
  },
  'coopératif perdu': {
    'date': '2025-06-06',
    'players': ['Kiki', 'Maman'],
    'confrontation_type': 'cooperative',
    'coop_victory': false,
    'coop_team_count': 1,
    'track_scores': false,
    'win_condition': 'no_score',
  },
  'équipes, score le plus bas': {
    'date': '2025-07-07',
    'players': ['Kiki', 'Maman', 'Papa', 'Flo'],
    'winner': 'Rouges',
    'confrontation_type': 'teams',
    'use_teams': true,
    'track_scores': true,
    'win_condition': 'lowest',
    'score_grid': {
      'players': ['Kiki', 'Maman', 'Papa', 'Flo'],
      'teams': ['Rouges', 'Rouges', 'Bleus', 'Bleus'],
      'rounds': [
        {
          'label': 'Tour 1',
          'scores': [1, 2, 3, 4],
        },
      ],
    },
  },
};

void main() {
  setUpAll(() => initializeDateFormatting('fr_FR'));

  Future<BoardgamePlaySession> reopenAndSave(
    WidgetTester tester,
    Map<String, dynamic> raw, {
    Future<void> Function()? edit,
  }) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 800);
    addTearDown(tester.view.reset);
    final saved = <BoardgamePlaySession>[];
    await tester.pumpWidget(
      MaterialApp(
        home: PlayV2TestPage(
          item: CollectionItem.fromJson({
            'id': 'i1',
            'title': 'Zenith',
            'metadata': {
              'boardgame_plays': [raw],
            },
          }),
          initial: BoardgamePlaySession.fromJson(raw),
          onSave: (s) async => saved.add(s),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await edit?.call();
    final button = find.text('Enregistrer les modifications');
    await tester.scrollUntilVisible(
      button,
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    return saved.single;
  }

  for (final entry in _plays.entries) {
    testWidgets('inchangée : ${entry.key}', (tester) async {
      final original = BoardgamePlaySession.fromJson(entry.value).toJson();
      final saved = (await reopenAndSave(tester, entry.value)).toJson();
      // Seul ajout admis : l'identifiant de partage, comme en 1.0.
      if (!original.containsKey('share_id')) saved.remove('share_id');
      expect(saved, original);
    });
  }

  testWidgets('corriger un score met le gagnant à jour', (tester) async {
    final raw = _plays['équipes, score le plus bas']!;
    final saved = await reopenAndSave(
      tester,
      raw,
      edit: () async {
        final cell = find.byKey(const ValueKey('cell_0_0'));
        await tester.scrollUntilVisible(
          cell,
          250,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        await tester.tap(cell);
        await tester.pumpAndSettle();
        // Les Rouges passent à 92 : les Bleus (7) l'emportent.
        await tester.tap(find.widgetWithText(FilledButton, '9'));
        await tester.tap(find.widgetWithText(FilledButton, '0'));
        await tester.tap(find.widgetWithText(FilledButton, 'OK'));
        await tester.pumpAndSettle();
      },
    );
    expect(saved.winner, 'Bleus');
    expect(saved.date, DateTime(2025, 7, 7));
    expect(saved.scoreGrid!.teams, ['Rouges', 'Rouges', 'Bleus', 'Bleus']);
  });

  testWidgets('corriger la note ne change que la note', (tester) async {
    final raw = _plays['scores anciens sans grille']!;
    final saved = await reopenAndSave(
      tester,
      raw,
      edit: () async {
        final notes = find.byWidgetPredicate(
          (w) =>
              w is TextField &&
              w.decoration?.labelText == 'Un souvenir de cette partie ?',
        );
        await tester.scrollUntilVisible(
          notes,
          300,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.enterText(notes, 'Revanche à prévoir');
        await tester.pumpAndSettle();
      },
    );
    final json = saved.toJson()..remove('share_id');
    expect(json.remove('notes'), 'Revanche à prévoir');
    expect(json, BoardgamePlaySession.fromJson(raw).toJson());
  });
}
