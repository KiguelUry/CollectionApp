import 'package:collection_app/navigation/app_navigation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Accueil → Hub JdS → Ma collection → pop → pop doit revenir à l'Accueil
/// sans vider la pile (Back système / AppBar).
void main() {
  testWidgets(
    'Accueil → Jeux de société → Ma collection → pop → pop revient Accueil',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          initialRoute: AppNavigation.collectionsRoute,
          routes: {
            AppNavigation.collectionsRoute: (_) => const _AccueilStub(),
          },
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('screen-accueil')), findsOneWidget);

      await tester.tap(find.text('Ouvrir Jeux de société'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('screen-hub-jds')), findsOneWidget);

      await tester.tap(find.text('Ma collection'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('screen-ma-collection')), findsOneWidget);

      // Back depuis Ma collection → Hub.
      final collectionCtx =
          tester.element(find.byKey(const Key('screen-ma-collection')));
      expect(Navigator.of(collectionCtx).canPop(), isTrue);
      Navigator.of(collectionCtx).pop();
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('screen-hub-jds')), findsOneWidget);
      expect(find.byKey(const Key('screen-ma-collection')), findsNothing);

      // Back depuis Hub → Accueil.
      final hubCtx = tester.element(find.byKey(const Key('screen-hub-jds')));
      expect(Navigator.of(hubCtx).canPop(), isTrue);
      Navigator.of(hubCtx).pop();
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('screen-accueil')), findsOneWidget);
      expect(find.byKey(const Key('screen-hub-jds')), findsNothing);

      final homeCtx = tester.element(find.byKey(const Key('screen-accueil')));
      expect(Navigator.of(homeCtx).canPop(), isFalse);
    },
  );

  testWidgets(
    'openCollections popUntil conserve /categories (pas de wipe total)',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          initialRoute: AppNavigation.collectionsRoute,
          routes: {
            AppNavigation.collectionsRoute: (_) => const _AccueilStub(),
          },
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Ouvrir Jeux de société'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ma collection'));
      await tester.pumpAndSettle();

      final deepCtx =
          tester.element(find.byKey(const Key('screen-ma-collection')));
      AppNavigation.openCollections(deepCtx);
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('screen-accueil')), findsOneWidget);
      expect(find.byKey(const Key('screen-ma-collection')), findsNothing);
      expect(find.byKey(const Key('screen-hub-jds')), findsNothing);

      final homeCtx = tester.element(find.byKey(const Key('screen-accueil')));
      expect(Navigator.of(homeCtx).canPop(), isFalse);
    },
  );
}

class _AccueilStub extends StatelessWidget {
  const _AccueilStub();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      key: const Key('screen-accueil'),
      body: Center(
        child: FilledButton(
          onPressed: () {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const _HubStub()),
            );
          },
          child: const Text('Ouvrir Jeux de société'),
        ),
      ),
    );
  }
}

class _HubStub extends StatelessWidget {
  const _HubStub();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      key: const Key('screen-hub-jds'),
      appBar: AppBar(
        title: const Text('Jeux de société'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.maybePop(context),
        ),
      ),
      body: Center(
        child: FilledButton(
          onPressed: () {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const _CollectionStub()),
            );
          },
          child: const Text('Ma collection'),
        ),
      ),
    );
  }
}

class _CollectionStub extends StatelessWidget {
  const _CollectionStub();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      key: const Key('screen-ma-collection'),
      appBar: AppBar(
        title: const Text('Tous les jeux'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.maybePop(context),
        ),
      ),
      body: const SizedBox.shrink(),
    );
  }
}
