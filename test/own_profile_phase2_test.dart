import 'package:collection_app/models/user_profile.dart';
import 'package:collection_app/services/profile_cache_service.dart';
import 'package:collection_app/widgets/profile/own_profile_panel.dart';
import 'package:collection_app/widgets/profile/own_profile_showcase_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> _setSize(WidgetTester tester, Size size) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    const profile = UserProfile(
      id: 'me',
      username: 'Kiki',
      bio: 'Collectionneuse',
      accentColor: '#E91E63',
    );
    OwnProfilePanel.memory = profile;
    ProfileCacheService.instance.profile = profile;
  });

  tearDown(() {
    OwnProfilePanel.memory = null;
    ProfileCacheService.instance.profile = null;
  });

  Future<void> pumpCard(WidgetTester tester, Size size) async {
    await _setSize(tester, size);
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            padding: EdgeInsets.all(16),
            child: OwnProfileShowcaseCard(),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets('carte vitrine ouvre la modale d’édition (mobile)', (
    tester,
  ) async {
    await pumpCard(tester, const Size(360, 800));

    expect(find.text('Kiki'), findsOneWidget);
    expect(find.text('Collectionneuse'), findsOneWidget);
    expect(find.byKey(const Key('own-profile-edit')), findsOneWidget);
    expect(find.text('Pseudo'), findsNothing);
    expect(tester.takeException(), isNull);

    await tester.tap(find.byKey(const Key('own-profile-edit')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('own-profile-editor')), findsOneWidget);
    expect(find.text('Modifier le profil'), findsOneWidget);
    expect(find.text('Pseudo'), findsOneWidget);
    expect(find.text('Bio'), findsOneWidget);
    expect(find.text('Vitrine publique'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('carte vitrine ouvre le dialog d’édition (desktop)', (
    tester,
  ) async {
    await pumpCard(tester, const Size(1440, 900));

    expect(find.text('Kiki'), findsOneWidget);
    expect(find.text('Ajouter une bio'), findsNothing);
    expect(tester.takeException(), isNull);

    await tester.tap(find.byKey(const Key('own-profile-edit')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('own-profile-editor')), findsOneWidget);
    expect(find.text('Pseudo'), findsOneWidget);
    expect(find.text('Accord des salutations'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
