import 'package:collection_app/models/collection_item.dart';
import 'package:collection_app/widgets/boardgame/play_v2_test_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUpAll(() => initializeDateFormatting('fr_FR'));

  for (final size in const [Size(360, 800), Size(1400, 800)]) {
    testWidgets('relit une ancienne partie sans débordement à $size', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final item = CollectionItem.fromJson({
        'id': 'jeu',
        'title': 'Sea Salt & Paper',
        'metadata': {
          'boardgame_plays': [
            {
              'date': '2026-12-27',
              'players': ['Ghighi', 'Kiki'],
              'winner': 'Kiki',
              'win_reason': 'Sirènes',
              'track_scores': true,
              'score_grid': {
                'players': ['Ghighi', 'Kiki'],
                'rounds': [
                  {
                    'label': 'Tour 1',
                    'scores': [2, 12],
                  },
                ],
              },
            },
          ],
        },
      });

      await tester.pumpWidget(MaterialApp(home: PlayV2TestPage(item: item)));
      await tester.pumpAndSettle();

      expect(find.textContaining('rien n’est enregistré'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
