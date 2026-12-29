import 'package:collection_app/models/boardgame_play_session.dart';
import 'package:collection_app/models/collection_item.dart';
import 'package:collection_app/screens/parties_v2_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUpAll(() => initializeDateFormatting('fr_FR'));

  for (final size in const [Size(360, 800), Size(1400, 800)]) {
    testWidgets('les trois onglets tiennent à $size', (tester) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      PartyV2Entry play(String title, String winner) => PartyV2Entry(
            title: title,
            session: BoardgamePlaySession(
              date: DateTime(2026, 12, 27),
              players: const ['Ghighi', 'Kiki', 'Amandine'],
              winner: winner,
              winnerManuallyForced: true,
              scores: const {'Ghighi': 37, 'Kiki': 48},
            ),
          );

      final teams = PartyV2Entry(
        title: 'DJ Set',
        session: BoardgamePlaySession.fromJson({
          'date': '2026-11-21',
          'players': ['Amandine', 'Flo', 'Ghighi', 'Kiki'],
          'winner': 'Équipe A',
          'track_scores': true,
          'use_teams': true,
          'confrontation_type': 'teams',
          'score_grid': {
            'players': ['Amandine', 'Flo', 'Ghighi', 'Kiki'],
            'teams': ['Équipe A', 'Équipe A', 'Équipe B', 'Équipe B'],
            'rounds': [
              {
                'scores': [3, null, 2, null],
              },
            ],
          },
        }),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: PartiesV2Screen(
            load: () async => (
              games: const <CollectionItem>[],
              plays: [
                play('Sea Salt & Paper', 'Kiki'),
                play('Zenith', 'Kiki'),
                teams,
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.emoji_events_rounded), findsNWidgets(3));
      expect(find.text('Amandine, Flo'), findsOneWidget);
      expect(find.text('0'), findsNothing);
      expect(find.text('48'), findsNWidgets(2));
      expect(find.byTooltip('Identités joueurs'), findsOneWidget);
      expect(tester.takeException(), isNull);

      for (final tab in ['Classement', 'Jeux']) {
        await tester.tap(find.text(tab));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
      expect(find.textContaining('👑 Kiki'), findsNWidgets(2));
    });
  }
}
