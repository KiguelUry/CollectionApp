import 'dart:convert';

import 'package:collection_app/services/vinyl_wall_service.dart';
import 'package:collection_app/widgets/vinyl_wall/vinyl_wall_home.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _user = 'user-wall';

Map<String, dynamic> _row(
  String id, {
  String format = 'vinyl',
  bool wishlist = false,
}) {
  return {
    'id': id,
    'title': 'Album $id',
    'category': 'media',
    'is_wishlist': wishlist,
    'metadata': {'format': format, 'artist': 'Artiste $id'},
  };
}

VinylWallSnapshot _snapshot([List<Map<String, dynamic>>? rows]) {
  return VinylWallSnapshot.fromRows(
    rows ?? [_row('a'), _row('b'), _row('c'), _row('d')],
    _user,
  )!;
}

VinylHook _hook(
  String id,
  String item, {
  double x = 0,
  double y = 0,
  VinylHookSize size = VinylHookSize.medium,
}) {
  return VinylHook(id: id, itemId: item, x: x, y: y, size: size);
}

Future<void> _seed(List<VinylHook> hooks, {String user = _user}) async {
  SharedPreferences.setMockInitialValues({
    VinylWallService.prefsKey(user):
        jsonEncode([for (final h in hooks) h.toJson()]),
  });
}

Future<List<Map<String, dynamic>>> _stored({String user = _user}) async {
  final prefs = await SharedPreferences.getInstance();
  final raw = prefs.getString(VinylWallService.prefsKey(user));
  if (raw == null) return [];
  return [
    for (final e in jsonDecode(raw) as List) Map<String, dynamic>.from(e as Map),
  ];
}

Future<void> _pumpHome(
  WidgetTester tester, {
  required Size size,
  VinylWallSnapshot? data,
  void Function(String id)? onOpen,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    MaterialApp(
      theme: ThemeData.dark(),
      home: Scaffold(
        body: VinylWallHome(
          data: data ?? _snapshot(),
          onOpenItem: (item) => onOpen?.call(item.id),
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 16),
          header: const SizedBox(
            height: 220,
            child: Center(child: Text('disques')),
          ),
          children: const [
            SizedBox(height: 120, child: Text('reste de la page')),
          ],
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  expect(tester.takeException(), isNull);
}

void _expectInside(WidgetTester tester, Finder finder) {
  final size = tester.view.physicalSize / tester.view.devicePixelRatio;
  final rect = tester.getRect(finder);
  expect(rect.left, greaterThanOrEqualTo(-0.5), reason: '$rect');
  expect(rect.top, greaterThanOrEqualTo(-0.5), reason: '$rect');
  expect(rect.right, lessThanOrEqualTo(size.width + 0.5), reason: '$rect');
  expect(rect.bottom, lessThanOrEqualTo(size.height + 0.5), reason: '$rect');
}

Finder _hookFinder(String id) => find.byKey(ValueKey('vinyl-hook-$id'));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('VinylWallService', () {
    test('round-trip JSON : champs conservés, valeurs bornées', () {
      const hook = VinylHook(
        id: 'h1',
        itemId: 'a',
        x: 0.25,
        y: 0.8,
        size: VinylHookSize.large,
        tilt: -3,
      );
      final back = VinylHook.fromJson(
        jsonDecode(jsonEncode(hook.toJson())),
      )!;
      expect(back.id, 'h1');
      expect(back.itemId, 'a');
      expect(back.x, 0.25);
      expect(back.y, 0.8);
      expect(back.size, VinylHookSize.large);
      expect(back.tilt, -3);

      final wild = VinylHook.fromJson({
        'id': 'h2',
        'item': 'b',
        'x': 4,
        'y': -2,
        'size': 'huge',
        'tilt': 40,
      })!;
      expect(wild.x, 1);
      expect(wild.y, 0);
      expect(wild.size, VinylHookSize.medium);
      expect(wild.tilt, VinylHook.maxTilt);
      expect(VinylHook.fromJson({'id': 'x'}), isNull);
      expect(VinylHook.fromJson('nope'), isNull);
    });

    test('persistance : une clé par compte, écriture puis lecture', () async {
      const service = VinylWallService();
      await service.save(_user, [_hook('h1', 'a', x: 0.4, y: 0.2)]);
      await service.save('autre', [_hook('h9', 'z')]);

      final mine = await service.load(_user);
      expect(mine, hasLength(1));
      expect(mine.single.itemId, 'a');
      expect(mine.single.x, 0.4);
      expect((await service.load('autre')).single.id, 'h9');
      expect(await service.load('inconnu'), isEmpty);

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(VinylWallService.prefsKey(_user)), isNotNull);
    });

    test('chargement : JSON abîmé ignoré sans planter', () async {
      SharedPreferences.setMockInitialValues({
        VinylWallService.prefsKey(_user): '{pas du json',
      });
      expect(await const VinylWallService().load(_user), isEmpty);

      SharedPreferences.setMockInitialValues({
        VinylWallService.prefsKey(_user): jsonEncode([
          {'id': 'ok', 'item': 'a', 'x': 0.1, 'y': 0.1},
          {'broken': true},
        ]),
      });
      final loaded = await const VinylWallService().load(_user);
      expect(loaded.map((h) => h.id), ['ok']);
    });

    test('nettoyage : objet disparu retiré, inventaire vide intouché', () {
      final hooks = [_hook('h1', 'a'), _hook('h2', 'gone'), _hook('h3', 'b')];
      final pruned = VinylWallService.prune(hooks, {'a', 'b', 'c'});
      expect(pruned.map((h) => h.id), ['h1', 'h3']);

      final kept = VinylWallService.prune(hooks, {'a', 'b', 'gone'});
      expect(identical(kept, hooks), isTrue);

      final empty = VinylWallService.prune(hooks, {});
      expect(identical(empty, hooks), isTrue);
    });

    test('géométrie : positions relatives, clamp, aller-retour', () {
      const wall = Size(800, 600);
      final box = VinylWallGeometry.boxFor(VinylHookSize.medium.sleeve);

      final inside = VinylWallGeometry.resolve(0, 0, wall, box);
      expect(inside, Offset.zero);

      final far = VinylWallGeometry.resolve(1, 1, wall, box);
      expect(far.dx + box.width, closeTo(wall.width, 0.01));
      expect(far.dy + box.height, closeTo(wall.height, 0.01));

      // Fractions hors bornes ou mur plus petit que le cadre.
      final clamped = VinylWallGeometry.resolve(1.8, -3, wall, box);
      expect(clamped.dx, closeTo(far.dx, 0.01));
      expect(clamped.dy, 0);
      final tiny = VinylWallGeometry.resolve(1, 1, const Size(40, 40), box);
      expect(tiny, Offset.zero);

      final at = VinylWallGeometry.normalize(const Offset(120, 90), wall, box);
      final back = VinylWallGeometry.resolve(at.x, at.y, wall, box);
      expect(back.dx, closeTo(120, 0.01));
      expect(back.dy, closeTo(90, 0.01));

      final overflow = VinylWallGeometry.normalize(
        const Offset(9000, 9000),
        wall,
        box,
      );
      expect(overflow.x, 1);
      expect(overflow.y, 1);
    });

    test('géométrie : une place libre sur un mur vide reste dans le mur', () {
      const wall = Size(500, 400);
      final box = VinylWallGeometry.boxFor(VinylHookSize.large.sleeve);
      final spot = VinylWallGeometry.freeSpot(wall, box, const []);
      expect(spot.dx, greaterThanOrEqualTo(0));
      expect(spot.dy, greaterThanOrEqualTo(0));
      expect(spot.dx + box.width, lessThanOrEqualTo(wall.width + 0.01));
      expect(spot.dy + box.height, lessThanOrEqualTo(wall.height + 0.01));
    });

    test('instantané : vinyles possédés seulement, sans compte inactif', () {
      final snap = _snapshot([
        _row('a'),
        _row('cd', format: 'cd'),
        _row('wish', wishlist: true),
        _row('b'),
      ]);
      expect(snap.vinyls.map((i) => i.id), ['a', 'b']);
      expect(snap.owned.containsKey('cd'), isTrue);
      expect(snap.owned.containsKey('wish'), isFalse);
      expect(VinylWallSnapshot.fromRows([_row('a')], null), isNull);
    });
  });

  group('VinylWallHome', () {
    testWidgets('sans inventaire réussi, aucun mur', (tester) async {
      await _seed([_hook('h1', 'a')]);
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: VinylWallHome(
              data: null,
              onOpenItem: _noop,
              padding: EdgeInsets.zero,
              header: Text('disques'),
              children: [Text('reste de la page')],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Accrocher un vinyle'), findsNothing);
      expect(_hookFinder('h1'), findsNothing);
      expect(find.text('disques'), findsOneWidget);
    });

    testWidgets('mur vide : invitation à accrocher le premier vinyle',
        (tester) async {
      await _pumpHome(tester, size: const Size(1440, 900));
      expect(find.byKey(const ValueKey('vinyl-wall-empty')), findsOneWidget);
      expect(find.text('Accrocher un vinyle'), findsOneWidget);
      expect(find.text('disques'), findsOneWidget);
    });

    for (final size in const [
      Size(360, 800),
      Size(1440, 900),
      Size(2100, 1200),
    ]) {
      testWidgets('pas de débordement à ${size.width.toInt()}x'
          '${size.height.toInt()}', (tester) async {
        await _seed([
          _hook('h1', 'a', x: 1, y: 1, size: VinylHookSize.large),
          _hook('h2', 'b', x: 0, y: 0),
          _hook('h3', 'c', x: 0.5, y: 0.5, size: VinylHookSize.small),
        ]);
        await _pumpHome(tester, size: size);

        expect(_hookFinder('h1'), findsOneWidget);
        expect(_hookFinder('h2'), findsOneWidget);
        expect(find.text('disques'), findsOneWidget);
        expect(find.text('reste de la page'), findsOneWidget);
        if (size.width >= VinylWallHome.wideBreakpoint) {
          _expectInside(tester, _hookFinder('h1'));
          _expectInside(tester, _hookFinder('h2'));
          _expectInside(tester, _hookFinder('h3'));
        } else {
          final first = tester.getRect(_hookFinder('h1'));
          expect(first.left, greaterThanOrEqualTo(-0.5));
          expect(first.right, lessThanOrEqualTo(size.width + 0.5));
        }

        if (size.width >= VinylWallHome.wideBreakpoint) {
          await tester.tap(find.text('Arranger'));
          await tester.pumpAndSettle();
          expect(find.text('Terminer'), findsOneWidget);
          _expectInside(tester, _hookFinder('h1'));
          await tester.tap(_hookFinder('h1'));
          await tester.pumpAndSettle();
          expect(
            find.byKey(const ValueKey('vinyl-hook-actions')),
            findsOneWidget,
          );
          _expectInside(
            tester,
            find.byKey(const ValueKey('vinyl-hook-actions')),
          );
        } else {
          expect(find.text('Mon mur'), findsOneWidget);
          expect(find.text('Arranger'), findsNothing);
        }
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('redimensionner garde les cadres dans l’écran', (tester) async {
      await _seed([
        _hook('h1', 'a', x: 1, y: 1, size: VinylHookSize.large),
        _hook('h2', 'b', x: 0, y: 1),
      ]);
      await _pumpHome(tester, size: const Size(2100, 1200));
      _expectInside(tester, _hookFinder('h1'));

      tester.view.physicalSize = const Size(1440, 900);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      _expectInside(tester, _hookFinder('h1'));
      _expectInside(tester, _hookFinder('h2'));

      tester.view.physicalSize = const Size(360, 800);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Mon mur'), findsOneWidget);
      final mobile = tester.getRect(_hookFinder('h1'));
      expect(mobile.left, greaterThanOrEqualTo(-0.5));
      expect(mobile.right, lessThanOrEqualTo(360.5));
    });

    testWidgets('un clic hors Arranger ouvre l’album', (tester) async {
      await _seed([_hook('h1', 'a', x: 0.02, y: 0.1)]);
      String? opened;
      await _pumpHome(
        tester,
        size: const Size(1440, 900),
        onOpen: (id) => opened = id,
      );

      await tester.tap(_hookFinder('h1'));
      await tester.pumpAndSettle();
      expect(opened, 'a');
    });

    testWidgets('glisser en Arranger déplace le cadre et le persiste',
        (tester) async {
      await _seed([_hook('h1', 'a', x: 0.05, y: 0.15)]);
      await _pumpHome(tester, size: const Size(1440, 900));

      await tester.tap(find.text('Arranger'));
      await tester.pumpAndSettle();

      final before = tester.getRect(_hookFinder('h1'));
      await tester.timedDrag(
        _hookFinder('h1'),
        const Offset(180, 140),
        const Duration(milliseconds: 400),
      );
      await tester.pumpAndSettle();

      final after = tester.getRect(_hookFinder('h1'));
      expect(after.left, greaterThan(before.left + 80));
      expect(after.top, greaterThan(before.top + 60));

      final stored = await _stored();
      expect(stored, hasLength(1));
      expect(stored.single['x'], isNot(closeTo(0.05, 0.01)));
      expect(stored.single['y'], isNot(closeTo(0.15, 0.01)));
      expect(stored.single['x'], inInclusiveRange(0, 1));
      expect(stored.single['y'], inInclusiveRange(0, 1));
    });

    testWidgets('nettoie un crochet dont l’album a disparu, pas un échec',
        (tester) async {
      await _seed([_hook('keep', 'a'), _hook('gone', 'deleted')]);
      await _pumpHome(tester, size: const Size(1440, 900));

      expect(_hookFinder('keep'), findsOneWidget);
      expect(_hookFinder('gone'), findsNothing);
      final stored = await _stored();
      expect(stored.map((e) => e['id']), ['keep']);

      // Échec de lecture : pas d'inventaire, rien n'est effacé.
      await _seed([_hook('keep', 'a'), _hook('gone', 'deleted')]);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(),
          home: const Scaffold(
            body: VinylWallHome(
              data: null,
              onOpenItem: _noop,
              padding: EdgeInsets.zero,
              header: Text('disques'),
              children: [],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final untouched = await _stored();
      expect(untouched.map((e) => e['id']), ['keep', 'gone']);
    });

    testWidgets('inventaire vide réussi ne vide pas le mur enregistré',
        (tester) async {
      await _seed([_hook('h1', 'a')]);
      await _pumpHome(
        tester,
        size: const Size(1440, 900),
        data: _snapshot(const []),
      );
      expect(_hookFinder('h1'), findsNothing);
      final stored = await _stored();
      expect(stored.map((e) => e['id']), ['h1']);
    });

    testWidgets('mobile : ajouter, ouvrir, décrocher sans glisser',
        (tester) async {
      await _pumpHome(tester, size: const Size(360, 800));
      expect(find.text('Mon mur'), findsOneWidget);
      expect(find.byKey(const ValueKey('vinyl-wall-empty')), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('vinyl-wall-empty')));
      await tester.pumpAndSettle();
      expect(find.text('Quel vinyle accrocher ?'), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'album b');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('vinyl-pick-b')));
      await tester.pumpAndSettle();

      expect(_hookFinder('h1'), findsNothing);
      expect(find.byKey(const ValueKey('vinyl-hook-actions')), findsNothing);
      final hung = find.byWidgetPredicate(
        (w) =>
            w.key is ValueKey<String> &&
            (w.key! as ValueKey<String>).value.startsWith('vinyl-hook-'),
      );
      expect(hung, findsOneWidget);

      String? opened;
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(),
          home: Scaffold(
            body: VinylWallHome(
              data: _snapshot(),
              onOpenItem: (item) => opened = item.id,
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 16),
              header: const SizedBox(height: 220, child: Text('disques')),
              children: const [Text('reste de la page')],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(hung);
      await tester.pumpAndSettle();
      expect(opened, 'b');

      await tester.tap(find.byTooltip('Options du crochet'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Décrocher'));
      await tester.pumpAndSettle();
      expect(find.text('Vinyle décroché (il reste dans votre collection).'),
          findsOneWidget);
      expect(await _stored(), isEmpty);
      expect(tester.takeException(), isNull);
    });
  });
}

void _noop(dynamic _) {}
