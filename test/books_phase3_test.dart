import 'dart:typed_data';

import 'package:collection_app/models/book_subcategory.dart';
import 'package:collection_app/models/book_volume.dart';
import 'package:collection_app/models/collection_category.dart';
import 'package:collection_app/models/collection_item.dart';
import 'package:collection_app/models/friend_choice.dart';
import 'package:collection_app/services/cover_proxy_queue.dart';
import 'package:collection_app/utils/book_collection_visibility.dart';
import 'package:collection_app/utils/book_friend_ownership.dart';
import 'package:collection_app/utils/book_series_loan.dart';
import 'package:collection_app/utils/friend_catalog_match.dart';
import 'package:collection_app/widgets/loan_item_dialog.dart';
import 'package:flutter_test/flutter_test.dart';

CollectionItem _book(
  String id,
  String title, {
  bool wishlist = false,
  Map<String, dynamic>? metadata,
}) {
  return CollectionItem(
    id: id,
    title: title,
    category: CollectionCategory.book,
    isWishlist: wishlist,
    metadata: metadata,
  );
}

BookVolumeSlot _slot(int n, {CollectionItem? item}) {
  return BookVolumeSlot(
    volume: BookVolume(
      id: 'v$n',
      seriesId: 's1',
      volumeNumber: n.toDouble(),
      sortIndex: n.toDouble(),
    ),
    item: item,
    status: item == null
        ? BookVolumeStatus.missing
        : (item.isWishlist ? BookVolumeStatus.wishlist : BookVolumeStatus.owned),
  );
}

class _FakeLoanWriter implements BookLoanWriter {
  final lent = <String>[];
  final returned = <String>[];

  @override
  Future<void> lendToFriend({
    required String itemId,
    required String profileId,
    required String displayName,
  }) async {
    lent.add('$itemId:$displayName');
  }

  @override
  Future<void> lendToExternal({
    required String itemId,
    required String name,
  }) async {
    lent.add('$itemId:$name');
  }

  @override
  Future<void> returnItem(String itemId) async {
    returned.add(itemId);
  }
}

void main() {
  group('Collection livres : séries à 0 tome', () {
    test('par défaut, seules les séries possédées restent visibles', () {
      expect(
        bookSeriesMatchesCollectionFilter(
          ownedCount: 2,
          subcategory: BookSubcategory.manga,
          discoverOnly: false,
        ),
        isTrue,
      );
      expect(
        bookSeriesMatchesCollectionFilter(
          ownedCount: 0,
          subcategory: BookSubcategory.manga,
          discoverOnly: false,
        ),
        isFalse,
      );
    });

    test('une série à 0 tome reste hors Collection et visible en suivi', () {
      expect(bookSeriesIsOwned(ownedCount: 0), isFalse);
      expect(bookSeriesIsDiscoverOnly(ownedCount: 0), isTrue);
      expect(
        bookSeriesMatchesCollectionFilter(
          ownedCount: 0,
          subcategory: BookSubcategory.bd,
          discoverOnly: false,
        ),
        isFalse,
      );
      expect(bookSeriesIsOwned(ownedCount: 1), isTrue);
    });

    test('le libellé de carte accorde le singulier 1 tome', () {
      expect(bookSeriesVolumeCountLabel(1), '1 tome');
      expect(bookSeriesVolumeCountLabel(0), '0 tomes');
      expect(bookSeriesVolumeCountLabel(4), '4 tomes');
    });

    test('les puces de sous-catégorie suivent le mode et les compteurs', () {
      final entries = [
        (ownedCount: 3, subcategory: BookSubcategory.manga),
        (ownedCount: 0, subcategory: BookSubcategory.manga),
        (ownedCount: 1, subcategory: BookSubcategory.novel),
        (ownedCount: 0, subcategory: BookSubcategory.bd),
      ];
      final owned = bookSubcategoryCounts(
        entries: entries,
        discoverOnly: false,
      );
      expect(owned[null], 2);
      expect(owned[BookSubcategory.manga], 1);
      expect(owned[BookSubcategory.novel], 1);
      expect(owned[BookSubcategory.bd], 0);

      expect(countDiscoverSeries(entries.map((e) => e.ownedCount)), 2);
    });
  });

  group('Amis qui l’ont', () {
    const lea = FriendChoice(profileId: 'lea', username: 'Lea');
    const max = FriendChoice(profileId: 'max', username: 'Max');

    test('matche une série wishlist sur le titre normalisé', () {
      final hits = matchFriendsWhoOwnBook(
        seriesName: 'One Piece',
        catalog: [
          FriendCatalogHit(
            friend: lea,
            shareCollections: true,
            item: _book('a', 'One Piece - Tome 12'),
          ),
          FriendCatalogHit(
            friend: lea,
            shareCollections: true,
            item: _book('b', 'One Piece - Tome 13'),
          ),
          FriendCatalogHit(
            friend: max,
            shareCollections: true,
            item: _book('c', 'Naruto - Tome 1'),
          ),
        ],
      );
      expect(hits, hasLength(1));
      expect(hits.first.username, 'Lea');
      expect(hits.first.volumeCount, 2);
      expect(hits.first.volumesLabel, 'T12, T13');
    });

    test('trie les tomes par numéro et condense les plages', () {
      expect(formatBookVolumeRanges([10, 2, 15, 3, 4]), 'T2–T4, T10, T15');
      final hits = matchFriendsWhoOwnBook(
        seriesName: 'Thorgal',
        catalog: [
          for (final n in [10, 2, 15, 3, 4])
            FriendCatalogHit(
              friend: lea,
              shareCollections: true,
              item: _book('t$n', 'Thorgal - Tome $n'),
            ),
        ],
      );
      expect(hits.single.volumesLabel, 'T2–T4, T10, T15');
      expect(bookFriendCardBadgeLabel(hits), 'Lea · 5 t.');
    });

    test('matche un tome wishlist par ISBN même si le titre diffère', () {
      final mine = _book(
        'wish',
        'Hunter x Hunter 5',
        wishlist: true,
        metadata: {'isbn': '978-2-1234-5678-9'},
      );
      final hits = matchFriendsWhoOwnBook(
        seriesName: 'Hunter x Hunter',
        volumeItem: mine,
        volumeNumber: 5,
        isbns: const ['9782123456789'],
        catalog: [
          FriendCatalogHit(
            friend: max,
            shareCollections: true,
            item: _book(
              'owned',
              'HxH vol.5',
              metadata: {'isbn13': '9782123456789'},
            ),
          ),
        ],
      );
      expect(hits, hasLength(1));
      expect(hits.first.username, 'Max');
    });
  });

  group('CoverProxyQueue', () {
    test('respecte le plafond de requêtes parallèles', () async {
      var inflight = 0;
      var peak = 0;
      final queue = CoverProxyQueue(
        maxConcurrent: 3,
        maxRetries: 0,
        fetcher: (uri) async {
          inflight += 1;
          if (inflight > peak) peak = inflight;
          await Future<void>.delayed(const Duration(milliseconds: 40));
          inflight -= 1;
          return CoverFetchResult(
            statusCode: 200,
            bytes: Uint8List.fromList([1, 2, 3]),
          );
        },
      );

      await Future.wait([
        for (var i = 0; i < 8; i++) queue.load('https://cdn.example/$i.jpg'),
      ]);
      expect(peak, lessThanOrEqualTo(3));
      expect(queue.peakActive, lessThanOrEqualTo(3));
    });

    test('réessaie après un 502 puis met en cache', () async {
      var calls = 0;
      final queue = CoverProxyQueue(
        maxConcurrent: 2,
        maxRetries: 2,
        sleep: (_) async {},
        fetcher: (uri) async {
          calls += 1;
          if (calls == 1) {
            return const CoverFetchResult(statusCode: 502);
          }
          return CoverFetchResult(
            statusCode: 200,
            bytes: Uint8List.fromList([9, 9]),
          );
        },
      );

      final first = await queue.load('https://proxy.example/cover.jpg');
      expect(first, isNotNull);
      expect(calls, 2);
      final second = await queue.load('https://proxy.example/cover.jpg');
      expect(second, first);
      expect(calls, 2);
    });
  });

  group('Prêts depuis la fiche série', () {
    test('prêt unitaire d’un tome possédé', () async {
      final writer = _FakeLoanWriter();
      final n = await lendBookSlots(
        slots: [
          _slot(1, item: _book('t1', 'Dune - Tome 1')),
        ],
        target: const LoanDialogResult.friend(
          profileId: 'lea',
          displayName: 'Lea',
        ),
        writer: writer,
      );
      expect(n, 1);
      expect(writer.lent, ['t1:Lea']);
    });

    test('prêt par lot des tomes 1 à 5', () async {
      final writer = _FakeLoanWriter();
      final slots = [
        for (var i = 1; i <= 6; i++)
          _slot(i, item: i <= 5 ? _book('t$i', 'Naruto - Tome $i') : null),
      ];
      final range = slotsInVolumeRange(slots, fromVolume: 1, toVolume: 5);
      final n = await lendBookSlots(
        slots: range,
        target: const LoanDialogResult.external(externalName: 'Camille'),
        writer: writer,
      );
      expect(n, 5);
      expect(writer.lent, hasLength(5));
      expect(writer.lent.first, 't1:Camille');
    });
  });
}
