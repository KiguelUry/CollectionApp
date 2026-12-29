import 'package:collection_app/models/boardgame_play_session.dart';
import 'package:collection_app/models/collection_item.dart';
import 'package:collection_app/screens/global_play_history_screen.dart';
import 'package:collection_app/services/global_play_history_service.dart';
import 'package:collection_app/widgets/boardgame/play_v2_test_page.dart';
import 'package:collection_app/widgets/boardgame_score_grid_editor.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUpAll(() => initializeDateFormatting('fr_FR'));

  Map<String, dynamic> session(String date) => {
        'date': date,
        'players': ['ghi', 'Kiki'],
        'winner': 'Kiki',
        'scores': {'ghi': 3, 'Kiki': 7},
      };

  testWidgets('couleur préférée et groupe gardé', (tester) async {
    SharedPreferences.setMockInitialValues({
      'parties_v2_favcolors': '{"kiki":5}',
    });
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 800);
    addTearDown(tester.view.reset);
    final item = CollectionItem.fromJson({
      'id': 'i1',
      'title': 'Zenith',
      'category': 'boardgame',
      'metadata': {
        'boardgame_plays': [session('2026-11-02'), session('2026-11-01')],
      },
    });
    await tester.pumpWidget(MaterialApp(home: PlayV2TestPage(item: item)));
    await tester.pumpAndSettle();

    Color seatColor(String name) => (tester
            .widget<Material>(find.byKey(ValueKey('seat-$name')))
            .shape as RoundedRectangleBorder)
        .side
        .color;
    expect(seatColor('Kiki'), kBoardgameColumnPalette[5]);
    // La tablée habituelle est proposée.
    expect(find.text('Kiki + ghi'), findsOneWidget);

    final keep = find.text('Garder ce groupe');
    await tester.ensureVisible(keep);
    await tester.pumpAndSettle();
    await tester.tap(keep);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byWidgetPredicate(
        (w) =>
            w is TextField &&
            (w.decoration?.labelText?.startsWith('Nom du groupe') ?? false),
      ),
      'Duo',
    );
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(find.widgetWithText(InputChip, 'Duo'), findsOneWidget);
    expect(find.text('Kiki + ghi'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('classement 2.0 : filtre puis fiche joueur', (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 800);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: GlobalPlayHistoryScreen(
          trial: true,
          initialEntries: [
            GlobalPlayHistoryEntry(
              itemId: 'i1',
              title: 'Zenith',
              sessionIndex: 0,
              session: BoardgamePlaySession.fromJson(session('2026-11-02')),
            ),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();
    // Carte dépliée : une étiquette par joueur, sans « x joueurs ».
    await tester.tap(find.text('1 partie jouée'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('tag-Kiki')), findsOneWidget);
    expect(find.byKey(const ValueKey('tag-ghi')), findsOneWidget);
    expect(find.text('2 joueurs'), findsNothing);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('Classement'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('filter_players')), findsOneWidget);
    expect(find.byType(DropdownButtonFormField<String>), findsNothing);

    final row = find.byKey(const ValueKey('player-row-Kiki'));
    await tester.scrollUntilVisible(
      row,
      200,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.pumpAndSettle();
    await tester.tap(row);
    await tester.pumpAndSettle();
    expect(find.text('Fiche de Kiki'), findsOneWidget);
    expect(find.text('ghi, battu 1 fois'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
