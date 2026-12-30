import 'package:collection_app/models/boardgame_play_session.dart';
import 'package:collection_app/models/collection_item.dart';
import 'package:collection_app/widgets/boardgame/play_v2_test_page.dart';
import 'package:collection_app/widgets/boardgame_score_grid_editor.dart';
import 'package:collection_app/widgets/play_versus_scene.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUpAll(() => initializeDateFormatting('fr_FR'));

  testWidgets('la couleur choisie pour une équipe se voit dans le VS', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1400, 1600);
    addTearDown(tester.view.reset);
    final session = {
      'date': '2026-11-21',
      'players': ['Amandine', 'Flo', 'ghi', 'Kiki'],
      'track_scores': true,
      'use_teams': true,
      'confrontation_type': 'teams',
      'score_grid': {
        'players': ['Amandine', 'Flo', 'ghi', 'Kiki'],
        'teams': ['Équipe A', 'Équipe A', 'Équipe B', 'Équipe B'],
        'rounds': [
          {
            'scores': [3, null, 2, null],
          },
        ],
      },
    };
    final item = CollectionItem.fromJson({
      'id': 'i1',
      'title': 'DJ Set',
      'category': 'boardgame',
      'metadata': {
        'boardgame_plays': [session],
      },
    });
    await tester.pumpWidget(
      MaterialApp(
        home: PlayV2TestPage(
          item: item,
          onSave: (_) async {},
          initial: BoardgamePlaySession.fromJson(session),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // La pastille de la première équipe ouvre le choix.
    final dot = find
        .descendant(
          of: find.widgetWithText(Card, 'Équipe A').first,
          matching: find.byType(CircleAvatar),
        )
        .first;
    await tester.tap(dot);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('team_swatch_5')));
    await tester.pumpAndSettle();

    final scene = tester.widget<PlayVersusScene>(find.byType(PlayVersusScene));
    expect(scene.fighters.first.color, kBoardgameColumnPalette[5]);
    expect(tester.takeException(), isNull);
  });
}
