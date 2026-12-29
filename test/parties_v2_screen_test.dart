import 'package:collection_app/models/boardgame_play_session.dart';
import 'package:collection_app/screens/global_play_history_screen.dart';
import 'package:collection_app/services/global_play_history_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUpAll(() => initializeDateFormatting('fr_FR'));

  GlobalPlayHistoryEntry play(String title, String date, List<String> players) =>
      GlobalPlayHistoryEntry(
        itemId: title,
        title: title,
        sessionIndex: 0,
        session: BoardgamePlaySession.fromJson({
          'date': date,
          'players': players,
          'winner': players.first,
        }),
      );

  for (final size in const [Size(360, 800), Size(1400, 800)]) {
    testWidgets('essai 2.0 : mois et filtres sans débordement à $size', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        MaterialApp(
          home: GlobalPlayHistoryScreen(
            trial: true,
            initialEntries: [
              play('Zenith', '2026-12-20', ['Kiki', 'Ghighi']),
              play('Faraway', '2026-11-20', ['Flo', 'Kiki']),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('décembre 2026'), findsOneWidget);
      expect(find.text('novembre 2026'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('filter_players')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.widgetWithText(ChoiceChip, 'Flo'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ChoiceChip, 'Flo'));
      await tester.pumpAndSettle();
      expect(find.text('Faraway'), findsWidgets);
      expect(find.text('décembre 2026'), findsNothing);

      await tester.tap(find.byTooltip('Jeux'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }
}
