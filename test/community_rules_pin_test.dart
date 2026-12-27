import 'package:collection_app/models/collection_category.dart';
import 'package:collection_app/models/collection_item.dart';
import 'package:collection_app/screens/community_forum_screen.dart';
import 'package:collection_app/services/community_rules_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(
      url: 'http://localhost:1',
      publishableKey: 'test',
      debug: false,
    );
  });

  testWidgets('360×800 : « Ajouter » rattache puis retire la règle de la fiche',
      (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final item = CollectionItem.fromJson({
      'id': 'item-1',
      'title': 'Carcassonne',
      'category': CollectionCategory.boardgame.dbValue,
    });
    final service = CommunityRulesService.instance;
    final rule = await service.publish(
      gameKey: CommunityRulesService.gameKeyFor(title: 'Carcassonne'),
      language: 'fr',
      title: 'Variante maison',
      body: 'Sans les champs',
    );

    await tester.pumpWidget(
      MaterialApp(
        home: CommunityForumScreen(
          gameKey: rule.gameKey,
          gameTitle: item.title,
          initialKind: ForumKind.rules,
          item: item,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('Ajouter'));
    await tester.pumpAndSettle();
    expect(find.text('Ajoutée'), findsOneWidget);
    expect((await service.pinnedForItem(item.id)).single.id, rule.id);

    await tester.tap(find.text('Ajoutée'));
    await tester.pumpAndSettle();
    expect(await service.pinnedForItem(item.id), isEmpty);
    expect(tester.takeException(), isNull);
  });
}
