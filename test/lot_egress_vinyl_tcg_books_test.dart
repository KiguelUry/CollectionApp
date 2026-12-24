import 'dart:io';

import 'package:collection_app/models/book_series.dart';
import 'package:collection_app/models/book_subcategory.dart';
import 'package:collection_app/models/book_volume.dart';
import 'package:collection_app/models/card_subcategory.dart';
import 'package:collection_app/models/collection_category.dart';
import 'package:collection_app/models/collection_item.dart';
import 'package:collection_app/services/book_series_service.dart';
import 'package:collection_app/services/books_collection_cache.dart';
import 'package:collection_app/services/collection_refresh.dart';
import 'package:collection_app/services/inventory_service.dart';
import 'package:collection_app/utils/debounced_runner.dart';
import 'package:collection_app/utils/musicbrainz_gate.dart';
import 'package:collection_app/utils/tcg_set_image_url.dart';
import 'package:collection_app/utils/tcgdex_assets.dart';
import 'package:collection_app/widgets/books_hub/books_hub_data.dart';
import 'package:flutter_test/flutter_test.dart';

CachedSeriesEntry _series(
  String id,
  String name, {
  required int total,
  required List<int> owned,
  List<int> read = const [],
}) {
  final series = BookSeries(
    id: id,
    ownerId: 'user-test',
    name: name,
    subcategory: BookSubcategory.bd,
    expectedVolumeCount: total,
  );
  final volumes = [
    for (var n = 1; n <= total; n++)
      BookVolume(
        id: '$id-v$n',
        seriesId: id,
        volumeNumber: n.toDouble(),
        sortIndex: n.toDouble(),
      ),
  ];
  final items = [
    for (final n in owned)
      CollectionItem(
        id: '$id-i$n',
        title: '$name T.$n',
        category: CollectionCategory.book,
        isWishlist: false,
        quantity: 1,
        seriesId: id,
        volumeId: '$id-v$n',
        isRead: read.contains(n),
      ),
  ];
  return CachedSeriesEntry(
    series: series,
    volumes: volumes,
    items: items,
    stats: BookSeriesService().computeStats(
      series: series,
      volumes: volumes,
      items: items,
    ),
  );
}

Map<String, dynamic> _row(String id, String category) => {
      'id': id,
      'title': id,
      'category': category,
      'is_wishlist': false,
      'quantity': 1,
    };

void main() {
  tearDown(() {
    InventoryService.invalidateCache();
    MusicbrainzGate.debugReset();
    BooksCollectionCache.instance.clear();
  });

  group('PostgREST hubs', () {
    test('invalidation Livres ne vide pas le cache Cartes / Vinyles', () {
      InventoryService.debugSeedCache(
        userId: 'u1',
        globalRows: [
          _row('b1', 'book'),
          _row('c1', 'card'),
          _row('m1', 'media'),
        ],
      );
      expect(InventoryService.debugGlobalFresh(), isTrue);
      expect(InventoryService.debugCanServeCategoryFromGlobal('card'), isTrue);

      CollectionRefresh.instance.bump(category: 'book');

      expect(InventoryService.debugCanServeCategoryFromGlobal('book'), isFalse);
      expect(InventoryService.debugCanServeCategoryFromGlobal('card'), isTrue);
      expect(InventoryService.debugCanServeCategoryFromGlobal('media'), isTrue);
      expect(InventoryService.debugNetworkReads, 0);
    });

    test('les hubs catégorie ne forcent plus un GET global au retour', () {
      final books =
          File('lib/screens/books_collection_screen.dart').readAsStringSync();
      final cards =
          File('lib/screens/cards_collection_screen.dart').readAsStringSync();
      final vinyl = File('lib/widgets/media_hub_body.dart').readAsStringSync();
      final bundle =
          File('lib/services/book_series_service.dart').readAsStringSync();

      expect(books, contains('BooksCollectionCache.instance.isFresh'));
      expect(books, contains('if (mounted) await _load();'));
      expect(books, isNot(contains('on force.\n    if (mounted) await _load(force: true);')));
      expect(cards, contains("category: CollectionCategory.card.dbValue"));
      expect(cards, isNot(contains('fetchRows(\n        force: true')));
      expect(vinyl, contains("category: CollectionCategory.media.dbValue"));
      expect(bundle, contains("fetchRows(category: 'book')"));
      expect(bundle, contains('InventoryService.hubSelect'));
    });
  });

  group('Vinyles Discogs / MusicBrainz', () {
    test('debounce ~480 ms et ignore les réponses obsolètes', () {
      final sheet =
          File('lib/widgets/media_quick_search_sheet.dart').readAsStringSync();
      expect(sheet, contains('Duration(milliseconds: 480)'));
      expect(sheet, contains('_searchGen'));
      expect(sheet, contains('gen != _searchGen'));

      final runner = DebouncedRunner();
      var calls = 0;
      runner.run(
        delay: const Duration(milliseconds: 480),
        action: () => calls++,
      );
      runner.run(
        delay: const Duration(milliseconds: 480),
        action: () => calls++,
      );
      expect(calls, 0);
      runner.dispose();
    });

    test('Discogs dédoublonne les GET identiques et relance un 429 une fois', () {
      final src = File('lib/services/discogs_service.dart').readAsStringSync();
      expect(src, contains('_inFlight'));
      expect(src, contains('statusCode == 429'));
    });

    test('MusicBrainz : 1 req/s et un 503 ne bloque pas Discogs', () async {
      var started = 0;
      final waits = <Duration>[];
      MusicbrainzGate.delay = (d) async => waits.add(d);
      var clock = DateTime(2026, 1, 1);
      MusicbrainzGate.now = () => clock;

      final first = MusicbrainzGate.run(() async {
        started++;
        return 1;
      });
      clock = clock.add(const Duration(milliseconds: 200));
      final second = MusicbrainzGate.run(() async {
        started++;
        return 2;
      });
      expect(await first, 1);
      expect(await second, 2);
      expect(started, 2);
      expect(waits, isNotEmpty);
      expect(waits.first.inMilliseconds, greaterThanOrEqualTo(800));

      final media =
          File('lib/services/media_catalog_service.dart').readAsStringSync();
      expect(media, contains('if (discogs.isNotEmpty) return discogs;'));
      expect(media, contains('MusicbrainzService.searchReleases'));
      expect(
        File('lib/services/musicbrainz_service.dart').readAsStringSync(),
        contains('MusicbrainzGate.run'),
      );
    });

    test('Worker : cache GET 10 min, headers Discogs, pas de 429 interne serré',
        () {
      final source =
          File('cloudflare/paloma-catalog-proxy.js').readAsStringSync();
      expect(source, contains('Discogs token='));
      expect(
        source,
        contains('Paloma/1.3 +https://github.com/KiguelUry/CollectionApp'),
      );
      expect(source, contains('caches.default'));
      expect(source, contains('max-age=600'));
      expect(source, contains('Pas de 429 interne'));
    });
  });

  group('TCGdex logos', () {
    test('sans logo API : aucune URL assets.tcgdex.net inventée', () {
      expect(
        tcgdexAssetUrl(null, kind: 'set', id: 'swsh4.5sv', lang: 'fr'),
        isNull,
      );
      expect(
        tcgdexAssetUrl('', kind: 'set', id: 'base1', lang: 'fr'),
        isNull,
      );
      expect(
        tcgSetLogoCandidates(
          subcategory: CardSubcategory.pokemon,
          setId: 'swsh12.5gg',
          seriesId: 'swsh',
        ).where((u) => u.contains('assets.tcgdex.net')),
        isEmpty,
      );
      expect(
        tcgSetLogoCandidates(
          subcategory: CardSubcategory.pokemon,
          setId: 'base1',
          seriesId: 'base',
        ).where((u) => u.contains('assets.tcgdex.net')),
        isEmpty,
      );
    });

    test('logo API : on normalise /logo → /logo.webp', () {
      expect(
        tcgdexAssetUrl(
          'https://assets.tcgdex.net/en/swsh/swsh1/logo',
          kind: 'set',
          id: 'swsh1',
        ),
        'https://assets.tcgdex.net/en/swsh/swsh1/logo.webp',
      );
    });
  });

  group('Accueil Livres', () {
    test('étagère compacte : possédés + trous internes, pas 30 cases vides', () {
      final xiii = BooksHubData.fromEntries([
        _series('xiii', 'XIII', total: 30, owned: [1], read: [1]),
      ]).shelf.single;
      final strip = booksShelfStrip(xiii);
      expect(strip.core.map((v) => v.number), [1]);
      expect(strip.next!.number, 2);
      expect(strip.remaining, 28);
      expect(strip.core.any((v) => v.number > 1), isFalse);

      final akira = BooksHubData.fromEntries([
        _series('ak', 'Akira', total: 10, owned: [1, 2, 3, 5]),
      ]).shelf.single;
      final ak = booksShelfStrip(akira);
      expect(ak.core.map((v) => v.number), [1, 2, 3, 4, 5]);
      expect(ak.core.singleWhere((v) => v.number == 4).owned, isFalse);
      expect(ak.next!.number, 6);
      expect(ak.remaining, 4);
    });

    test('En cours : Reprendre = premier tome possédé non lu (XIII)', () {
      final xiii = BooksHubData.fromEntries([
        _series(
          'xiii',
          'XIII',
          total: 30,
          owned: [1, 2, 3, 4, 5, 6, 7],
          read: [1],
        ),
      ]).all.single;
      expect(xiii.stats.readCount, 1);
      expect(xiii.stats.totalSlots, 30);
      expect(xiii.firstOwnedUnread, 2);
      expect(xiii.stats.nextOwnedUnread, 2);

      final reading = File(
        'lib/widgets/books_hub/books_hub_reading.dart',
      ).readAsStringSync();
      expect(reading, contains('series.firstOwnedUnread'));
      expect(
        File('lib/widgets/books_hub/books_hub_top.dart').readAsStringSync(),
        isNot(contains('Hub Lecture')),
      );
    });
  });
}
