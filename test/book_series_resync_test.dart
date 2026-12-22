import 'package:collection_app/models/book_series.dart';
import 'package:collection_app/models/book_subcategory.dart';
import 'package:collection_app/models/book_volume.dart';
import 'package:collection_app/models/collection_category.dart';
import 'package:collection_app/models/collection_item.dart';
import 'package:collection_app/services/wishlist_suggestion_service.dart';
import 'package:collection_app/utils/book_series_resync.dart';
import 'package:collection_app/widgets/book_series_search_update_button.dart';
import 'package:collection_app/widgets/collection_item_tile.dart';
import 'package:collection_app/widgets/wishlist_suggestions_banner.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

BookSeries _series({int expected = 12}) {
  return BookSeries(
    id: 's-kagu',
    ownerId: 'u1',
    name: 'Kagurabachi',
    subcategory: BookSubcategory.manga,
    expectedVolumeCount: expected,
  );
}

BookVolume _vol(int n, {String? cover, bool read = false}) {
  return BookVolume(
    id: 'v$n',
    seriesId: 's-kagu',
    volumeNumber: n.toDouble(),
    sortIndex: n.toDouble(),
    metadata: {
      'cover_url': ?cover,
      if (read) 'is_read': true,
    },
  );
}

CollectionItem _item(
  int n, {
  bool owned = true,
  bool wishlist = false,
  bool read = false,
  double? rating,
  String? location,
  bool loan = false,
  DateTime? addedAt,
}) {
  return CollectionItem(
    id: 'i$n',
    title: 'Kagurabachi Tome $n',
    category: CollectionCategory.book,
    isWishlist: wishlist,
    quantity: owned && !wishlist ? 1 : 0,
    rating: rating,
    locationLabel: location,
    loanedToName: loan ? 'Léa' : null,
    createdAt: addedAt,
    seriesId: 's-kagu',
    volumeId: 'v$n',
    isRead: read,
    metadata: {if (read) 'is_read': true},
  );
}

CollectionItem _album({
  bool wishlist = false,
  double? rating,
  String? location,
  Map<String, dynamic>? metadata,
}) {
  return CollectionItem(
    id: 'a1',
    title: 'Night Visions',
    category: CollectionCategory.media,
    isWishlist: wishlist,
    quantity: wishlist ? 0 : 1,
    rating: rating,
    locationLabel: location,
    metadata: {
      'artist': 'Imagine Dragons',
      'format': 'vinyl',
      ...?metadata,
    },
  );
}

Future<void> _setSize(WidgetTester tester, Size size) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('Fusion nouveaux tomes', () {
    test('ajoute le T13 sans toucher possédé/lu/noté/prêté des T1–T11', () {
      final addedAt = DateTime.utc(2024, 3, 2);
      final volumes = [
        for (var n = 1; n <= 12; n++)
          _vol(
            n,
            cover: n <= 11 ? 'https://cdn.example/fr-$n.jpg' : null,
            read: n <= 8,
          ),
      ];
      final items = [
        for (var n = 1; n <= 11; n++)
          _item(
            n,
            rating: n == 1 ? 4.5 : null,
            location: n == 2 ? 'Salon' : null,
            loan: n == 3,
            read: n <= 8,
            addedAt: addedAt,
          ),
      ];
      final before = snapshotBookSeriesUserFields(
        volumes: volumes,
        items: items,
      );

      final plan = planBookSeriesResync(
        series: _series(expected: 12),
        volumes: volumes,
        catalog: const BookSeriesCatalogSnapshot(
          publishedCount: 13,
          coversByVolume: {
            12: 'https://cdn.example/fr-12.jpg',
            13: 'https://cdn.example/fr-13.jpg',
          },
        ),
      );

      expect(plan.previousTotal, 12);
      expect(plan.nextTotal, 13);
      expect(plan.missingVolumeNumbers, [13]);
      expect(plan.addedVolumeCount, 1);
      expect(plan.coverUpdates[12], 'https://cdn.example/fr-12.jpg');
      expect(plan.coverUpdates.containsKey(1), isFalse);

      final afterVolumes = [
        ...volumes,
        _vol(13, cover: plan.coverUpdates[13]),
      ];
      final after = snapshotBookSeriesUserFields(
        volumes: afterVolumes,
        items: items,
      );
      for (final snap in before) {
        expect(after.firstWhere((s) => s.volumeId == snap.volumeId), snap);
      }
      expect(after.any((s) => s.number == 13 && !s.owned && !s.read), isTrue);
    });

    test('remplace une couverture placeholder ou MangaDex par une VF', () {
      final volumes = [
        _vol(1, cover: 'https://uploads.mangadex.org/covers/jp-1.jpg'),
        _vol(2, cover: ''),
      ];
      final plan = planBookSeriesResync(
        series: _series(expected: 2),
        volumes: volumes,
        catalog: const BookSeriesCatalogSnapshot(
          publishedCount: 2,
          coversByVolume: {
            1: 'https://books.google.com/fr-1.jpg',
            2: 'https://books.google.com/fr-2.jpg',
          },
        ),
      );
      expect(plan.coverUpdates[1], 'https://books.google.com/fr-1.jpg');
      expect(plan.coverUpdates[2], 'https://books.google.com/fr-2.jpg');
    });

    test('bouton recherche Mettre à jour (+1 tome)', () {
      const action = BookSeriesSearchUpdateAction(
        alreadyTracked: true,
        catalogCount: 13,
        storedCount: 12,
      );
      expect(action.canUpdate, isTrue);
      expect(action.delta, 1);
      expect(action.buttonLabel, 'Mettre à jour (+1 tome)');
      expect(
        const BookSeriesSearchUpdateAction(
          alreadyTracked: true,
          catalogCount: 14,
          storedCount: 12,
        ).buttonLabel,
        'Mettre à jour (+2 tomes)',
      );
      expect(
        const BookSeriesSearchUpdateAction(
          alreadyTracked: true,
          catalogCount: 12,
          storedCount: 12,
        ).buttonLabel,
        '✓ Ajouté',
      );
    });

    test('cooldown 24 h', () {
      final now = DateTime.utc(2026, 12, 22, 12);
      expect(
        bookSeriesResyncCooldownElapsed(lastAt: null, now: now),
        isTrue,
      );
      expect(
        bookSeriesResyncCooldownElapsed(
          lastAt: now.subtract(const Duration(hours: 23)),
          now: now,
        ),
        isFalse,
      );
      expect(
        bookSeriesResyncCooldownElapsed(
          lastAt: now.subtract(const Duration(hours: 24)),
          now: now,
        ),
        isTrue,
      );
    });
  });

  testWidgets('recherche : bouton Mettre à jour (+1 tome) actif', (tester) async {
    var tapped = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: BookSeriesSearchUpdateButton(
            action: const BookSeriesSearchUpdateAction(
              alreadyTracked: true,
              catalogCount: 13,
              storedCount: 12,
            ),
            onUpdate: () => tapped = true,
          ),
        ),
      ),
    );
    expect(find.text('Mettre à jour (+1 tome)'), findsOneWidget);
    expect(find.text('✓ Ajouté'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('book_series_search_action')));
    expect(tapped, isTrue);
  });

  group('Tu pourrais ajouter — exclusions', () {
    test('exclut Collection, Wishlist et Suivies par titre et id catalogue', () {
      final follow = BookWishlistFollowIndex(
        titleKeys: {
          bookWishlistSuggestionTitleKey('Complainte des landes perdues'),
          bookWishlistSuggestionTitleKey('Kagurabachi'),
        },
        catalogIds: {'anilist_id:99'},
      );
      expect(
        follow.containsSuggestion(title: 'Complainte des landes perdues'),
        isTrue,
      );
      expect(
        follow.containsSuggestion(title: 'Kagurabachi - Tome 4'),
        isTrue,
      );
      expect(
        follow.containsSuggestion(
          title: 'Autre série',
          metadata: {'anilist_id': 99},
        ),
        isTrue,
      );
      expect(
        follow.containsSuggestion(title: 'Dungeon Crawler Carl'),
        isFalse,
      );
    });

    testWidgets('bandeau livres masque une série déjà suivie', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: WishlistSuggestionsBanner(
              category: CollectionCategory.book,
              debugFollowIndex: BookWishlistFollowIndex(
                titleKeys: {
                  bookWishlistSuggestionTitleKey(
                    'Complainte des landes perdues',
                  ),
                },
              ),
              debugSuggestions: const [
                WishlistSuggestion(
                  title: 'Complainte des landes perdues',
                  reason: 'Un ami l’a dans sa collection.',
                  category: CollectionCategory.book,
                ),
                WishlistSuggestion(
                  title: 'Dungeon Crawler Carl',
                  reason: 'Un ami l’a noté 4.5+.',
                  category: CollectionCategory.book,
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('Tu pourrais ajouter…'), findsOneWidget);
      expect(find.text('Complainte des landes perdues'), findsNothing);
      expect(find.text('Dungeon Crawler Carl'), findsOneWidget);
      expect(find.text('D'), findsOneWidget);
    });
  });

  testWidgets(
    'Tous les albums 360×800 : puces vides sans overflow',
    (tester) async {
      await _setSize(tester, const Size(360, 800));
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 168,
                height: 281,
                child: CollectionItemTile(
                  item: _album(),
                  category: CollectionCategory.media,
                  boardgameQuickEditGroups: const [],
                  onDelete: () {},
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(find.byKey(const ValueKey('media_chip_place')), findsOneWidget);
      expect(find.byKey(const ValueKey('media_chip_rating')), findsOneWidget);
      expect(find.byKey(const ValueKey('media_chip_pressing')), findsOneWidget);
      expect(find.text('Lieu'), findsOneWidget);
      expect(find.text('Pressage'), findsOneWidget);
      expect(find.text('État'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(CollectionItemTile),
          matching: find.byType(SingleChildScrollView),
        ),
        findsNothing,
      );
      await tester.tap(find.byKey(const ValueKey('media_chip_rating')));
      await tester.pumpAndSettle();
      expect(find.text('Ma note'), findsOneWidget);
    },
  );

  testWidgets(
    'Tous les albums 1440×900 : puces remplies sans overflow',
    (tester) async {
      await _setSize(tester, const Size(1440, 900));
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 190,
                height: 303,
                child: CollectionItemTile(
                  item: _album(
                    rating: 4.5,
                    location: 'Chez Léa · Salon',
                    metadata: const {
                      'pressing': 'reissue',
                      'media_condition': 'VG+',
                      'sleeve_condition': 'VG',
                      'disc_color': 'Noir',
                    },
                  ),
                  category: CollectionCategory.media,
                  boardgameQuickEditGroups: const [],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(find.text('4.5'), findsOneWidget);
      expect(find.text('Chez Léa · Salon'), findsOneWidget);
      expect(find.text('Rééd.'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(CollectionItemTile),
          matching: find.byType(SingleChildScrollView),
        ),
        findsNothing,
      );
    },
  );
}
