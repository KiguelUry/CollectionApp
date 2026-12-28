import 'package:collection_app/widgets/media_quick_search_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUpAll(() => dotenv.testLoad(fileInput: 'DISCOGS_TOKEN=test'));

  test('reconnaît un code-barres, pas un titre chiffré', () {
    expect(barcodeFromQuery('602547288240'), '602547288240');
    expect(barcodeFromQuery(' 0 602547-288240 '), '0602547288240');
    expect(barcodeFromQuery('1989'), isNull);
    expect(barcodeFromQuery('Blink 182'), isNull);
  });

  testWidgets('un seul champ de recherche, sans débordement à 360×800', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showMediaQuickSearchSheet(context),
              child: const Text('ouvrir'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('ouvrir'));
    await tester.pumpAndSettle();

    expect(find.byType(TextField), findsOneWidget);
    expect(find.text('Artiste, album ou code-barres'), findsOneWidget);
    expect(find.byTooltip('Scanner un code-barres'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
