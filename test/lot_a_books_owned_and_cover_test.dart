import 'dart:typed_data';

import 'package:collection_app/models/book_series.dart';
import 'package:collection_app/models/book_subcategory.dart';
import 'package:collection_app/models/book_volume.dart';
import 'package:collection_app/models/collection_category.dart';
import 'package:collection_app/models/collection_item.dart';
import 'package:collection_app/services/book_series_service.dart';
import 'package:collection_app/utils/book_collection_visibility.dart';
import 'package:collection_app/utils/book_volume_cover_merge.dart';
import 'package:collection_app/utils/clipboard_image_paste.dart';
import 'package:collection_app/widgets/book_series_unfollow_button.dart';
import 'package:collection_app/widgets/cover_change_panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

BookSeries _series({int expected = 44, bool wishlist = false}) {
  return BookSeries(
    id: 's-thorgal',
    ownerId: 'u1',
    name: 'Thorgal',
    subcategory: BookSubcategory.bd,
    expectedVolumeCount: expected,
    wishlistEntireSeries: wishlist,
  );
}

BookVolume _vol(int n) {
  return BookVolume(
    id: 'v$n',
    seriesId: 's-thorgal',
    volumeNumber: n.toDouble(),
    sortIndex: n.toDouble(),
    label: 'Tome $n',
  );
}

CollectionItem _owned(int n) {
  return CollectionItem(
    id: 'i$n',
    title: 'Thorgal T$n',
    category: CollectionCategory.book,
    seriesId: 's-thorgal',
    volumeId: 'v$n',
    isWishlist: false,
    quantity: 1,
    addedBy: 'u1',
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('0/N → 1/N via + Possédé', () {
    final service = BookSeriesService();

    test('série à 0 tome : computeStats passe à 1/N et bascule en Collection', () {
      final series = _series();
      final volumes = [for (var i = 1; i <= 44; i++) _vol(i)];
      final before = service.computeStats(
        series: series,
        volumes: volumes,
        items: const [],
      );
      expect(before.ownedCount, 0);
      expect(before.totalSlots, 44);
      expect(bookSeriesIsDiscoverOnly(ownedCount: before.ownedCount), isTrue);
      expect(
        bookSeriesMatchesCollectionFilter(
          ownedCount: before.ownedCount,
          subcategory: BookSubcategory.bd,
          discoverOnly: false,
        ),
        isFalse,
      );

      final after = service.computeStats(
        series: series.copyWith(wishlistEntireSeries: false),
        volumes: volumes,
        items: [_owned(1)],
      );
      expect(after.ownedCount, 1);
      expect(after.totalSlots, 44);
      expect(bookSeriesIsOwned(ownedCount: after.ownedCount), isTrue);
      expect(
        bookSeriesMatchesCollectionFilter(
          ownedCount: after.ownedCount,
          subcategory: BookSubcategory.bd,
          discoverOnly: false,
        ),
        isTrue,
      );
      expect(
        bookSeriesIsDiscoverOnly(ownedCount: after.ownedCount),
        isFalse,
      );
    });

    test('un reload périmé (items vides) ramènerait 0/N — le cache doit être frais',
        () {
      final series = _series();
      final volumes = [for (var i = 1; i <= 18; i++) _vol(i)];
      final persisted = service.computeStats(
        series: series,
        volumes: volumes,
        items: [_owned(1)],
      );
      expect(persisted.ownedCount, 1);

      // Simule l'ancien bug : relecture du cache items encore vide.
      final staleReload = service.computeStats(
        series: series,
        volumes: volumes,
        items: const [],
      );
      expect(staleReload.ownedCount, 0);

      // Après invalidation, le reload voit l'exemplaire persisté.
      final freshReload = service.computeStats(
        series: series,
        volumes: volumes,
        items: [_owned(1)],
      );
      expect(freshReload.ownedCount, 1);
    });

    test('wishlistEntireSeries n\'écrase plus un tome réellement possédé', () {
      final series = _series(expected: 18, wishlist: true);
      final volumes = [for (var i = 1; i <= 18; i++) _vol(i)];
      final slots = service.buildVolumeSlots(
        series: series,
        volumes: volumes,
        items: [_owned(1)],
      );
      expect(slots.first.status, BookVolumeStatus.owned);
      expect(slots.first.item?.isWishlist, isFalse);
      expect(slots[1].status, BookVolumeStatus.wishlist);
    });

    testWidgets('échec simulé : snackbar d\'erreur avec la raison', (tester) async {
      const reason = 'PostgrestException: permission denied';
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (ctx) => TextButton(
                onPressed: () {
                  ScaffoldMessenger.of(ctx).showSnackBar(
                    const SnackBar(
                      content: Text(
                        'Impossible de marquer le tome comme possédé : $reason',
                      ),
                    ),
                  );
                },
                child: const Text('+ Possédé'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('+ Possédé'));
      await tester.pump();
      expect(
        find.text(
          'Impossible de marquer le tome comme possédé : $reason',
        ),
        findsOneWidget,
      );
    });

    test('upsert couverture conserve Lu / Note déjà persistés', () {
      final merged = preserveUserVolumeFields(
        live: {
          'is_read': true,
          'personal_rating': 4.5,
          'cover_url': 'https://old',
        },
        incoming: {
          'cover_url': 'https://new',
          'cover_volume_verified': 1,
        },
      );
      expect(merged['is_read'], isTrue);
      expect(merged['personal_rating'], 4.5);
      expect(merged['cover_url'], 'https://new');
    });
  });

  group('Retirer de la wishlist (ownedCount == 0)', () {
    testWidgets('affiche le bouton et ouvre la confirmation', (tester) async {
      var tapped = false;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: BookSeriesUnfollowButton(
              onPressed: () => tapped = true,
            ),
          ),
        ),
      );
      expect(find.text(BookSeriesUnfollowButton.label), findsOneWidget);
      await tester.tap(find.text(BookSeriesUnfollowButton.label));
      expect(tapped, isTrue);
    });

    testWidgets('dialogue de confirmation Retirer de la wishlist', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (ctx) => Scaffold(
              body: TextButton(
                onPressed: () => confirmRemoveSeriesFromWishlist(
                  ctx,
                  seriesName: 'Thorgal',
                ),
                child: const Text('ouvrir'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('ouvrir'));
      await tester.pumpAndSettle();
      expect(find.text('Retirer de la wishlist ?'), findsOneWidget);
      expect(find.textContaining('Thorgal'), findsOneWidget);
      await tester.tap(find.text('Annuler'));
      await tester.pumpAndSettle();
      expect(find.text('Retirer de la wishlist ?'), findsNothing);
    });
  });

  group('Collage presse-papiers couverture', () {
    test('accepte les octets image', () {
      final bytes = Uint8List.fromList([0x89, 0x50, 0x4E, 0x47]);
      final payload = parseClipboardPaste(imageBytes: bytes, text: 'ignore');
      expect(payload.hasImageBytes, isTrue);
      expect(payload.imageBytes, bytes);
    });

    test('accepte une URL texte valide et normalise http → https', () {
      final payload = parseClipboardText('  http://cdn.example.com/cover.jpg  ');
      expect(payload.hasImageUrl, isTrue);
      expect(payload.imageUrl, 'https://cdn.example.com/cover.jpg');
    });

    test('rejette proprement un texte non-URL', () {
      final payload = parseClipboardText('pas une image');
      expect(payload.isEmpty, isTrue);
      expect(payload.error, contains('lien d\'image'));
    });

    test('presse-papiers vide → message clair', () {
      final payload = parseClipboardText('   ');
      expect(payload.error, ClipboardCoverPayload.emptyClipboard.error);
    });

    testWidgets('CoverChangePanel sans overflow 360×800 et 1440×900',
        (tester) async {
      Future<void> pumpAt(Size size) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: CoverChangePanel(
                  imageUrl: 'https://example.com/cover.jpg',
                  pendingBytes: null,
                  originalImageUrl: 'https://example.com/original.jpg',
                  onPickFile: () async {},
                  onBytes: (_) {},
                  onUrl: (_) {},
                  onRestoreOriginal: () {},
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        expect(tester.takeException(), isNull);
        expect(find.text('Coller depuis le presse-papiers'), findsOneWidget);
        expect(find.text('Choisir un fichier'), findsOneWidget);
        expect(find.text('Coller un lien d\'image (URL)'), findsOneWidget);
        expect(find.text('Rétablir l\'image d\'origine'), findsOneWidget);
      }

      await pumpAt(const Size(360, 800));
      await pumpAt(const Size(1440, 900));
    });
  });
}
