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
    'deux maybePop consécutifs sans interaction : Ma collection → Accueil, app ouverte',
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
      expect(find.byKey(const Key('screen-ma-collection')), findsOneWidget);

      // 1er Retour système (maybePop) : Ma collection → Hub.
      final collectionCtx =
          tester.element(find.byKey(const Key('screen-ma-collection')));
      final first = await Navigator.of(collectionCtx).maybePop();
      await tester.pumpAndSettle();
      expect(first, isTrue);
      expect(find.byKey(const Key('screen-hub-jds')), findsOneWidget);
      expect(find.byKey(const Key('screen-ma-collection')), findsNothing);

      // 2e Retour immédiat, sans tap ni scroll entre les deux.
      final hubCtx = tester.element(find.byKey(const Key('screen-hub-jds')));
      final second = await Navigator.of(hubCtx).maybePop();
      await tester.pumpAndSettle();
      expect(second, isTrue);
      expect(find.byKey(const Key('screen-accueil')), findsOneWidget);
      expect(find.byKey(const Key('screen-hub-jds')), findsNothing);

      final homeCtx = tester.element(find.byKey(const Key('screen-accueil')));
      expect(Navigator.of(homeCtx).canPop(), isFalse);
    },
  );

  testWidgets(
    'deux handlePopRoute sans interaction ne vident pas la pile',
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

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('screen-hub-jds')), findsOneWidget);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('screen-accueil')), findsOneWidget);
      expect(find.byKey(const Key('screen-hub-jds')), findsNothing);
    },
  );

  testWidgets(
    'RouteAware : canPop redevient true quand une route est poussée dessus',
    (tester) async {
      final observer = RouteObserver<PageRoute<dynamic>>();
      final navKey = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: navKey,
          navigatorObservers: [observer],
          home: _PopScopeRouteAwareStub(observer: observer),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('route-current'), findsOneWidget);

      navKey.currentState!.push(
        MaterialPageRoute<void>(
          builder: (_) => const Scaffold(
            key: Key('child-route'),
            body: Text('child'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('route-covered', skipOffstage: false), findsOneWidget);
      expect(navKey.currentState!.canPop(), isTrue);

      navKey.currentState!.pop();
      await tester.pumpAndSettle();
      expect(find.text('route-current'), findsOneWidget);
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

/// Miroir du PopScope RouteAware de CategorySelectionScreen.
class _PopScopeRouteAwareStub extends StatefulWidget {
  const _PopScopeRouteAwareStub({required this.observer});

  final RouteObserver<PageRoute<dynamic>> observer;

  @override
  State<_PopScopeRouteAwareStub> createState() =>
      _PopScopeRouteAwareStubState();
}

class _PopScopeRouteAwareStubState extends State<_PopScopeRouteAwareStub>
    with RouteAware {
  bool _isRouteCurrent = true;
  PageRoute<dynamic>? _subscribedRoute;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (route is PageRoute && !identical(route, _subscribedRoute)) {
      if (_subscribedRoute != null) {
        widget.observer.unsubscribe(this);
      }
      _subscribedRoute = route;
      widget.observer.subscribe(this, route);
    }
  }

  @override
  void dispose() {
    widget.observer.unsubscribe(this);
    _subscribedRoute = null;
    super.dispose();
  }

  @override
  void didPushNext() {
    if (mounted) setState(() => _isRouteCurrent = false);
  }

  @override
  void didPopNext() {
    if (mounted) setState(() => _isRouteCurrent = true);
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_isRouteCurrent,
      child: Scaffold(
        key: const Key('popscope-current'),
        body: Text(_isRouteCurrent ? 'route-current' : 'route-covered'),
      ),
    );
  }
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
