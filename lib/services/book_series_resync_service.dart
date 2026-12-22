import 'package:shared_preferences/shared_preferences.dart';

import '../models/book_series.dart';
import '../models/book_subcategory.dart';
import '../utils/book_series_normalizer.dart';
import '../utils/book_series_resync.dart';
import 'anilist_manga_service.dart';
import 'book_catalog_service.dart';
import 'book_intelligence_service.dart';
import 'book_series_service.dart';
import 'books_collection_cache.dart';
import 'cover_proxy_queue.dart';
import 'mangadex_service.dart';
import 'open_library_service.dart';

class BookSeriesResyncResult {
  final BookSeries series;
  final BookSeriesResyncPlan plan;
  final bool skippedCooldown;

  const BookSeriesResyncResult({
    required this.series,
    required this.plan,
    this.skippedCooldown = false,
  });

  int get addedVolumeCount => plan.addedVolumeCount;
}

/// Resynchronise une série enregistrée avec le catalogue (sans toucher aux stats user).
class BookSeriesResyncService {
  BookSeriesResyncService({
    BookSeriesService? seriesService,
    CoverProxyQueue? coverQueue,
  })  : _series = seriesService ?? BookSeriesService(),
        _covers = coverQueue ?? CoverProxyQueue.instance;

  final BookSeriesService _series;
  final CoverProxyQueue _covers;

  Future<bool> shouldAutoResync(BookSeries series) async {
    if (!bookSeriesLooksOngoing(series)) return false;
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(bookSeriesResyncPrefsKey(series.id));
    final at = raw == null ? null : DateTime.tryParse(raw);
    return bookSeriesResyncCooldownElapsed(lastAt: at);
  }

  Future<void> markResynced(String seriesId) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      bookSeriesResyncPrefsKey(seriesId),
      DateTime.now().toUtc().toIso8601String(),
    );
  }

  Future<BookSeriesCatalogSnapshot> fetchCatalogSnapshot(
    BookSeries series, {
    int? catalogCountHint,
    Map<int, String>? coversHint,
  }) async {
    var snap = BookSeriesCatalogSnapshot(
      publishedCount: catalogCountHint ?? 0,
      coversByVolume: coversHint ?? const {},
    );

    try {
      final query = '${series.name.trim()} Tome';
      final raw = await BookCatalogService.searchBooks(
        query,
        subcategory: series.subcategory,
        filters: BookSearchFilters(titleQuery: series.name),
      );
      final hits = BookIntelligenceService.dedupeBySeriesVolume(
        BookIntelligenceService.enrichAndRank(
          raw,
          subcategory: series.subcategory,
          filters: BookSearchFilters(titleQuery: series.name),
        ),
      );
      final covers = <int, String>{};
      final dates = <int, String>{};
      var maxVol = 0;
      for (final h in hits) {
        final title = h.raw['title'] ?? h.displayTitle;
        if (BookSeriesNormalizer.looksLikeChapterOrScan(title)) continue;
        if (!BookSeriesNormalizer.hitBelongsToSeries(title, series.name)) {
          continue;
        }
        if (!BookSeriesNormalizer.authorMatchesExpected(
          h.author,
          series.author,
        )) {
          continue;
        }
        final n = h.parsed.volumeNumber?.round();
        if (n == null || n < 1) continue;
        if (n > maxVol) maxVol = n;
        final img = h.imageUrl;
        if (img != null && img.isNotEmpty) {
          covers.putIfAbsent(n, () => img);
        }
        final pub = h.raw['published_date']?.toString();
        if (pub != null && pub.isNotEmpty) {
          dates.putIfAbsent(n, () => pub);
        }
      }
      snap = snap.merge(
        BookSeriesCatalogSnapshot(
          publishedCount: maxVol,
          coversByVolume: covers,
          publishedDatesByVolume: dates,
        ),
      );
    } catch (_) {}

    if (series.subcategory == BookSubcategory.manga) {
      try {
        final ani = await AnilistMangaService.lookupManga(series.name);
        if (ani != null) {
          snap = snap.merge(
            BookSeriesCatalogSnapshot(
              publishedCount: ani.volumes ?? 0,
              status: ani.status,
              author: ani.author,
              seriesCoverUrl: ani.coverUrl,
            ),
          );
        }
      } catch (_) {}
      try {
        final md = await MangaDexService.lookupManga(
          series.name,
          authorHint: series.author,
        );
        if (md != null) {
          var covers = Map<int, String>.from(md.coverByVolume);
          if (md.id.isNotEmpty) {
            try {
              covers.addAll(await MangaDexService.fetchAllCovers(md.id));
            } catch (_) {}
          }
          snap = snap.merge(
            BookSeriesCatalogSnapshot(
              publishedCount: md.volumesPublished ?? 0,
              coversByVolume: covers,
              status: md.status,
              author: md.author,
              seriesCoverUrl: md.seriesCoverUrl,
            ),
          );
        }
      } catch (_) {}
    } else {
      try {
        final ol = await OpenLibraryService.estimateSeriesVolumeCount(
          series.name,
          series.subcategory,
        );
        if (ol != null && ol > 0) {
          snap = snap.merge(BookSeriesCatalogSnapshot(publishedCount: ol));
        }
      } catch (_) {}
    }

    await _prefetchCovers(snap.coversByVolume.values);
    return snap;
  }

  Future<void> _prefetchCovers(Iterable<String> urls) async {
    for (final url in urls) {
      if (!CoverProxyQueue.needsQueue(url)) continue;
      try {
        await _covers.load(url);
      } catch (_) {}
    }
  }

  Future<BookSeriesResyncResult> resync(
    BookSeries series, {
    bool force = false,
    int? catalogCountHint,
    Map<int, String>? coversHint,
    Map<int, String>? datesHint,
  }) async {
    if (!force) {
      final ok = await shouldAutoResync(series);
      if (!ok) {
        return BookSeriesResyncResult(
          series: series,
          plan: BookSeriesResyncPlan(
            previousTotal: series.expectedVolumeCount ?? 0,
            nextTotal: series.expectedVolumeCount ?? 0,
            missingVolumeNumbers: const [],
            coverUpdates: const {},
            dateUpdates: const {},
          ),
          skippedCooldown: true,
        );
      }
    }

    var catalog = await fetchCatalogSnapshot(
      series,
      catalogCountHint: catalogCountHint,
      coversHint: coversHint,
    );
    if (datesHint != null && datesHint.isNotEmpty) {
      catalog = catalog.merge(
        BookSeriesCatalogSnapshot(publishedDatesByVolume: datesHint),
      );
    }

    final volumes = await _series.fetchVolumes(series.id, force: true);
    final items = await _series.fetchSeriesItems(series.id);
    final beforeUsers = snapshotBookSeriesUserFields(
      volumes: volumes,
      items: items,
    );
    final plan = planBookSeriesResync(
      series: series,
      volumes: volumes,
      catalog: catalog,
    );

    var working = series;
    if (plan.nextTotal > (working.expectedVolumeCount ?? 0) ||
        plan.missingVolumeNumbers.isNotEmpty) {
      await _series.ensureVolumeSlots(working.id, plan.nextTotal);
      if (plan.nextTotal > (working.expectedVolumeCount ?? 0)) {
        working = working.copyWith(expectedVolumeCount: plan.nextTotal);
        await _series.updateSeries(working);
      }
    }

    if (plan.coverUpdates.isNotEmpty || plan.dateUpdates.isNotEmpty) {
      await _series.applyResyncCoverUpdates(
        seriesId: working.id,
        coverByVolume: plan.coverUpdates,
        publishedDatesByVolume: plan.dateUpdates,
      );
    }

    final meta = Map<String, dynamic>.from(working.metadata);
    var metaChanged = false;
    final status = catalog.status?.trim();
    if (status != null && status.isNotEmpty) {
      meta['catalog_status'] = status;
      metaChanged = true;
    }
    if ((working.author == null || working.author!.isEmpty) &&
        catalog.author != null &&
        catalog.author!.trim().isNotEmpty) {
      working = working.withAuthor(catalog.author);
      metaChanged = true;
    }
    if (metaChanged) {
      working = working.copyWith(metadata: meta);
      await _series.updateSeries(working);
    }

    BookSeriesService.invalidateVolumeCache(working.id);
    BooksCollectionCache.instance.markStale();
    await markResynced(working.id);

    final freshVolumes = await _series.fetchVolumes(working.id, force: true);
    final freshItems = await _series.fetchSeriesItems(working.id);
    final afterUsers = snapshotBookSeriesUserFields(
      volumes: freshVolumes,
      items: freshItems,
    );
    // Garde-fou debug : les tomes déjà présents conservent leurs champs utilisateur.
    assert(() {
      final beforeById = {for (final s in beforeUsers) s.volumeId: s};
      for (final after in afterUsers) {
        final before = beforeById[after.volumeId];
        if (before != null && before != after) {
          throw StateError(
            'Resync a modifié un champ utilisateur du tome ${after.number}',
          );
        }
      }
      return true;
    }());

    final fresh = (await _series.fetchSeriesById(working.id)) ?? working;
    return BookSeriesResyncResult(series: fresh, plan: plan);
  }
}
