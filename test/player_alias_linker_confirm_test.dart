import 'package:collection_app/services/player_alias_service.dart';
import 'package:collection_app/widgets/player_alias_linker_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('lier demande confirmation, s’annule et se défait', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await PlayerAliasService.instance.resetAllLocalData();
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    Widget sheet() => MaterialApp(
          home: Scaffold(
            body: PlayerAliasLinkerSheet(
              knownNames: const ['ghi', 'Ghighi'],
              loadFriends: () async => const [],
            ),
          ),
        );
    await tester.pumpWidget(sheet());
    await tester.pumpAndSettle();

    Future<void> link() async {
      await tester.tap(find.text('Enregistrer'));
      await tester.pumpAndSettle();
      expect(find.text('C’est la même personne ?'), findsOneWidget);
      // Sans renommage : aucune partie n'est réécrite.
      await tester.tap(find.byType(CheckboxListTile));
      await tester.pump();
      await tester.tap(find.text('Oui, lier'));
      await tester.pumpAndSettle();
    }

    await tester.tap(find.text('Nouvelle identité'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilterChip, 'ghi'));
    await tester.tap(find.widgetWithText(FilterChip, 'Ghighi'));
    await tester.pump();
    await link();
    expect(PlayerAliasService.instance.identities.single.names, hasLength(2));
    expect(find.text('aussi : Ghighi'), findsOneWidget);

    await tester.tap(find.widgetWithText(TextButton, 'Annuler'));
    await tester.pumpAndSettle();
    expect(PlayerAliasService.instance.identities, isEmpty);

    // Un pseudo décoché quitte bien l'identité.
    await PlayerAliasService.instance.linkNames(['ghi', 'Ghighi']);
    // Rouvre la feuille pour relire les identités.
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(sheet());
    await tester.pumpAndSettle();
    await tester.tap(find.text('ghi'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilterChip, 'Ghighi'));
    await tester.pump();
    await tester.tap(find.text('Enregistrer'));
    await tester.pumpAndSettle();
    expect(PlayerAliasService.instance.identities.single.names, ['ghi']);
    expect(tester.takeException(), isNull);
  });
}
