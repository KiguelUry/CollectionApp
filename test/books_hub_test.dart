import 'package:collection_app/models/book_series.dart';
import 'package:collection_app/models/book_subcategory.dart';
import 'package:collection_app/models/book_volume.dart';
import 'package:collection_app/models/collection_category.dart';
import 'package:collection_app/models/collection_item.dart';
import 'package:collection_app/screens/books_collection_screen.dart';
import 'package:collection_app/services/book_series_service.dart';
import 'package:collection_app/services/books_collection_cache.dart';
import 'package:collection_app/widgets/books_hub/books_hub_bookshelf.dart';
import 'package:collection_app/widgets/books_hub/books_hub_data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const _owner = 'user-test';

CachedSeriesEntry _series(
  String id,
  String name, {
  required int total,
  required List<int> owned,
  List<int> read = const [],
  List<int> wished = const [],
  Map<int, DateTime> releases = const {},
  BookSubcategory subcategory = BookSubcategory.manga,
  Map<String, dynamic> metadata = const {},
  bool wishlistSeries = false,
  DateTime? added,
  double? rating,
}) {
  final series = BookSeries(
    id: id,
    ownerId: _owner,
    name: name,
    subcategory: subcategory,
    expectedVolumeCount: total,
    wishlistEntireSeries: wishlistSeries,
    metadata: metadata,
    userRating: rating,
    updatedAt: DateTime(2026, 6, 1),
  );
  final volumes = [
    for (var n = 1; n <= total; n++)
      BookVolume(
        id: '$id-v$n',
        seriesId: id,
        volumeNumber: n.toDouble(),
        sortIndex: n.toDouble(),
        metadata: {
          if (releases[n] != null)
            'published_date': releases[n]!.toIso8601String(),
        },
      ),
  ];
  final items = [
    for (final n in [...owned, ...wished])
      CollectionItem(
        id: '$id-i$n',
        title: '$name T.$n',
        category: CollectionCategory.book,
        isWishlist: wished.contains(n),
        quantity: 1,
        seriesId: id,
        volumeId: '$id-v$n',
        isRead: read.contains(n),
        createdAt: added,
      ),
  ];
  final stats = BookSeriesService().computeStats(
    series: series,
    volumes: volumes,
    items: items,
  );
  return CachedSeriesEntry(
    series: series,
    volumes: volumes,
    items: items,
    stats: stats,
  );
}

/// Collection type : trous, lecture en cours, pile, one-shot, suivie sans tome.
List<CachedSeriesEntry> _sample() {
  final soon = DateTime.now().add(const Duration(days: 40));
  return [
    _series(
      'ak',
      'Akira',
      total: 10,
      owned: [1, 2, 3, 5],
      read: [1, 2],
      wished: [4],
      added: DateTime(2026, 3, 1),
      metadata: const {'author': 'Katsuhiro Otomo'},
    ),
    _series(
      'dys',
      'Dungeon Meshi',
      total: 14,
      owned: [1, 2, 3, 4, 5],
      read: [1, 2, 3],
      added: DateTime(2026, 2, 1),
    ),
    _series(
      'naus',
      'Nausicaä',
      total: 7,
      owned: [1, 2, 3, 4, 5, 6, 7],
      read: [1, 2, 3, 4, 5, 6, 7],
      added: DateTime(2026, 1, 1),
    ),
    _series('pln', 'Planètes', total: 4, owned: [1, 2]),
    _series(
      'op',
      'One Piece',
      total: 112,
      owned: [for (var n = 1; n <= 108; n++) n],
      read: [for (var n = 1; n <= 100; n++) n],
      releases: {110: soon},
    ),
    _series(
      'dar',
      'Darius',
      total: 1,
      owned: [1],
      subcategory: BookSubcategory.novel,
      metadata: const {'is_standalone': true, 'author': 'Ursula Le Guin'},
      added: DateTime(2026, 4, 2),
    ),
    _series(
      'berserk',
      'Berserk',
      total: 41,
      owned: const [],
      wishlistSeries: true,
    ),
  ];
}

Future<List<String>> _pump(
  WidgetTester tester, {
  required Size size,
  List<CachedSeriesEntry>? entries,
  double textScale = 1,
  bool disableAnimations = true,
}) async {
  tester.view.physicalSize = size * 2;
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  final opened = <String>[];
  await tester.pumpWidget(
    MaterialApp(
      theme: ThemeData(brightness: Brightness.dark),
      home: MediaQuery(
        data: MediaQueryData(
          size: size,
          textScaler: TextScaler.linear(textScale),
          disableAnimations: disableAnimations,
        ),
        child: BooksCollectionScreen(
          debugEntries: entries ?? _sample(),
          debugOnOpen: opened.add,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return opened;
}

void main() {
  group('BooksHubData', () {
    test('étagère : un emplacement par tome, trous et wishlist compris', () {
      final data = BooksHubData.fromEntries(_sample());

      expect(data.shelf.map((s) => s.title), contains('Akira'));
      expect(data.oneShots.map((s) => s.title), ['Darius']);
      expect(data.followedWithoutVolume, 1);

      final akira = data.all.firstWhere((s) => s.id == 'ak');
      expect(akira.volumes, hasLength(10));
      expect(akira.volume(4)!.slot, BooksHubSlot.wishlist);
      expect(akira.volume(6)!.slot, BooksHubSlot.missing);
      expect(akira.volume(1)!.owned, isTrue);
      expect(akira.volume(1)!.read, isTrue);
      expect(akira.volume(3)!.read, isFalse);
      expect(akira.nextToFind!.number, 4);
      expect(akira.nextToFindIsGap, isTrue);

      final onePiece = data.all.firstWhere((s) => s.id == 'op');
      expect(onePiece.volume(110)!.slot, BooksHubSlot.upcoming);
      expect(onePiece.nextToFind!.number, 109);

      final complete = data.all.firstWhere((s) => s.id == 'naus');
      expect(complete.nextToFind, isNull);
    });

    test('lecture, pile, trous, ajouts récents, sorties', () {
      final data = BooksHubData.fromEntries(_sample());

      // Séries entamées, le marque-page sur le premier tome possédé non lu.
      expect(data.reading.map((s) => s.id), ['ak', 'dys', 'op']);
      expect(data.reading.first.stats.nextOwnedUnread, 3);
      // La pile met d'abord les séries jamais commencées.
      expect(data.pile.map((s) => s.id).take(3), ['pln', 'dar', 'ak']);
      expect(data.unreadCount, 2 + 2 + 2 + 8 + 1);

      expect(data.toFind.map((s) => s.id), ['ak', 'dys', 'op', 'pln']);
      expect(data.gapCount, 1);
      expect(data.completeCount, 1);
      expect(data.seriesCount, 5);
      expect(data.ownedVolumes, 4 + 5 + 7 + 2 + 108 + 1);

      expect(data.recent.first.item.id, 'dar-i1');
      expect(data.upcoming.single.volume.number, 110);
    });

    test('recherche par titre et par auteur', () {
      final data = BooksHubData.fromEntries(_sample());
      expect(data.search('dungeon').single.id, 'dys');
      expect(data.search('otomo').single.id, 'ak');
      expect(data.search('  '), isEmpty);
      expect(data.search('inconnu'), isEmpty);
    });

    test('fenêtre de tomes autour du prochain à trouver', () {
      expect(
        booksShelfWindow(total: 7, capacity: 9, focus: 3),
        (start: 1, end: 7),
      );
      expect(
        booksShelfWindow(total: 112, capacity: 9, focus: 109),
        (start: 104, end: 112),
      );
      expect(
        booksShelfWindow(total: 112, capacity: 9, focus: 1),
        (start: 1, end: 9),
      );
    });
  });

  group('Accueil Livres', () {
    for (final size in const [Size(360, 800), Size(1440, 900)]) {
      testWidgets('sans débordement à ${size.width.toInt()} px', (tester) async {
        await _pump(tester, size: size);
        expect(tester.takeException(), isNull);

        expect(find.byKey(const ValueKey('books_hub_scroll')), findsOneWidget);
        expect(find.byKey(const ValueKey('books_hub_stats')), findsOneWidget);
        expect(find.byKey(const ValueKey('books_stat_tomes')), findsOneWidget);
        expect(find.text('127'), findsOneWidget); // tomes possédés
        expect(find.byKey(const ValueKey('books_hub_reading')), findsOneWidget);
        expect(find.byKey(const ValueKey('books_hub_pile')), findsOneWidget);
        expect(find.byKey(const ValueKey('books_hub_bookshelf')), findsOneWidget);
        expect(find.text('Reprendre au tome 3'), findsOneWidget);
        expect(find.byKey(const ValueKey('books_shelf_ak')), findsOneWidget);

        final scroll = find.byKey(const ValueKey('books_hub_scroll'));
        for (final key in const [
          'books_hub_to_find',
          'books_find_ak',
          'books_hub_recent',
          'books_hub_upcoming',
        ]) {
          await tester.scrollUntilVisible(
            find.byKey(ValueKey(key)),
            250,
            scrollable: find
                .descendant(of: scroll, matching: find.byType(Scrollable))
                .first,
          );
          expect(tester.takeException(), isNull, reason: key);
        }
        expect(find.textContaining('Trou dans la série'), findsOneWidget);
      });
    }

    testWidgets('grands caractères sur téléphone : toujours sans débordement',
        (tester) async {
      await _pump(tester, size: const Size(360, 800), textScale: 1.6);
      expect(tester.takeException(), isNull);
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('books_hub_recent')),
        250,
        scrollable: find
            .descendant(
              of: find.byKey(const ValueKey('books_hub_scroll')),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('chaque destination existante reste joignable',
        (tester) async {
      final opened = await _pump(tester, size: const Size(1440, 900));
      for (final name in const [
        'collection',
        'wishlist',
        'readingPile',
        'holes',
        'discover',
        'lists',
        'history',
      ]) {
        final tile = find.byKey(ValueKey('books_dest_$name'));
        expect(tile, findsOneWidget, reason: name);
        await tester.tap(tile);
        await tester.pump();
      }
      expect(find.byKey(const ValueKey('books_dest_readingHub')), findsNothing);
      expect(find.text('Hub Lecture'), findsNothing);
      expect(opened, [
        'collection',
        'wishlist',
        'readingPile',
        'holes',
        'discover',
        'lists',
        'history',
      ]);

      await tester.tap(find.byKey(const ValueKey('books_hub_scan')));
      await tester.tap(find.byKey(const ValueKey('books_mark_read_ak')));
      final shelf = find.byKey(const ValueKey('books_shelf_ak'));
      await tester.scrollUntilVisible(
        shelf,
        250,
        scrollable: find
            .descendant(
              of: find.byKey(const ValueKey('books_hub_scroll')),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.pumpAndSettle();
      await tester.tap(shelf);
      await tester.pump();
      expect(opened, containsAll(['scan', 'series:ak', 'read:ak:3']));
    });

    testWidgets('les vides de l’étagère ouvrent la série', (tester) async {
      final opened = await _pump(tester, size: const Size(360, 800));
      final gap = find.byKey(const ValueKey('books_gap_ak_4'));
      await tester.scrollUntilVisible(
        gap,
        250,
        scrollable: find
            .descendant(
              of: find.byKey(const ValueKey('books_hub_scroll')),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.pumpAndSettle();
      await tester.tap(gap);
      expect(opened, ['series:ak']);
    });

    testWidgets('série longue : le prochain tome reste visible',
        (tester) async {
      await _pump(tester, size: const Size(360, 800));
      await tester.ensureVisible(find.byKey(const ValueKey('books_shelf_op')));
      // Tome 109 à trouver dans une série de 112 : la rangée est fenêtrée.
      expect(find.byKey(const ValueKey('books_next_op')), findsOneWidget);
      expect(find.byKey(const ValueKey('books_gap_op_109')), findsNothing);
      expect(find.byKey(const ValueKey('books_gap_op_1')), findsNothing);
      expect(find.byKey(const ValueKey('books_before_op')), findsOneWidget);
      expect(find.byKey(const ValueKey('books_rest_op')), findsOneWidget);
    });

    testWidgets('recherche locale puis relais vers le catalogue',
        (tester) async {
      final opened = await _pump(tester, size: const Size(360, 800));
      await tester.enterText(
        find.byKey(const ValueKey('books_hub_search')),
        'otomo',
      );
      await tester.pump();
      expect(find.byKey(const ValueKey('books_search_hit_ak')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('books_search_hit_ak')));

      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pump();
      expect(opened, ['series:ak', 'search:otomo']);
    });

    testWidgets('nouvel arrivant : état vide qui propose d’ajouter',
        (tester) async {
      final opened = await _pump(
        tester,
        size: const Size(360, 800),
        entries: const [],
      );
      expect(tester.takeException(), isNull);
      expect(find.byKey(const ValueKey('books_hub_empty')), findsOneWidget);
      expect(find.byKey(const ValueKey('books_hub_stats')), findsNothing);
      expect(
        find.byKey(const ValueKey('books_dest_collection')),
        findsOneWidget,
      );
      await tester.ensureVisible(
        find.byKey(const ValueKey('books_empty_search')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('books_empty_search')));
      expect(opened, ['search:']);
    });

    testWidgets('animations réduites : la page reste stable', (tester) async {
      await _pump(
        tester,
        size: const Size(1440, 900),
        disableAnimations: false,
      );
      expect(tester.takeException(), isNull);
      expect(find.text('Mon étagère'), findsOneWidget);
    });
  });
}
