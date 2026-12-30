import 'package:collection_app/models/boardgame_play_session.dart';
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

      final saved = <BoardgamePlaySession>[];
      await tester.pumpWidget(MaterialApp(home: PlayV2TestPage(item: item, onSave: (s) async => saved.add(s))));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);

      // Case de score : au pavé sur téléphone.
      if (size.width < 700) {
        final cell = find.byKey(const ValueKey('cell_0_0'));
        await tester.scrollUntilVisible(
          cell,
          250,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        await tester.tap(cell);
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(FilledButton, '7'));
        await tester.tap(find.widgetWithText(FilledButton, 'Suivant ›'));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(FilledButton, '9'));
        await tester.tap(find.widgetWithText(FilledButton, 'OK'));
        await tester.pumpAndSettle();
      }

      // Des points saisis (au pavé) : confirmation avant de retirer.
      if (size.width < 700) {
        final seat = find.byKey(const ValueKey('seat-Kiki'));
        await tester.scrollUntilVisible(
          seat,
          -250,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Retirer Kiki'));
        await tester.pumpAndSettle();
        expect(find.text('Retirer Kiki ?'), findsOneWidget);
        await tester.tap(find.text('Garder'));
        await tester.pumpAndSettle();
        expect(seat, findsOneWidget);
      }

      // Un nom déjà connu tapé à la main : homonyme à distinguer.
      final add = find.byKey(const ValueKey('new_player'));
      await tester.scrollUntilVisible(
        add,
        -250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(add);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, 'Nom du joueur'),
        'kiki',
      );
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(find.text('« Kiki » existe déjà'), findsOneWidget);
      expect(find.textContaining('souvent avec Ghighi'), findsOneWidget);
      expect(find.textContaining(': Sea Salt & Paper 🏆'), findsOneWidget);
      await tester.tap(find.text('Quelqu’un d’autre'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Ajouter'));
      await tester.pumpAndSettle();
      expect(find.text('kiki 2'), findsWidgets);

      // Finir : la partie est enregistrée, puis l'écran de fin.
      final finish = find.text('Finir la partie');
      await tester.scrollUntilVisible(
        finish,
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(finish);
      await tester.pumpAndSettle();
      expect(find.text('Revanche'), findsOneWidget);
      expect(saved.single.players, contains('kiki 2'));
      expect(saved.single.shareId, isNotNull);
      expect(tester.takeException(), isNull);
      // Laisse passer le délai d'enregistrement du brouillon.
      await tester.pump(const Duration(seconds: 1));
    });
  }
}
