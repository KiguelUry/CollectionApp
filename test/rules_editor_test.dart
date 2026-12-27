import 'package:collection_app/models/rule_section.dart';
import 'package:collection_app/screens/boardgame/personal_rules_editor_screen.dart';
import 'package:collection_app/widgets/rich_section_text_field.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('un texte existant n\'est pas dédoublé à la réouverture',
      (tester) async {
    List<RuleTextSpan>? emitted;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: RichSectionTextField(
            initialSpans: const [RuleTextSpan(text: 'Poser une tuile')],
            onChanged: (spans) => emitted = spans,
          ),
        ),
      ),
    );
    final field = tester.widget<TextField>(find.byType(TextField));
    final painted = field.controller!.buildTextSpan(
      context: tester.element(find.byType(TextField)),
      style: const TextStyle(),
      withComposing: false,
    );
    expect(painted.toPlainText(), 'Poser une tuile');

    await tester.enterText(find.byType(TextField), 'Poser une tuile.');
    expect(emitted!.map((s) => s.text).join(), 'Poser une tuile.');
  });

  testWidgets('composition IME : le texte et les spans restent alignés',
      (tester) async {
    final controller = RichRuleTextController.fromSpans(
      const [RuleTextSpan(text: 'Tour ', bold: true)],
    );
    addTearDown(controller.dispose);
    for (final word in ['d', 'de', 'des', 'dé']) {
      controller.value = TextEditingValue(
        text: 'Tour $word',
        selection: TextSelection.collapsed(offset: 5 + word.length),
        composing: TextRange(start: 5, end: 5 + word.length),
      );
      expect(controller.toSpans().map((s) => s.text).join(), controller.text);
    }
    controller.selection = const TextSelection(baseOffset: 0, extentOffset: 4);
    controller.toggleBoldAtSelection();
    expect(controller.toSpans().map((s) => s.text).join(), 'Tour dé');
    expect(controller.toSpans().first.bold, isFalse);
  });

  Future<List<String>> pumpEditor(
    WidgetTester tester, {
    bool Function()? fails,
    List<RuleSection>? sections,
  }) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final saved = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => PersonalRulesEditorScreen(
                    gameTitle: 'Carcassonne',
                    initialSections: sections ??
                        const [
                          RuleSection(
                            id: 'obj',
                            kind: RuleSectionKind.objective,
                            spans: [RuleTextSpan(text: 'Poser')],
                          ),
                        ],
                    onSave: (encoded) async {
                      if (fails?.call() ?? false) throw Exception('réseau');
                      saved.add(encoded);
                    },
                  ),
                ),
              ),
              child: const Text('Ouvrir'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Ouvrir'));
    await tester.pumpAndSettle();
    return saved;
  }

  String textOf(String encoded) =>
      RuleBodyCodec.decode(encoded).map((s) => s.plainText).join();

  final field = find.byKey(const ValueKey('rules_field_obj'));

  testWidgets('360×800 : ouvrir ne modifie rien, puis auto-save debouncée',
      (tester) async {
    final saved = await pumpEditor(tester);
    expect(find.text('Enregistré'), findsOneWidget);
    expect(tester.widget<TextField>(field).controller!.text, 'Poser');

    await tester.tap(field);
    await tester.pump(const Duration(seconds: 2));
    expect(saved, isEmpty);

    await tester.enterText(field, 'Poser une tuile');
    await tester.pump();
    expect(find.text('Modifications non enregistrées'), findsOneWidget);
    expect(saved, isEmpty);
    await tester.pump(PersonalRulesEditorScreen.autoSaveDelay);
    await tester.pump();
    expect(saved.map(textOf), ['Poser une tuile']);
    expect(find.text('Enregistré'), findsOneWidget);
    expect(find.text('Image'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('le retour écrit ce qui attendait encore', (tester) async {
    final saved = await pumpEditor(tester);
    await tester.enterText(field, 'Poser vite');
    await tester.pump();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(saved.map(textOf), ['Poser vite']);
    expect(find.byType(PersonalRulesEditorScreen), findsNothing);
  });

  testWidgets('dispose écrit ce qui attendait encore', (tester) async {
    final saved = await pumpEditor(tester);
    await tester.enterText(field, 'Avant fermeture');
    await tester.pumpWidget(const SizedBox());
    expect(saved.map(textOf), ['Avant fermeture']);
  });

  testWidgets('échec : reste non enregistré et demande avant de quitter',
      (tester) async {
    var offline = true;
    final saved = await pumpEditor(tester, fails: () => offline);
    await tester.enterText(field, 'Hors ligne');
    await tester.pump();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Enregistrement impossible'), findsOneWidget);
    await tester.tap(find.text('Rester'));
    await tester.pumpAndSettle();
    expect(find.text('Modifications non enregistrées'), findsOneWidget);

    offline = false;
    await tester.tap(find.widgetWithText(FilledButton, 'Enregistrer'));
    await tester.pumpAndSettle();
    expect(saved.map(textOf), ['Hors ligne']);
    expect(find.text('Enregistré'), findsOneWidget);
  });

  testWidgets('clavier ouvert : la barre + Image reste visible et l\'aperçu',
      (tester) async {
    await pumpEditor(tester);
    tester.view.viewInsets = const FakeViewPadding(bottom: 320);
    await tester.pumpAndSettle();
    final toolbar = find.byKey(const ValueKey('rules_toolbar'));
    expect(tester.getRect(toolbar).bottom, lessThanOrEqualTo(480));
    await tester.tap(find.byTooltip('Aperçu'));
    await tester.pumpAndSettle();
    expect(find.text('Poser', findRichText: true), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('quitter sans enregistrer ne réécrit rien', (tester) async {
    var offline = true;
    final saved = await pumpEditor(tester, fails: () => offline);
    await tester.enterText(field, 'Jeté');
    await tester.pump();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    offline = false;
    await tester.tap(find.text('Quitter sans enregistrer'));
    await tester.pumpAndSettle();
    expect(find.byType(PersonalRulesEditorScreen), findsNothing);
    expect(saved, isEmpty);
  });
}
