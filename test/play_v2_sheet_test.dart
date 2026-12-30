import 'package:collection_app/models/boardgame_play_session.dart';
import 'package:collection_app/models/collection_item.dart';
import 'package:collection_app/widgets/boardgame/play_v2_test_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUpAll(() => initializeDateFormatting('fr_FR'));

  for (final size in const [Size(360, 800), Size(1400, 900)]) {
    testWidgets('feuille perso et couleur à $size', (tester) async {
      SharedPreferences.setMockInitialValues({
        // Motif calculé mémorisé à tort par la version précédente.
        'parties_v2_winset_i1':
            '{"needed":1,"ways":[{"name":">= 4 catégories (valeur >= 1)","kind":"sole"}]}',
      });
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(tester.view.reset);

      final session = {
        'date': '2026-11-13',
        // Partie encore en cours : on la finit ici.
        'status': 'in_progress',
        'players': ['Kiki', 'Maman'],
        'winner': 'Kiki',
        'track_scores': true,
        'win_condition': 'custom_template',
        'preset_name': '2 joueurs',
        'win_reason': '>= 4 catégories (valeur >= 1)',
        'score_template': {
          'lines': ['Mercure', 'Vénus', 'Terre', 'Mars'],
          'rules': [
            {'target': 'total', 'op': 'gte', 'value': 5},
            {'target': 'anyLine', 'op': 'gte', 'value': 3},
          ],
          'match': 'or',
        },
        'score_grid': {
          'players': ['Kiki', 'Maman'],
          'rounds': [
            {'label': 'Mercure', 'scores': [3, 1]},
            {'label': 'Vénus', 'scores': [1, 1]},
            {'label': 'Terre', 'scores': [1, null]},
            {'label': 'Mars', 'scores': [null, null]},
          ],
        },
      };
      final item = CollectionItem.fromJson({
        'id': 'i1',
        'title': 'Zenith',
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

      expect(find.text('Chacun pour soi · Feuille perso « 2 joueurs »'),
          findsOneWidget);

      Future<void> show(Finder target) async {
        await tester.scrollUntilVisible(
          target,
          250,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
      }

      await show(find.byTooltip('Couleur de Kiki'));
      await tester.tap(find.byTooltip('Couleur de Kiki'));
      await tester.pumpAndSettle();
      await show(find.byKey(const ValueKey('swatch-3')));
      await tester.tap(find.byKey(const ValueKey('swatch-3')));
      await tester.pumpAndSettle();

      await show(find.text('Score total : au moins (≥) 5'));
      expect(find.text('atteint par Kiki'), findsNWidgets(2));
      expect(find.text('>= 4 catégories (valeur >= 1)'), findsNothing);
      expect(tester.takeException(), isNull);

      // La feuille perso est bien cochée, et s'enregistre sur l'appareil.
      final chip = find.text('Chacun pour soi · Feuille perso « 2 joueurs »');
      await tester.scrollUntilVisible(
        chip,
        -250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(chip);
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<ChoiceChip>(
              find.widgetWithText(ChoiceChip, 'Feuille personnalisée'),
            )
            .selected,
        isTrue,
      );
      final name = find.byWidgetPredicate(
        (w) =>
            w is TextField &&
            w.decoration?.labelText == 'Nom du template perso',
      );
      await show(name);
      await tester.enterText(name, 'Duel');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('parties_v2_doc_local_i1'), contains('Duel'));
      // Laisser disparaître le message avant de toucher le bas de l'écran.
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      // Partie déjà enregistrée rejouée : elle ne compte qu'une fois.
      final finish = find.text('Finir la partie');
      await show(finish);
      await tester.tap(finish);
      await tester.pumpAndSettle();
      expect(find.text('Kiki  1 – 0  Maman'), findsOneWidget);
      expect(find.textContaining('>='), findsNothing);
    });
  }
}
