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

      await tester.pumpWidget(
        MaterialApp(
          home: PartiesV2Screen(
            load: () async => (
              games: const <CollectionItem>[],
              plays: [play('Sea Salt & Paper', 'Kiki'), play('Zenith', 'Kiki')],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('🏆 Kiki'), findsNWidgets(2));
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
