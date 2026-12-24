import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/book_series.dart';
import '../models/book_subcategory.dart';
import '../models/book_volume.dart';
import '../models/collection_item.dart';
import '../models/collection_category.dart';
import '../utils/book_series_normalizer.dart';
import '../utils/book_title_parser.dart';
import '../utils/book_vf_edition.dart';
import '../utils/book_volume_cover_merge.dart';
import '../utils/metadata_slim.dart';
import 'anilist_manga_service.dart';
import 'book_series_resync_service.dart';
import 'supabase_read_cache.dart';
import 'book_intelligence_service.dart';
import 'google_books_service.dart';
import 'inventory_service.dart';
import 'itunes_books_service.dart';
import 'mangadex_service.dart';
import 'open_library_service.dart';
import 'profile_service.dart';

class BookSeriesService {
  SupabaseClient get _client => Supabase.instance.client;

  /// Colonnes utiles à l'UI (évite `select=*` → 12–42 kB de colonnes mortes).
  static const _bookSeriesSelect =
      'id, owner_id, name, subcategory, cover_url, parent_series_id, '
      'description, user_rating, user_review, expected_volume_count, '
      'wishlist_entire_series, metadata, created_at, updated_at';

  static const _bookVolumeSelect =
      'id, series_id, volume_number, sort_index, label, metadata';

  String get _userId {
    final id = _client.auth.currentUser?.id;
    if (id == null || id.isEmpty) {
      throw StateError('Session absente');
    }
    return id;
  }

  static bool _isSubcategoryCheckFailure(Object e) {
    if (e is PostgrestException) {
      if (e.code == '23514') return true;
      final m = e.message.toLowerCase();
      return m.contains('subcategory_check');
    }
    final s = e.toString().toLowerCase();
    return s.contains('23514') || s.contains('subcategory_check');
  }

  static const _itemColumns = {
    'title',
    'category',
    'subcategory',
    'metadata',
    'image_url',
    'is_wishlist',
    'is_read',
    'quantity',
    'added_by',
    'location_user_id',
    'series_id',
    'volume_id',
    'rating',
  };

  Map<String, dynamic> _itemPayload(Map<String, dynamic> payload) {
    final clean = <String, dynamic>{};
    for (final e in payload.entries) {
      if (!_itemColumns.contains(e.key) || e.value == null) continue;
      clean[e.key] = e.value;
    }
    return clean;
  }

  Future<Map<String, dynamic>> _insertCollectionItem(
    Map<String, dynamic> payload,
  ) async {
    var clean = _itemPayload(payload);
    try {
      return await _client
          .from('collection_items')
          .insert(clean)
          .select()
          .single();
    } on PostgrestException catch (e) {
      if (_isSubcategoryCheckFailure(e)) {
        final raw = clean['subcategory']?.toString();
        final fallback = switch (raw) {
          'comics' => 'comic',
          'roman' => 'novel',
          'bd' => 'comic',
          _ => null,
        };
        if (fallback != null && fallback != raw) {
          clean = Map<String, dynamic>.from(clean)..['subcategory'] = fallback;
          return await _client
              .from('collection_items')
              .insert(clean)
              .select()
              .single();
        }
      }
      final missing = RegExp(
        r"Could not find the '(\w+)' column",
      ).firstMatch(e.message);
      if (missing != null) {
        clean = Map<String, dynamic>.from(clean)..remove(missing.group(1));
        return await _client
            .from('collection_items')
            .insert(clean)
            .select()
            .single();
      }
      rethrow;
    }
  }

  Future<List<BookSeries>> fetchSeries({
    required BookSubcategory subcategory,
    String? parentSeriesId,
    bool rootsOnly = false,
  }) async {
    var query = _client
        .from('book_series')
        .select(_bookSeriesSelect)
        .eq('owner_id', _userId)
        .eq('subcategory', subcategory.dbValue);

    if (rootsOnly) {
      query = query.filter('parent_series_id', 'is', null);
    } else if (parentSeriesId != null) {
      query = query.eq('parent_series_id', parentSeriesId);
    }

    final rows = await query.order('name');
    return _visibleSeries(_seriesList(rows));
  }

  Future<BookSeries?> fetchSeriesById(String id) async {
    final row = await _client
        .from('book_series')
        .select(_bookSeriesSelect)
        .eq('id', id)
        .eq('owner_id', _userId)
        .maybeSingle();
    if (row == null) return null;
    return BookSeries.fromJson(row);
  }

  Future<BookSeries> createSeries({
    required String name,
    required BookSubcategory subcategory,
    String? parentSeriesId,
    int? expectedVolumeCount,
    String? coverUrl,
    String? author,
  }) async {
    await ProfileService().ensureCurrentUserProfile();

    final meta = <String, dynamic>{};
    final a = author?.trim();
    if (a != null && a.isNotEmpty) meta['author'] = a;

    final payload = <String, dynamic>{
      'owner_id': _userId,
      'name': name.trim(),
      'subcategory': subcategory.dbValue,
      'parent_series_id': parentSeriesId,
      'expected_volume_count': expectedVolumeCount,
      'cover_url': coverUrl,
      if (meta.isNotEmpty) 'metadata': meta,
    };
    Map<String, dynamic> row;
    try {
      row = await _client.from('book_series').insert(payload).select().single();
    } on PostgrestException catch (e) {
      if (!_isSubcategoryCheckFailure(e)) rethrow;
      final fallback = subcategory.legacyDbValue;
      if (fallback == subcategory.dbValue) rethrow;
      payload['subcategory'] = fallback;
      row = await _client.from('book_series').insert(payload).select().single();
    }

    final series = BookSeries.fromJson(row);
    invalidateSeriesCache();
    if (expectedVolumeCount != null && expectedVolumeCount > 0) {
      await ensureVolumeSlots(series.id, expectedVolumeCount);
    }
    return series;
  }

  /// Persiste l’auteur API sur la série si manquant.
  Future<BookSeries> ensureSeriesAuthor(
    BookSeries series,
    String? author,
  ) async {
    final a = author?.trim();
    if (a == null || a.isEmpty) return series;
    if (series.author != null && series.author!.isNotEmpty) {
      // Complète seulement si vide ; sinon conserve l’auteur déjà choisi.
      return series;
    }
    final updated = series.withAuthor(a);
    await updateSeries(updated);
    return updated;
  }

  Future<void> updateSeries(BookSeries series) async {
    final payload = series.toUpdateJson();
    final meta = payload['metadata'];
    if (meta is Map) {
      payload['metadata'] = slimMetadata(Map<String, dynamic>.from(meta));
    }
    try {
      await _client
          .from('book_series')
          .update(payload)
          .eq('id', series.id)
          .eq('owner_id', _userId);
    } on PostgrestException catch (e) {
      if (!_isSubcategoryCheckFailure(e)) rethrow;
      final fallback = series.subcategory.legacyDbValue;
      if (fallback == series.subcategory.dbValue) rethrow;
      payload['subcategory'] = fallback;
      await _client
          .from('book_series')
          .update(payload)
          .eq('id', series.id)
          .eq('owner_id', _userId);
    }
    invalidateSeriesCache();
  }

  Future<void> deleteSeries(String id) async {
    invalidateSeriesCache();
    await _client
        .from('book_series')
        .delete()
        .eq('id', id)
        .eq('owner_id', _userId);
  }

  Future<void> setSeriesWishlist(String seriesId, bool value) async {
    await _client
        .from('book_series')
        .update({'wishlist_entire_series': value})
        .eq('id', seriesId)
        .eq('owner_id', _userId);
    invalidateSeriesCache();
    invalidateAfterVolumeMutation(seriesId);
  }

  Future<List<BookVolume>> fetchVolumes(
    String seriesId, {
    bool force = false,
  }) async {
    return SupabaseReadCache.getOrFetch<List<BookVolume>>(
      key: 'book_volumes:$seriesId',
      force: force,
      loader: () async {
        final rows = await _client
            .from('book_volumes')
            .select(_bookVolumeSelect)
            .eq('series_id', seriesId)
            .order('sort_index');
        return _volumeList(rows);
      },
    );
  }

  static void invalidateVolumeCache([String? seriesId]) {
    if (seriesId == null) {
      SupabaseReadCache.invalidate('book_volumes:');
      SupabaseReadCache.invalidate('book_series_items:');
    } else {
      SupabaseReadCache.invalidate('book_volumes:$seriesId');
      SupabaseReadCache.invalidate('book_series_items:$seriesId');
    }
    SupabaseReadCache.invalidate('book_collection_bundle:');
  }

  /// Après insert/delete/patch tome : caches volumes, items, bundle ET inventaire.
  static void invalidateAfterVolumeMutation([String? seriesId]) {
    invalidateVolumeCache(seriesId);
    InventoryService.invalidateCategory('book');
  }

  /// Upsert couverture en réinjectant Lu / Note / édition depuis la DB live.
  Future<void> _upsertCoverMetadataPreservingUserFields(
    List<BookVolume> patched,
  ) async {
    if (patched.isEmpty) return;
    final seriesId = patched.first.seriesId;
    final live = await fetchVolumes(seriesId, force: true);
    final byId = {for (final v in live) v.id: v};
    final merged = [
      for (final p in patched)
        p.copyWith(
          metadata: preserveUserVolumeFields(
            live: byId[p.id]?.metadata ?? const {},
            incoming: p.metadata,
          ),
        ),
    ];
    await _batchUpsertVolumeMetadata(merged);
  }

  static Future<
      ({
        List<BookSeries> series,
        Map<String, List<BookVolume>> volumesBySeries,
        Map<String, List<CollectionItem>> itemsBySeries,
      })>? _bundleFlight;

  /// Charge séries + volumes + items en 3 requêtes (plus de N+1).
  ///
  /// Collection et wishlist partagent le même appel tant qu'il est en cours,
  /// même si un invalidation vide le cache générique entre-temps.
  Future<
      ({
        List<BookSeries> series,
        Map<String, List<BookVolume>> volumesBySeries,
        Map<String, List<CollectionItem>> itemsBySeries,
      })> fetchCollectionBundle({bool force = false}) {
    if (!force && _bundleFlight != null) return _bundleFlight!;
    final future = _loadCollectionBundle(force: force);
    if (!force) {
      _bundleFlight = future;
      future.whenComplete(() {
        if (identical(_bundleFlight, future)) _bundleFlight = null;
      });
    }
    return future;
  }

  Future<
      ({
        List<BookSeries> series,
        Map<String, List<BookVolume>> volumesBySeries,
        Map<String, List<CollectionItem>> itemsBySeries,
      })> _loadCollectionBundle({bool force = false}) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null || userId.isEmpty) {
      return (
        series: <BookSeries>[],
        volumesBySeries: <String, List<BookVolume>>{},
        itemsBySeries: <String, List<CollectionItem>>{},
      );
    }
    return SupabaseReadCache.getOrFetch(
      key: 'book_collection_bundle:$userId',
      force: force,
      loader: () async {
        final series = await fetchAllRootSeries(force: force);
        if (series.isEmpty) {
          return (
            series: series,
            volumesBySeries: <String, List<BookVolume>>{},
            itemsBySeries: <String, List<CollectionItem>>{},
          );
        }
        final ids = series.map((s) => s.id).toList();

        final volRows = await _client
            .from('book_volumes')
            .select(_bookVolumeSelect)
            .inFilter('series_id', ids)
            .order('sort_index');
        final volumesBySeries = <String, List<BookVolume>>{};
        for (final v in _volumeList(volRows)) {
          volumesBySeries.putIfAbsent(v.seriesId, () => []).add(v);
        }

        // Inventaire Livres uniquement (évite de retélécharger toutes les catégories).
        final idSet = ids.toSet();
        final invRows = await InventoryService().fetchRows(category: 'book');
        final itemRows = [
          for (final row in invRows)
            if (row['category']?.toString() == 'book' &&
                idSet.contains(row['series_id']?.toString()))
              row,
        ];
        final itemsBySeries = _bookItemsBySeries(itemRows);

        return (
          series: series,
          volumesBySeries: volumesBySeries,
          itemsBySeries: itemsBySeries,
        );
      },
    );
  }

  static bool isMangaDexCoverUrl(String? url) {
    if (url == null || url.isEmpty) return false;
    final u = url.toLowerCase();
    return u.contains('mangadex');
  }

  /// Upsert batch de métadonnées volume — **jamais** dans une boucle HTTP.
  Future<void> _batchUpsertVolumeMetadata(List<BookVolume> volumes) async {
    if (volumes.isEmpty) return;
    await _client.from('book_volumes').upsert(
      [
        for (final v in volumes)
          {
            'id': v.id,
            'series_id': v.seriesId,
            'volume_number': v.volumeNumber,
            'sort_index': v.sortIndex,
            'label': v.label,
            'metadata': v.metadata,
          },
      ],
      onConflict: 'id',
    );
    // Pas d'invalidation ici : l'enrichissement batche plusieurs upserts ;
    // le caller invalide une fois à la fin.
  }

  /// Couvertures de resync : placeholder ou VO MangaDex → VF/HD, sans toucher aux items.
  Future<int> applyResyncCoverUpdates({
    required String seriesId,
    required Map<int, String> coverByVolume,
    Map<int, String>? publishedDatesByVolume,
  }) async {
    if (coverByVolume.isEmpty &&
        (publishedDatesByVolume == null || publishedDatesByVolume.isEmpty)) {
      return 0;
    }
    final volumes = await fetchVolumes(seriesId, force: true);
    final patched = <BookVolume>[];
    for (final v in volumes) {
      if (v.isHorsSerie) continue;
      final num = v.volumeNumber.round();
      final url = coverByVolume[num]?.trim();
      final pub = publishedDatesByVolume?[num]?.trim();
      final meta = Map<String, dynamic>.from(v.metadata);
      var changed = false;
      if (url != null &&
          url.isNotEmpty &&
          url != v.coverUrl &&
          (v.coverUrl == null ||
              v.coverUrl!.trim().isEmpty ||
              v.coverUrl!.toLowerCase().contains('placeholder') ||
              v.coverUrl!.toLowerCase().contains('no-cover') ||
              (isMangaDexCoverUrl(v.coverUrl) && !isMangaDexCoverUrl(url)))) {
        var cover = url;
        if (cover.startsWith('http://')) {
          cover = 'https://${cover.substring(7)}';
        }
        meta['cover_url'] = cover;
        meta['cover_volume_verified'] = num;
        changed = true;
      }
      if (pub != null &&
          pub.isNotEmpty &&
          (meta['published_date'] == null ||
              meta['published_date'].toString().trim().isEmpty)) {
        meta['published_date'] = pub;
        changed = true;
      }
      if (changed) patched.add(v.copyWith(metadata: meta));
    }
    await _upsertCoverMetadataPreservingUserFields(patched);
    if (patched.isNotEmpty) invalidateVolumeCache(seriesId);
    return patched.length;
  }

  /// Applique couvertures + dates VF (GB écrase MangaDex) en **un seul** upsert.
  Future<int> applyVolumeCoversFromMap({
    required String seriesId,
    required Map<int, String> coverByVolume,
    Map<int, String>? publishedDatesByVolume,
  }) async {
    if (coverByVolume.isEmpty &&
        (publishedDatesByVolume == null || publishedDatesByVolume.isEmpty)) {
      return 0;
    }
    final volumes = await fetchVolumes(seriesId);
    final patched = <BookVolume>[];
    for (final v in volumes) {
      final num = v.volumeNumber.round();
      final url = coverByVolume[num];
      final pub = publishedDatesByVolume?[num];
      final upcoming =
          BookIntelligenceService.isFuturePublishedDate(pub);
      final hasVerified = v.coverUrl != null &&
          v.coverUrl!.isNotEmpty &&
          v.metadata['cover_volume_verified'] == num;
      // GB/iTunes VF écrase toujours MD **et** d'anciennes couvs IT sauvées.
      final overwriteWithCatalog = url != null &&
          url.isNotEmpty &&
          !isMangaDexCoverUrl(url);

      final hasCover = v.coverUrl != null && v.coverUrl!.isNotEmpty;
      final existingMd = isMangaDexCoverUrl(v.coverUrl);
      final incomingMd = url != null && isMangaDexCoverUrl(url);
      // MangaDex ne remplit qu'un tome vide. Une VF écrase une couv. MD.
      final allowCover = url != null &&
          url.isNotEmpty &&
          url != v.coverUrl &&
          (!hasCover || (existingMd && !incomingMd));
      final meta = Map<String, dynamic>.from(v.metadata);
      var changed = false;
      if (allowCover && (!hasVerified || overwriteWithCatalog || existingMd)) {
        var cover = url;
        if (cover.startsWith('http://')) {
          cover = 'https://${cover.substring(7)}';
        }
        meta['cover_url'] = cover;
        meta['cover_volume_verified'] = num;
        if (pub != null && pub.isNotEmpty) {
          meta['published_date'] = pub;
          if (upcoming) {
            meta['is_upcoming'] = true;
          } else {
            meta.remove('is_upcoming');
          }
        }
        changed = true;
      } else if (pub != null && pub.isNotEmpty) {
        meta['published_date'] = pub;
        if (upcoming) {
          meta['is_upcoming'] = true;
        } else {
          meta.remove('is_upcoming');
        }
        changed = true;
      }
      if (changed) {
        patched.add(v.copyWith(metadata: meta));
      }
    }
    await _upsertCoverMetadataPreservingUserFields(patched);
    return patched.length;
  }

  Future<void> patchVolumePublishedDate(
    String volumeId, {
    required String publishedDate,
    required bool upcoming,
  }) async {
    final row = await _client
        .from('book_volumes')
        .select('id, series_id, volume_number, sort_index, label, metadata')
        .eq('id', volumeId)
        .maybeSingle();
    if (row == null) return;
    final vol = BookVolume.fromJson(Map<String, dynamic>.from(row));
    final meta = Map<String, dynamic>.from(vol.metadata);
    meta['published_date'] = publishedDate;
    if (upcoming) {
      meta['is_upcoming'] = true;
    } else {
      meta.remove('is_upcoming');
    }
    await _upsertCoverMetadataPreservingUserFields([
      vol.copyWith(metadata: meta),
    ]);
    invalidateVolumeCache(vol.seriesId);
  }

  /// Met à jour expected_volume_count si de nouveaux tomes sont détectés.
  Future<BookSeries?> bumpExpectedCountIfHigher(
    BookSeries series,
    int candidate,
  ) async {
    if (candidate < 1) return series;
    final cur = series.expectedVolumeCount ?? 0;
    if (candidate <= cur) return series;
    await ensureVolumeSlots(series.id, candidate);
    final updated = series.copyWith(expectedVolumeCount: candidate);
    await updateSeries(updated);
    return updated;
  }

  /// Interroge Google Books / iTunes / AniList / MangaDex / Open Library.
  Future<BookSeries> refreshPublications(BookSeries series) async {
    final result = await BookSeriesResyncService(seriesService: this).resync(
      series,
      force: true,
    );
    await _markPublicationsRefreshed(result.series);
    return result.series;
  }

  Future<BookSeriesResyncResult> resyncPublications(
    BookSeries series, {
    bool force = false,
    int? catalogCountHint,
    Map<int, String>? coversHint,
    Map<int, String>? datesHint,
  }) {
    return BookSeriesResyncService(seriesService: this).resync(
      series,
      force: force,
      catalogCountHint: catalogCountHint,
      coversHint: coversHint,
      datesHint: datesHint,
    );
  }

  /// Ne contacte jamais Google Books. L'enrichissement est réservé à la fiche série.
  Future<BookSeries> ensureRealisticVolumeCount(BookSeries series) async {
    return series;
  }

  /// Séries `other` qui sont des romans → `novel` (badge Roman).
  Future<BookSeries> reclassifyOtherAsNovelIfLikely(BookSeries series) async {
    if (series.subcategory != BookSubcategory.other) return series;
    final updated = series.copyWith(subcategory: BookSubcategory.novel);
    await updateSeries(updated);
    try {
      await _client
          .from('collection_items')
          .update({'subcategory': BookSubcategory.novel.dbValue})
          .eq('series_id', series.id)
          .eq('category', 'book');
    } catch (_) {}
    return (await fetchSeriesById(series.id)) ?? updated;
  }

  /// AniList/MangaDex confirme un manga → reclasse BD/Autre → Manga.
  Future<BookSeries> reclassifyAsMangaIfConfirmed(BookSeries series) async {
    if (series.subcategory == BookSubcategory.manga) return series;
    if (series.subcategory != BookSubcategory.bd &&
        series.subcategory != BookSubcategory.other &&
        series.subcategory != BookSubcategory.novel) {
      return series;
    }
    final lockedBd = BookSeriesNormalizer.detectSubcategory(
      seriesName: series.name,
      publisher: series.metadata['publisher']?.toString(),
      author: series.author,
      title: series.name,
    );
    if (series.subcategory == BookSubcategory.bd &&
        lockedBd == BookSubcategory.bd) {
      return series;
    }
    try {
      final md = await MangaDexService.lookupManga(
        series.name,
        authorHint: series.author,
      );
      final ani = await AnilistMangaService.lookupManga(series.name);
      final confirmed = md != null || ani != null;
      if (!confirmed) return series;
      final officialAuthor = md?.author ?? ani?.author;
      if (series.author != null &&
          series.author!.trim().isNotEmpty &&
          officialAuthor != null &&
          officialAuthor.trim().isNotEmpty &&
          !BookSeriesNormalizer.authorsMatch(series.author!, officialAuthor)) {
        return series;
      }
      final vols = [
        series.expectedVolumeCount ?? 0,
        md?.volumesPublished ?? 0,
        ani?.volumes ?? 0,
      ].reduce((a, b) => a > b ? a : b);
      var updated = series.copyWith(
        subcategory: BookSubcategory.manga,
        expectedVolumeCount: vols > 0 ? vols : series.expectedVolumeCount,
      );
      await updateSeries(updated);
      if (vols > 1) {
        await ensureVolumeSlots(updated.id, vols);
      }
      // Items liés : subcategory manga.
      try {
        await _client
            .from('collection_items')
            .update({'subcategory': BookSubcategory.manga.dbValue})
            .eq('series_id', series.id)
            .eq('category', 'book');
      } catch (_) {}
      return (await fetchSeriesById(series.id)) ?? updated;
    } catch (_) {
      return series;
    }
  }

  Future<void> ensureVolumeSlots(String seriesId, int count) async {
    if (count < 1) return;
    final existing = await fetchVolumes(seriesId);
    final existingNums = existing.map((v) => v.volumeNumber).toSet();
    final toInsert = <Map<String, dynamic>>[];
    for (var i = 1; i <= count; i++) {
      final n = i.toDouble();
      if (existingNums.contains(n)) continue;
      toInsert.add({
        'series_id': seriesId,
        'volume_number': n,
        'sort_index': n,
        'label': 'Tome $i',
      });
    }
    if (toInsert.isNotEmpty) {
      await _client.from('book_volumes').insert(toInsert);
      invalidateVolumeCache(seriesId);
    }
  }

  Future<List<CollectionItem>> fetchSeriesItems(
    String seriesId, {
    bool force = false,
  }) async {
    return SupabaseReadCache.getOrFetch<List<CollectionItem>>(
      key: 'book_series_items:$seriesId',
      force: force,
      loader: () async {
        final rows = await _client
            .from('collection_items')
            .select(InventoryService.hubSelect)
            .eq('category', 'book')
            .eq('series_id', seriesId);
        return List<Map<String, dynamic>>.from(rows)
            .map(CollectionItem.fromJson)
            .where((i) =>
                i.addedBy == _userId || i.locationUserId == _userId)
            .toList();
      },
    );
  }

  Future<BookSeries> findOrCreateStandaloneSeries({
    required String bookTitle,
    required BookSubcategory subcategory,
    String? coverUrl,
  }) async {
    final name = bookTitle.trim();
    if (name.isEmpty) throw ArgumentError('Titre requis');

    final existing = await findSeriesByName(name, subcategory);
    if (existing != null) {
      await ensureVolumeSlots(existing.id, 1);
      if (coverUrl != null &&
          coverUrl.isNotEmpty &&
          (existing.coverUrl == null || existing.coverUrl!.isEmpty)) {
        await updateSeries(existing.copyWith(coverUrl: coverUrl));
      }
      if (!existing.isStandalone) {
        final meta = Map<String, dynamic>.from(existing.metadata);
        meta['is_standalone'] = true;
        await updateSeries(existing.copyWith(metadata: meta));
      }
      return (await fetchSeriesById(existing.id)) ?? existing;
    }

    final series = await createSeries(
      name: name,
      subcategory: subcategory,
      expectedVolumeCount: 1,
      coverUrl: coverUrl,
    );
    await updateSeries(
      series.copyWith(
        metadata: {...series.metadata, 'is_standalone': true},
      ),
    );
    return (await fetchSeriesById(series.id)) ?? series;
  }

  Future<({String seriesId, String volumeId})> resolveStandaloneBook({
    required String bookTitle,
    required BookSubcategory subcategory,
    String? coverUrl,
  }) async {
    final series = await findOrCreateStandaloneSeries(
      bookTitle: bookTitle,
      subcategory: subcategory,
      coverUrl: coverUrl,
    );
    final vol = await getOrCreateVolume(series.id, 1);
    if (coverUrl != null && coverUrl.isNotEmpty) {
      await setVolumeCoverUrl(vol.id, coverUrl);
    }
    return (seriesId: series.id, volumeId: vol.id);
  }

  /// Rattache les livres orphelins : parse série/tome si possible, sinon standalone.
  Future<int> ensureStandaloneSeriesForUnassigned() async {
    var migrated = 0;
    for (final sub in BookSubcategory.values) {
      final unassigned = await fetchUnassignedBooks(sub);
      for (final item in unassigned) {
        final fromTitle = await resolveSeriesFromTitle(
          title: item.title,
          subcategory: sub,
          coverUrl: item.imageUrl,
        );
        if (fromTitle != null) {
          final volId = fromTitle.volumeId ??
              (await getOrCreateVolume(fromTitle.seriesId, 1)).id;
          await linkItemToVolume(
            itemId: item.id,
            seriesId: fromTitle.seriesId,
            volumeId: volId,
          );
        } else {
          final resolved = await resolveStandaloneBook(
            bookTitle: item.title,
            subcategory: sub,
            coverUrl: item.imageUrl,
          );
          await linkItemToVolume(
            itemId: item.id,
            seriesId: resolved.seriesId,
            volumeId: resolved.volumeId,
          );
        }
        migrated++;
      }
    }
    // Fusionne les dossiers « Thorgal - Tome N » éclatés en une seule série.
    migrated += await regroupExplodedSeriesFolders();
    return migrated;
  }

  /// Fusionne les séries dont le nom est un titre de tome (« X - Tome N »)
  /// dans le dossier canonique de la série.
  Future<int> regroupExplodedSeriesFolders() async {
    var merged = 0;
    for (final sub in BookSubcategory.values) {
      final all = await fetchSeries(subcategory: sub, rootsOnly: true);
      for (final series in List<BookSeries>.from(all)) {
        final parsed = BookSeriesNormalizer.parse(series.name);
        if (!parsed.hasSeries || !parsed.hasVolume) continue;

        final volCeil = parsed.volumeNumber!.ceil();
        final expected = (series.expectedVolumeCount ?? 0) > volCeil
            ? series.expectedVolumeCount
            : volCeil;

        final canonical = await findOrCreateSeries(
          name: parsed.seriesName!,
          subcategory: sub,
          expectedVolumeCount: expected,
          coverUrl: series.coverUrl,
        );
        if (canonical.id == series.id) {
          // Renomme le dossier tome → nom de série.
          if (series.name.trim() != parsed.seriesName!.trim()) {
            await updateSeries(
              series.copyWith(
                name: parsed.seriesName!.trim(),
                expectedVolumeCount: expected,
              ),
            );
          }
          continue;
        }

        if (expected != null && expected > 0) {
          await ensureVolumeSlots(canonical.id, expected);
        }
        final vol = await getOrCreateVolume(canonical.id, parsed.volumeNumber!);
        final items = await fetchSeriesItems(series.id);
        for (final item in items) {
          await linkItemToVolume(
            itemId: item.id,
            seriesId: canonical.id,
            volumeId: vol.id,
          );
        }
        // Transfère aussi les volumes orphelins restants.
        final oldVolumes = await fetchVolumes(series.id);
        for (final ov in oldVolumes) {
          if (ov.volumeNumber == parsed.volumeNumber) continue;
          final target = await getOrCreateVolume(canonical.id, ov.volumeNumber);
          if (ov.coverUrl != null &&
              ov.coverUrl!.isNotEmpty &&
              (target.coverUrl == null || target.coverUrl!.isEmpty)) {
            await setVolumeCoverUrl(target.id, ov.coverUrl!);
          }
        }
        try {
          await deleteSeries(series.id);
        } catch (_) {}
        merged++;
      }
    }
    return merged;
  }

  Future<List<CollectionItem>> fetchAllBooks() async {
    final rows = await _client
        .from('collection_items')
        .select(InventoryService.hubSelect)
        .eq('category', 'book');

    return List<Map<String, dynamic>>.from(rows)
        .map(CollectionItem.fromJson)
        .where((i) =>
            i.addedBy == _userId || i.locationUserId == _userId)
        .toList();
  }

  Future<List<CollectionItem>> fetchUnassignedBooks(
    BookSubcategory subcategory,
  ) async {
    final rows = await _client
        .from('collection_items')
        .select(InventoryService.hubSelect)
        .eq('category', 'book')
        .eq('subcategory', subcategory.dbValue)
        .filter('series_id', 'is', null);

    return List<Map<String, dynamic>>.from(rows)
        .map(CollectionItem.fromJson)
        .where((i) =>
            i.addedBy == _userId || i.locationUserId == _userId)
        .toList();
  }

  BookSeriesStats computeStats({
    required BookSeries series,
    required List<BookVolume> volumes,
    required List<CollectionItem> items,
  }) {
    final active = items.where((i) => !i.isSold).toList();
    final owned = active.where((i) => !i.isWishlist).toList();
    final wishlistItems = active.where((i) => i.isWishlist).toList();

    final volById = {for (final v in volumes) v.id: v};
    var totalSlots = series.expectedVolumeCount ?? 0;
    final regularVols = volumes.where((v) => !v.isHorsSerie).toList();
    if (totalSlots < regularVols.length) totalSlots = regularVols.length;
    if (totalSlots == 0 && regularVols.isNotEmpty) {
      totalSlots = regularVols.length;
    }

    // Possédés = numéros de tome distincts (jamais de 73/42).
    final ownedNumbers = <int>{};
    for (final i in owned) {
      final vol = i.volumeId != null ? volById[i.volumeId!] : null;
      if (vol == null || vol.isHorsSerie) continue;
      final n = vol.volumeNumber.round();
      if (totalSlots > 0 && n > totalSlots) continue;
      if (n >= 1) ownedNumbers.add(n);
    }
    final ownedCount = ownedNumbers.length;

    // Lus = tous les tomes marqués lus (possédés OU non).
    final readNumbers = <int>{};
    for (final i in active) {
      if (!i.isRead) continue;
      final vol = i.volumeId != null ? volById[i.volumeId!] : null;
      if (vol == null || vol.isHorsSerie) continue;
      final n = vol.volumeNumber.round();
      if (n >= 1) readNumbers.add(n);
    }
    for (final v in volumes) {
      if (!v.isRead || v.isHorsSerie) continue;
      final n = v.volumeNumber.round();
      if (n >= 1) readNumbers.add(n);
    }
    final readCount = readNumbers.length;

    // Notes tomes (possédés ou metadata volume) → moyenne auto.
    final rated = <double>[];
    final ratedByVolume = <int, double>{};
    for (final i in active) {
      if (i.rating == null || i.rating! < 0) continue;
      final n = i.rating! > 5.0 ? i.rating! / 2 : i.rating!;
      if (n < 0 || n > 5) continue;
      final vol = i.volumeId != null ? volById[i.volumeId!] : null;
      if (vol == null || vol.isHorsSerie) {
        rated.add(n);
        continue;
      }
      ratedByVolume[vol.volumeNumber.round()] = n;
    }
    for (final v in volumes) {
      if (v.isHorsSerie) continue;
      final nVol = v.volumeNumber.round();
      if (ratedByVolume.containsKey(nVol)) continue;
      final raw = v.metadata['personal_rating'];
      if (raw == null) continue;
      final n = raw is num ? raw.toDouble() : double.tryParse('$raw');
      if (n == null || n < 0 || n > 5) continue;
      ratedByVolume[nVol] = n;
    }
    rated.addAll(ratedByVolume.values);
    double? volumesAvg;
    if (rated.isNotEmpty) {
      volumesAvg = rated.reduce((a, b) => a + b) / rated.length;
    }
    double? seriesUser = series.userRating;
    if (seriesUser != null && seriesUser < 0) seriesUser = null;
    if (seriesUser != null && seriesUser > 5) seriesUser = seriesUser / 2;
    final display = seriesUser ?? volumesAvg;
    final community = series.communityRating;

    var holeCount = 0;
    int? nextOwnedUnread;
    if (ownedNumbers.isNotEmpty) {
      final maxOwned = ownedNumbers.reduce((a, b) => a > b ? a : b);
      for (var n = 1; n < maxOwned; n++) {
        if (!ownedNumbers.contains(n)) holeCount++;
      }
      final orderedOwned = ownedNumbers.toList()..sort();
      for (final n in orderedOwned) {
        if (!readNumbers.contains(n)) {
          nextOwnedUnread = n;
          break;
        }
      }
    }

    var totalNew = series.totalNewValue ?? 0;
    var totalUsed = series.totalUsedValue ?? 0;
    if (totalNew == 0 && totalUsed == 0) {
      for (final i in owned) {
        final meta = i.metadata ?? {};
        totalNew += _num(meta['value_new']);
        totalUsed += _num(meta['value_used']);
        if (i.purchasePrice != null) totalUsed += i.purchasePrice!;
      }
    }

    final wishNumbers = <int>{};
    for (final i in wishlistItems) {
      final vol = i.volumeId != null ? volById[i.volumeId!] : null;
      if (vol == null || vol.isHorsSerie) continue;
      wishNumbers.add(vol.volumeNumber.round());
    }
    final wishlistCount =
        series.wishlistEntireSeries ? totalSlots : wishNumbers.length;

    return BookSeriesStats(
      ownedCount: ownedCount,
      readCount: readCount,
      wishlistVolumeCount: wishlistCount,
      totalSlots: totalSlots,
      displayRating: display,
      volumesAverageRating: volumesAvg,
      ratedVolumeCount: rated.length,
      nextOwnedUnread: nextOwnedUnread,
      holeCount: holeCount,
      communityRating: community,
      totalNewValue: totalNew,
      totalUsedValue: totalUsed,
    );
  }

  /// Hydrate note communauté (AniList / GB) si absente.
  Future<BookSeries> hydrateCommunityRating(BookSeries series) async {
    if (series.communityRating != null) return series;
    double? onFive;
    if (series.subcategory == BookSubcategory.manga) {
      final meta = await AnilistMangaService.lookupManga(series.name);
      if (meta != null &&
          BookSeriesNormalizer.namesMatch(meta.title, series.name)) {
        onFive = meta.ratingOnFive;
      }
    }
    if (onFive == null || onFive <= 0) {
      try {
        final hits = await ItunesBooksService.search(
          series.name,
          limit: 40,
          allowAudiobook: series.subcategory == BookSubcategory.novel,
        );
        double sum = 0;
        var n = 0;
        for (final h in hits) {
          if (!BookSeriesNormalizer.catalogIdentityMatchesSeries(
            title: h['title'] ?? '',
            subtitle: h['subtitle'],
            collectionName: h['collection_name'],
            seriesTitle: h['series_title'],
            seriesName: series.name,
          )) {
            continue;
          }
          final r = double.tryParse(h['community_rating'] ?? '');
          if (r == null || r <= 0) continue;
          sum += r;
          n++;
        }
        if (n > 0) onFive = sum / n;
      } catch (_) {}
    }
    if (onFive == null || onFive <= 0) return series;
    final meta = Map<String, dynamic>.from(series.metadata);
    meta['community_rating'] =
        double.parse(onFive.toStringAsFixed(2));
    final updated = series.copyWith(metadata: meta);
    await updateSeries(updated);
    return updated;
  }

  double _num(dynamic v) {
    if (v is num) return v.toDouble();
    return double.tryParse(v?.toString() ?? '') ?? 0;
  }

  List<BookVolumeSlot> buildVolumeSlots({
    required BookSeries series,
    required List<BookVolume> volumes,
    required List<CollectionItem> items,
  }) {
    final byVolumeId = <String, CollectionItem>{};
    for (final i in items) {
      if (i.volumeId == null) continue;
      final prev = byVolumeId[i.volumeId!];
      if (prev == null || (prev.isWishlist && !i.isWishlist)) {
        byVolumeId[i.volumeId!] = i;
      }
    }

    final slots = volumes.map((v) {
      final item = byVolumeId[v.id];
      BookVolumeStatus status;
      if (item != null && !item.isWishlist && !item.isSold) {
        status = BookVolumeStatus.owned;
      } else if (item != null && item.isWishlist) {
        status = BookVolumeStatus.wishlist;
      } else if (series.wishlistEntireSeries) {
        status = BookVolumeStatus.wishlist;
      } else {
        status = BookVolumeStatus.missing;
      }
      return BookVolumeSlot(volume: v, item: item, status: status);
    }).toList();

    // Items liés par numéro dans metadata sans volume_id
    return slots;
  }

  Future<void> setVolumeReadFlag(String volumeId, bool isRead) async {
    final row = await _client
        .from('book_volumes')
        .select('metadata')
        .eq('id', volumeId)
        .maybeSingle();
    if (row == null) return;
    final meta = Map<String, dynamic>.from(row['metadata'] as Map? ?? {});
    if (isRead) {
      meta['is_read'] = true;
    } else {
      meta.remove('is_read');
    }
    await _client
        .from('book_volumes')
        .update({'metadata': meta})
        .eq('id', volumeId);
    invalidateAfterVolumeMutation();
  }

  Future<void> setVolumeCoverUrl(
    String volumeId,
    String coverUrl, {
    int? verifiedVolume,
    String? publishedDate,
    bool? upcoming,
    double? communityRating,
    String? coverLanguage,
  }) async {
    if (coverUrl.isEmpty) return;
    final row = await _client
        .from('book_volumes')
        .select('metadata')
        .eq('id', volumeId)
        .maybeSingle();
    if (row == null) return;
    final meta = Map<String, dynamic>.from(row['metadata'] as Map? ?? {});
    var url = coverUrl;
    if (url.startsWith('http://')) url = 'https://${url.substring(7)}';
    meta['cover_url'] = url;
    if (verifiedVolume != null) {
      meta['cover_volume_verified'] = verifiedVolume;
    }
    if (publishedDate != null && publishedDate.isNotEmpty) {
      meta['published_date'] = publishedDate;
    }
    if (upcoming != null) {
      if (upcoming) {
        meta['is_upcoming'] = true;
      } else {
        meta.remove('is_upcoming');
      }
    }
    if (coverLanguage != null && coverLanguage.trim().isNotEmpty) {
      final lang = coverLanguage.toLowerCase();
      meta['cover_language'] =
          lang.startsWith('fr') ? 'fr' : (lang.startsWith('en') ? 'en' : lang);
    }
    if (communityRating != null && communityRating > 0) {
      meta['community_rating'] =
          double.parse(communityRating.clamp(0, 5).toStringAsFixed(2));
    }
    await _client
        .from('book_volumes')
        .update({'metadata': meta})
        .eq('id', volumeId);
    invalidateVolumeCache();
  }

  /// Efface une couverture erronée (hors-série / mauvais tome).
  Future<void> clearVolumeCover(String volumeId) async {
    final row = await _client
        .from('book_volumes')
        .select('metadata')
        .eq('id', volumeId)
        .maybeSingle();
    if (row == null) return;
    final meta = Map<String, dynamic>.from(row['metadata'] as Map? ?? {});
    meta.remove('cover_url');
    meta.remove('cover_volume_verified');
    await _client
        .from('book_volumes')
        .update({'metadata': meta})
        .eq('id', volumeId);
    invalidateVolumeCache();
  }

  Future<void> patchVolumeMetadata(
    String volumeId,
    Map<String, dynamic> patch,
  ) async {
    final row = await _client
        .from('book_volumes')
        .select('metadata')
        .eq('id', volumeId)
        .maybeSingle();
    if (row == null) return;
    final meta = Map<String, dynamic>.from(row['metadata'] as Map? ?? {});
    for (final e in patch.entries) {
      if (e.value == null) {
        meta.remove(e.key);
      } else {
        meta[e.key] = e.value;
      }
    }
    await _client
        .from('book_volumes')
        .update({'metadata': meta})
        .eq('id', volumeId);
    invalidateAfterVolumeMutation();
  }

  static String? _cleanSynopsis(String? raw) => BookVfEdition.cleanSynopsis(raw);

  /// Couvertures : Google Books FR d'abord (écrase MangaDex), MD comble les trous.
  /// [onProgress] est appelé tous les [progressEvery] tomes trouvés (UI live).
  static String _normalizeCoverKey(String url) {
    var u = url.trim().replaceAll('http://', 'https://').toLowerCase();
    // Ignore zoom/edge qui ne changent pas l'image réelle.
    u = u
        .replaceAll(RegExp(r'[&?]zoom=\d'), '')
        .replaceAll(RegExp(r'[&?]edge=curl'), '')
        .replaceAll(RegExp(r'[&?]img=\d'), '');
    return u;
  }

  /// Même URL sur 2+ tomes → on ne garde que le mieux vérifié, on vide le reste.
  Future<int> clearDuplicateCoverUrls(List<BookVolume> volumes) async {
    final byUrl = <String, List<BookVolume>>{};
    for (final v in volumes) {
      final raw = (v.coverUrl ?? '').trim();
      if (raw.isEmpty) continue;
      byUrl.putIfAbsent(_normalizeCoverKey(raw), () => []).add(v);
    }
    final patched = <BookVolume>[];
    for (final group in byUrl.values) {
      if (group.length < 2) continue;
      group.sort((a, b) {
        final aN = a.volumeNumber.round();
        final bN = b.volumeNumber.round();
        final aOk = a.metadata['cover_volume_verified'] == aN ? 0 : 1;
        final bOk = b.metadata['cover_volume_verified'] == bN ? 0 : 1;
        if (aOk != bOk) return aOk.compareTo(bOk);
        final aTitle = (a.volumeTitle ?? '').toLowerCase();
        final bTitle = (b.volumeTitle ?? '').toLowerCase();
        final aMatch = aTitle.contains('tome $aN') || aTitle.contains('t$aN')
            ? 0
            : 1;
        final bMatch = bTitle.contains('tome $bN') || bTitle.contains('t$bN')
            ? 0
            : 1;
        if (aMatch != bMatch) return aMatch.compareTo(bMatch);
        return a.volumeNumber.compareTo(b.volumeNumber);
      });
      for (final dup in group.skip(1)) {
        final meta = Map<String, dynamic>.from(dup.metadata)
          ..remove('cover_url')
          ..remove('cover_volume_verified');
        patched.add(dup.copyWith(metadata: meta));
      }
    }
    await _upsertCoverMetadataPreservingUserFields(patched);
    return patched.length;
  }

  static const enrichCoversTtl = Duration(hours: 24);

  /// TTL pour re-scanner les nouveaux tomes (AniList / MangaDex / catalogues).
  static const refreshPublicationsTtl = Duration(hours: 24);

  bool shouldAutoRefreshPublications(BookSeries series) {
    if (series.isStandalone) return false;
    final status =
        (series.metadata['catalog_status'] ?? '').toString().toLowerCase();
    if (status == 'completed' || status == 'finished') return false;
    final raw = series.metadata['last_publications_refresh_at']?.toString();
    final at = raw == null ? null : DateTime.tryParse(raw);
    if (at == null) return true;
    return DateTime.now().difference(at) >= refreshPublicationsTtl;
  }

  Future<void> _markPublicationsRefreshed(BookSeries series) async {
    final meta = Map<String, dynamic>.from(series.metadata);
    meta['last_publications_refresh_at'] =
        DateTime.now().toUtc().toIso8601String();
    await updateSeries(series.copyWith(metadata: meta));
  }

  /// Vrai si un enrichissement auto est encore utile (trous ou TTL dépassé).
  bool shouldAutoEnrichCovers({
    required BookSeries series,
    required List<BookVolume> volumes,
  }) {
    final raw = series.metadata['last_enriched_at']?.toString();
    final at = raw == null ? null : DateTime.tryParse(raw);
    if (at != null && DateTime.now().difference(at) < enrichCoversTtl) {
      return false;
    }
    for (final v in volumes) {
      if (v.volumeNumber < 0.5) continue;
      if ((v.coverUrl ?? '').trim().isEmpty) return true;
    }
    if (volumes.any((v) => (v.coverUrl ?? '').trim().isNotEmpty)) {
      return false;
    }
    return true;
  }

  Future<void> _markSeriesEnriched(BookSeries series) async {
    final meta = Map<String, dynamic>.from(series.metadata);
    meta['last_enriched_at'] = DateTime.now().toUtc().toIso8601String();
    await updateSeries(series.copyWith(metadata: meta));
  }

  Future<int> enrichMissingVolumeCovers({
    required BookSeries series,
    required List<BookVolume> volumes,
    int maxLookups = 40,
    bool repairUnverified = true,
    void Function(int foundSinceStart)? onProgress,
    void Function(BookSeries series)? onSeriesUpdated,
    int progressEvery = 5,
  }) async {
    var updated = 0;
    var sinceProgress = 0;

    var working = series;
    var seriesAuthor = working.author;

    // 0) Interdiction des couvertures partagées + purge covers EN sur BD.
    try {
      await clearDuplicateCoverUrls(volumes);
      if (working.subcategory == BookSubcategory.bd) {
        final clearedEn = <BookVolume>[];
        for (final v in volumes) {
          final lang = v.metadata['cover_language']?.toString();
          if (BookVfEdition.isExplicitEnglish(lang)) {
            final meta = Map<String, dynamic>.from(v.metadata)
              ..remove('cover_url')
              ..remove('cover_volume_verified');
            clearedEn.add(v.copyWith(metadata: meta));
          }
        }
        await _upsertCoverMetadataPreservingUserFields(clearedEn);
      }
    } catch (_) {}
    var liveVolumes = await fetchVolumes(working.id, force: true);

    final batch = <int, ({String coverUrl, String? publishedDate, String? language})>{};
    final coverOwner = <String, int>{}; // URL normalisée → n° de tome
    var vfMax = 0;

    void seedExistingCovers(List<BookVolume> vols) {
      coverOwner.clear();
      for (final v in vols) {
        final raw = (v.coverUrl ?? '').trim();
        if (raw.isEmpty) continue;
        final key = _normalizeCoverKey(raw);
        coverOwner.putIfAbsent(key, () => v.volumeNumber.round());
      }
    }

    bool claimCover(
      int n,
      String img, {
      String? publishedDate,
      String? language,
      bool force = false,
    }) {
      if (img.isEmpty) return false;
      final key = _normalizeCoverKey(img);
      final owner = coverOwner[key];
      if (owner != null && owner != n) return false;
      if (!force && batch.containsKey(n)) {
        // Ne remplace pas un slot déjà rempli sauf force (VF / Tome).
        return false;
      }
      // Libère les anciennes URLs de ce tome (seed ou batch précédent).
      coverOwner.removeWhere((k, v) => v == n && k != key);
      coverOwner[key] = n;
      batch[n] = (
        coverUrl: img.replaceAll('http://', 'https://'),
        publishedDate: publishedDate,
        language: language,
      );
      if (n > vfMax) vfMax = n;
      return true;
    }

    seedExistingCovers(liveVolumes);

    // 1) Apple Books FR d'abord — JAMAIS Google Books en premier.
    String? tome1Synopsis;
    final frenchTomeLocked = <int>{};
    final sisterSaga = BookSeriesNormalizer.queryWords(working.name)
        .join(' ')
        .contains('soeur');
    final pendingByDate =
        <({String coverUrl, String? publishedDate, String? language, String date})>[];
    try {
      final itunes = await ItunesBooksService.searchSeries(
        working.name,
        author: seriesAuthor,
        mangaPublisherPass: working.subcategory == BookSubcategory.manga,
        bdPublisherPass: working.subcategory == BookSubcategory.bd,
        allowAudiobook: working.subcategory == BookSubcategory.novel,
      );
      for (final h in itunes) {
        final title = h['title'] ?? '';
        if (BookSeriesNormalizer.looksLikeChapterOrScan(title)) continue;
        if (BookTitleParser.isCompanionOrStudyTitle(title)) continue;
        if (BookVfEdition.isRejectedCatalogTitle(
          title,
          subtitle: h['subtitle'],
          author: h['author'],
          publisher: h['publisher'],
        )) {
          continue;
        }
        if (working.subcategory == BookSubcategory.bd &&
            BookVfEdition.rejectAngloBdHit(
              title: title,
              subtitle: h['subtitle'],
              language: h['language'],
              publisher: h['publisher'],
              description: h['description'],
            )) {
          continue;
        }
        if (working.subcategory == BookSubcategory.novel &&
            BookVfEdition.rejectGraphicNovelForNovel(
              title: title,
              subtitle: h['subtitle'],
              description: h['description'],
              author: h['author'],
              expectedAuthor: seriesAuthor,
            )) {
          continue;
        }
        final identity = BookSeriesNormalizer.catalogIdentityMatchesSeries(
          title: title,
          subtitle: h['subtitle'],
          collectionName: h['collection_name'],
          seriesTitle: h['series_title'],
          seriesName: working.name,
        );
        final descBind = BookSeriesNormalizer.descriptionBindsToSeries(
          author: h['author'],
          expectedAuthor: seriesAuthor,
          title: title,
          description: h['description'] ?? '',
          seriesName: working.name,
        );
        final sisterVol = sisterSaga
            ? BookTitleParser.sisterOrdinal(h['description'] ?? '')
            : null;
        // Roman « sœur » : titre qui partage un mot (sœur) + même auteure,
        // même sans « Les sept sœurs » dans le titre (Lune, Soleil…).
        final softSister = sisterSaga &&
            working.subcategory == BookSubcategory.novel &&
            BookSeriesNormalizer.authorMatchesExpected(
              h['author'],
              seriesAuthor,
            ) &&
            BookSeriesNormalizer.titleSharesQueryWord(working.name, title);
        if (!identity && !descBind && sisterVol == null && !softSister) {
          continue;
        }
        if (BookSeriesNormalizer.rejectAsDifferentWork(
          title: title,
          seriesName: working.name,
          author: h['author'],
          expectedAuthor: seriesAuthor,
          mangaAuthorRequired: working.subcategory == BookSubcategory.manga,
        )) {
          continue;
        }
        final titleIsThisSeries =
            BookSeriesNormalizer.hitBelongsToSeries(title, working.name);
        if (!titleIsThisSeries &&
            !softSister &&
            !BookSeriesNormalizer.authorMatchesExpected(
              h['author'],
              seriesAuthor,
            )) {
          continue;
        }
        final identityBlob =
            '$title ${h['collection_name'] ?? ''} ${h['series_title'] ?? ''} ${h['subtitle'] ?? ''}';
        final labeled = BookTitleParser.volumeFromLabeledSeries(
          identityBlob,
          working.name,
        );
        final n = BookTitleParser.extractVolumeNumberStrict(title) ??
            BookTitleParser.volumeFromLandmark(
              '$identityBlob ${h['description'] ?? ''}',
            ) ??
            labeled ??
            BookTitleParser.volumeTrailingSeries(title, working.name) ??
            BookTitleParser.extractVolumeFromProse(
              descBind || softSister
                  ? (h['description'] ?? '')
                  : '$identityBlob ${h['description'] ?? ''}',
            ) ??
            sisterVol;
        // Synopsis français : Tome 1 Apple Books uniquement. Jamais un tome > 1.
        // BD : zéro synopsis anglais (Cinebook).
        if (n == 1 || (n == null && identity)) {
          final cleaned = _cleanSynopsis(h['description']);
          if (cleaned != null &&
              !(working.subcategory == BookSubcategory.bd &&
                  BookVfEdition.looksEnglishProse(cleaned))) {
            if (n == 1) {
              tome1Synopsis = cleaned;
            } else {
              tome1Synopsis ??= cleaned;
            }
          }
        }
        final img = h['image_url'] ?? '';
        if (img.isEmpty || isMangaDexCoverUrl(img)) continue;
        final isFr = BookVfEdition.isFrenchLanguage(h['language']) ||
            BookIntelligenceService.looksVfTitle(title);
        final frenchTome = BookTitleParser.isFrenchTomeTitle(title);
        final englishVol = BookTitleParser.isEnglishVolumeTitle(title);
        if (working.subcategory == BookSubcategory.bd && englishVol) continue;
        final lang = frenchTome ? 'fr-tome' : (isFr ? 'fr' : h['language']);
        if (n == null || n < 1) {
          // Uniquement les tomes « sœur » sans numéro (Lune, Soleil…),
          // pas le tome 1 au nom exact de la série.
          if (softSister && !identity) {
            final date = h['published_date'] ?? h['year'] ?? '';
            pendingByDate.add((
              coverUrl: img,
              publishedDate: h['published_date'],
              language: lang,
              date: date,
            ));
          }
          continue;
        }
        if (englishVol && frenchTomeLocked.contains(n)) continue;
        final prev = batch[n];
        final prevFr = prev != null &&
            (BookVfEdition.isFrenchLanguage(prev.language) ||
                (prev.language ?? '').isEmpty);
        if (prev != null && prevFr && !isFr && !frenchTome) continue;
        if (prev == null || isFr || frenchTome) {
          if (englishVol && prev != null && frenchTomeLocked.contains(n)) {
            continue;
          }
          if (claimCover(
            n,
            img,
            publishedDate: h['published_date'],
            language: lang,
            force: frenchTome || isFr,
          )) {
            if (frenchTome) frenchTomeLocked.add(n);
          }
        }
      }
      // Trous sans « Tome N » dans le titre : ordre de parution (Lune → 5…).
      if (pendingByDate.isNotEmpty) {
        pendingByDate.sort((a, b) => a.date.compareTo(b.date));
        final expected = working.expectedVolumeCount ??
            (vfMax > 0 ? vfMax : pendingByDate.length);
        final gaps = <int>[];
        for (var i = 1; i <= expected.clamp(1, 80); i++) {
          if (!batch.containsKey(i)) gaps.add(i);
        }
        var gi = 0;
        for (final pending in pendingByDate) {
          if (gi >= gaps.length) break;
          final slot = gaps[gi++];
          if (claimCover(
            slot,
            pending.coverUrl,
            publishedDate: pending.publishedDate,
            language: pending.language,
          )) {
            // ok
          }
        }
      }
    } catch (_) {}

    // 2) MangaDex comble les trous. Le français du Tome 1 passe avant MangaDex/AniList.
    String? mdFrenchSynopsis;
    String? mdEnglishSynopsis;
    String? anilistSynopsis;
    var mangaFinished = false;
    if (working.subcategory == BookSubcategory.manga) {
      try {
        final md = await MangaDexService.lookupManga(
          working.name,
          authorHint: seriesAuthor,
        );
        if (md != null &&
            BookSeriesNormalizer.namesMatch(md.title, working.name)) {
          if (md.status == 'completed') mangaFinished = true;
          mdFrenchSynopsis = _cleanSynopsis(md.descriptionFr);
          mdEnglishSynopsis = _cleanSynopsis(md.descriptionEn);
          var covers = Map<int, String>.from(md.coverByVolume);
          final need = md.volumesPublished ??
              (working.expectedVolumeCount ?? volumes.length);
          if (covers.length < need && md.id.isNotEmpty) {
            try {
              final extra = await MangaDexService.fetchAllCovers(md.id);
              covers.addAll(extra);
            } catch (_) {}
          }
          for (final e in covers.entries) {
            if (batch.containsKey(e.key)) continue;
            claimCover(e.key, e.value, language: null);
          }
          final mdVols = md.volumesPublished;
          final batchMax = batch.isEmpty
              ? 0
              : batch.keys.reduce((a, b) => a > b ? a : b);
          final target = [
            working.expectedVolumeCount ?? 0,
            vfMax,
            mdVols ?? 0,
            batchMax,
            covers.isEmpty ? 0 : covers.keys.reduce((a, b) => a > b ? a : b),
          ].reduce((a, b) => a > b ? a : b);
          if (target > (working.expectedVolumeCount ?? 0)) {
            working =
                (await bumpExpectedCountIfHigher(working, target)) ?? working;
          }
          if ((seriesAuthor == null || seriesAuthor.isEmpty) &&
              md.author != null &&
              md.author!.isNotEmpty) {
            working = await ensureSeriesAuthor(working, md.author!);
            seriesAuthor = working.author;
          }
        }
      } catch (_) {}
      try {
        final ani = await AnilistMangaService.lookupManga(working.name);
        if (ani != null &&
            ani.isAsianOrigin &&
            BookSeriesNormalizer.namesMatch(ani.title, working.name)) {
          if (ani.status?.toUpperCase() == 'FINISHED') mangaFinished = true;
          anilistSynopsis = _cleanSynopsis(ani.description);
          if (ani.startYear != null) {
            try {
              final meta = Map<String, dynamic>.from(working.metadata);
              meta.putIfAbsent('year_original', () => '${ani.startYear}');
              working = working.copyWith(metadata: meta);
              await _client.from('book_series').update({
                'metadata': meta,
              }).eq('id', working.id);
            } catch (_) {}
          }
        }
      } catch (_) {}
    } else if (vfMax > (working.expectedVolumeCount ?? 0)) {
      working = (await bumpExpectedCountIfHigher(working, vfMax)) ?? working;
    }

    // 3) Trous restants : Apple « Nom Tome N » (+ Le Lombard pour BD).
    liveVolumes = await fetchVolumes(working.id, force: true);
    final holeNums = <int>{};
    for (final v in liveVolumes) {
      if (v.isHorsSerie) continue;
      final n = v.volumeNumber.round();
      if (n < 1) continue;
      final has = (v.coverUrl ?? '').isNotEmpty || batch.containsKey(n);
      if (!has) holeNums.add(n);
    }
    // Aussi re-chercher les tomes dont on a vidé la couverture (doublons).
    for (final v in liveVolumes) {
      if (v.isHorsSerie) continue;
      final n = v.volumeNumber.round();
      if ((v.coverUrl ?? '').isEmpty && !batch.containsKey(n) && n >= 1) {
        holeNums.add(n);
      }
    }
    final holesList = holeNums.toList()..sort();
    for (final n in holesList.take(maxLookups.clamp(1, 60))) {
      try {
        Map<String, String>? hit;
        if (working.subcategory == BookSubcategory.bd) {
          hit = await ItunesBooksService.lookupFrenchVolume(
            working.name,
            n,
            publisherHint: 'Le Lombard',
          );
          hit ??= await ItunesBooksService.lookupFrenchVolume(
            working.name,
            n,
          );
        } else {
          hit = await ItunesBooksService.lookupFrenchVolume(working.name, n);
        }
        if (hit == null) continue;
        final title = hit['title'] ?? '';
        if (working.subcategory == BookSubcategory.bd &&
            BookVfEdition.rejectAngloBdHit(
              title: title,
              language: hit['language'],
              publisher: hit['publisher'],
              description: hit['description'],
            )) {
          continue;
        }
        final img = hit['image_url'] ?? '';
        if (img.isEmpty) continue;
        claimCover(
          n,
          img,
          publishedDate: hit['published_date'],
          language: BookTitleParser.isFrenchTomeTitle(title) ? 'fr-tome' : 'fr',
        );
      } catch (_) {}
    }

    // 4) Google Books UNIQUEMENT pour les trous encore vides (après Apple + MD).
    final stillMissing = <int>{};
    for (final v in liveVolumes) {
      if (v.isHorsSerie) continue;
      final n = v.volumeNumber.round();
      if (n < 1) continue;
      final has = (v.coverUrl ?? '').isNotEmpty || batch.containsKey(n);
      if (!has) stillMissing.add(n);
    }
    if (stillMissing.isNotEmpty && !GoogleBooksService.isCircuitOpen) {
      try {
        final gbHits = await GoogleBooksService.searchSeriesBatched(
          working.name,
          author: seriesAuthor,
          maxPages: 1,
          langRestrict: 'fr',
        );
        for (final h in gbHits) {
          final title = h['title'] ?? '';
          if (BookVfEdition.isRejectedCatalogTitle(
            title,
            subtitle: h['subtitle'],
            author: h['author'],
            publisher: h['publisher'],
          )) {
            continue;
          }
          if (working.subcategory == BookSubcategory.bd &&
              BookVfEdition.rejectAngloBdHit(
                title: title,
                subtitle: h['subtitle'],
                language: h['language'],
                publisher: h['publisher'],
                description: h['description'],
              )) {
            continue;
          }
          final n = int.tryParse(h['series_volume'] ?? '') ??
              BookTitleParser.extractVolumeNumberStrict(title);
          if (n == null || n < 1 || !stillMissing.contains(n)) continue;
          if (batch.containsKey(n)) continue;
          final img = h['image_url'] ?? '';
          if (img.isEmpty) continue;
          claimCover(
            n,
            img,
            publishedDate: h['published_date'],
            language: 'fr',
          );
        }
      } catch (_) {}
    }

    final hasFrenchEdition = batch.values.any(
      (v) =>
          v.language == 'fr' ||
          v.language == 'fr-tome' ||
          BookVfEdition.isFrenchLanguage(v.language),
    );
    var persistSeries = false;
    if (mangaFinished &&
        hasFrenchEdition &&
        working.metadata['vf_complete'] != true) {
      final meta = Map<String, dynamic>.from(working.metadata);
      meta['vf_complete'] = true;
      working = working.copyWith(metadata: meta);
      persistSeries = true;
    }

    String? safeSynopsis = tome1Synopsis ?? mdFrenchSynopsis;
    if (working.subcategory != BookSubcategory.bd) {
      safeSynopsis ??= mdEnglishSynopsis ?? anilistSynopsis;
    } else if (safeSynopsis != null &&
        BookVfEdition.looksEnglishProse(safeSynopsis)) {
      safeSynopsis = null;
    }
    // BD : purge un synopsis Cinebook / anglais déjà stocké.
    if (working.subcategory == BookSubcategory.bd &&
        (working.description ?? '').isNotEmpty &&
        BookVfEdition.looksEnglishProse(working.description!)) {
      working = working.copyWith(description: safeSynopsis ?? '');
      persistSeries = true;
    } else if (safeSynopsis != null && safeSynopsis != working.description) {
      working = working.copyWith(description: safeSynopsis);
      persistSeries = true;
    }
    if (persistSeries) {
      try {
        await updateSeries(working);
        onSeriesUpdated?.call(working);
      } catch (_) {}
    }

    final ordered =
        List<BookVolume>.from(await fetchVolumes(working.id, force: true))
          ..sort((a, b) => a.volumeNumber.compareTo(b.volumeNumber));

    // Ré-ancrage des URLs déjà posées pour l'unicité à la persistance.
    final assignedUrls = <String>{};
    for (final vol in ordered) {
      final raw = (vol.coverUrl ?? '').trim();
      if (raw.isEmpty) continue;
      assignedUrls.add(_normalizeCoverKey(raw));
    }

    final persistBatch = <BookVolume>[];
    for (final vol in ordered) {
      if (vol.isHorsSerie) continue;
      final n = vol.volumeNumber.round();
      final hit = batch[n];
      final hasCover = vol.coverUrl != null && vol.coverUrl!.isNotEmpty;

      if (hit == null) continue;

      final url = hit.coverUrl.startsWith('http://')
          ? 'https://${hit.coverUrl.substring(7)}'
          : hit.coverUrl;
      final urlKey = _normalizeCoverKey(url);
      final pub = hit.publishedDate;
      final upcoming = BookIntelligenceService.isFuturePublishedDate(pub);
      final incomingMd = isMangaDexCoverUrl(url);
      final existingMd = isMangaDexCoverUrl(vol.coverUrl);
      final sameCover = hasCover && _normalizeCoverKey(vol.coverUrl!) == urlKey;
      final dateMissing = pub != null &&
          pub.isNotEmpty &&
          (vol.metadata['published_date'] == null ||
              vol.metadata['published_date'].toString().isEmpty);

      if (sameCover) {
        if (dateMissing) {
          final meta = Map<String, dynamic>.from(vol.metadata);
          meta['published_date'] = pub;
          if (upcoming) {
            meta['is_upcoming'] = true;
          } else {
            meta.remove('is_upcoming');
          }
          persistBatch.add(vol.copyWith(metadata: meta));
          updated++;
        }
        continue;
      }

      // Interdiction absolue : URL déjà utilisée par un autre tome.
      if (assignedUrls.contains(urlKey) &&
          !(hasCover && _normalizeCoverKey(vol.coverUrl!) == urlKey)) {
        continue;
      }

      final existingLang = vol.metadata['cover_language']?.toString();
      final incomingTome = hit.language == 'fr-tome';
      final incomingFr = incomingTome ||
          BookVfEdition.isFrenchLanguage(hit.language) ||
          hit.language == 'fr';
      // MangaDex : trou vide seulement. Jamais écraser une couverture déjà
      // posée (FR iTunes/Google) — c'est ce qui remettait One Piece en JP.
      if (incomingMd) {
        if (hasCover) continue;
      } else if (hasCover && !existingMd) {
        final alreadyTome = existingLang == 'fr-tome';
        final alreadyFr = alreadyTome ||
            existingLang == 'fr' ||
            BookVfEdition.isFrenchLanguage(existingLang);
        // Un vrai « Tome N » peut corriger une couverture homonyme non-VF.
        // Une couverture FR (tome ou non) ne cède jamais la place.
        if (alreadyFr && !incomingTome) continue;
        if (alreadyTome && !incomingTome) continue;
        if (!incomingFr) continue;
        // BD : une couverture EN existante doit céder à du FR.
        if (working.subcategory == BookSubcategory.bd &&
            BookVfEdition.isExplicitEnglish(existingLang) &&
            !incomingFr) {
          continue;
        }
      }

      if (hasCover) {
        assignedUrls.remove(_normalizeCoverKey(vol.coverUrl!));
      }
      final meta = Map<String, dynamic>.from(vol.metadata);
      meta['cover_url'] = url;
      meta['cover_volume_verified'] = n;
      if (pub != null && pub.isNotEmpty) {
        meta['published_date'] = pub;
        if (upcoming) {
          meta['is_upcoming'] = true;
        } else {
          meta.remove('is_upcoming');
        }
      }
      if (incomingTome) {
        meta['cover_language'] = 'fr-tome';
      } else if (incomingFr) {
        meta['cover_language'] = 'fr';
      } else if ((hit.language ?? '').trim().isNotEmpty) {
        final lang = hit.language!.toLowerCase();
        meta['cover_language'] =
            lang.startsWith('en') ? 'en' : lang;
      }
      persistBatch.add(vol.copyWith(metadata: meta));
      assignedUrls.add(urlKey);
      updated++;
      sinceProgress++;
      if (onProgress != null &&
          progressEvery > 0 &&
          sinceProgress % progressEvery == 0) {
        onProgress(updated);
      }
    }
    await _upsertCoverMetadataPreservingUserFields(persistBatch);

    // Couverture série = Tome 1 seulement si vide / non verrouillée.
    final fresh = await fetchSeriesById(working.id);
    final refreshed = await fetchVolumes(working.id, force: true);
    String? tome1;
    for (final v in refreshed) {
      if (v.volumeNumber >= 0.99 &&
          v.volumeNumber < 1.01 &&
          v.coverUrl != null &&
          v.coverUrl!.isNotEmpty) {
        tome1 = v.coverUrl;
        break;
      }
    }
    if (fresh != null &&
        !fresh.coverLocked &&
        (fresh.coverUrl == null || fresh.coverUrl!.isEmpty) &&
        tome1 != null &&
        tome1.isNotEmpty) {
      await updateSeries(fresh.copyWith(coverUrl: tome1));
      updated++;
    }
    final stamped = await fetchSeriesById(working.id) ?? working;
    await _markSeriesEnriched(stamped);
    invalidateVolumeCache(working.id);
    onSeriesUpdated?.call(
      stamped.copyWith(
        metadata: {
          ...stamped.metadata,
          'last_enriched_at': DateTime.now().toUtc().toIso8601String(),
        },
      ),
    );
    return updated;
  }

  Future<void> toggleVolumeWishlist({
    required BookSeries series,
    required BookVolumeSlot slot,
    required bool wishlist,
  }) async {
    final items = await fetchSeriesItems(series.id, force: true);
    final existing = items
        .where((i) => i.volumeId == slot.volume.id && !i.isSold)
        .toList();
    if (!wishlist) {
      for (final i in existing.where((e) => e.isWishlist)) {
        await removeVolumeItem(i.id);
      }
      await patchVolumeMetadata(slot.volume.id, {'wishlisted': false});
      return;
    }
    // Wishlist ON → retire d'abord la possession (mutuellement exclusif).
    for (final i in existing.where((e) => !e.isWishlist)) {
      await removeVolumeItem(i.id);
    }
    if (existing.any((e) => e.isWishlist)) {
      await patchVolumeMetadata(slot.volume.id, {'wishlisted': true});
      return;
    }

    await ProfileService().ensureCurrentUserProfile();
    final n = slot.volume.volumeNumber.ceil();
    // Contrainte boardgames_wishlist_no_location : location_user_id DOIT être null.
    await _insertCollectionItem({
      'title': '${series.name} - Tome $n',
      'category': CollectionCategory.book.dbValue,
      'subcategory': series.subcategory.dbValue,
      'series_id': series.id,
      'volume_id': slot.volume.id,
      'is_wishlist': true,
      'quantity': 1,
      'added_by': _userId,
      'location_user_id': null,
      'metadata': {
        'wishlisted': true,
        if (slot.volume.coverUrl != null) 'image_url': slot.volume.coverUrl,
      },
    });
    await patchVolumeMetadata(slot.volume.id, {'wishlisted': true});
    invalidateAfterVolumeMutation(series.id);
  }

  Future<void> ensureSeriesCoverFromItem({
    required String seriesId,
    String? imageUrl,
  }) async {
    if (imageUrl == null || imageUrl.isEmpty) return;
    final series = await fetchSeriesById(seriesId);
    if (series == null) return;
    if (series.coverLocked) return;
    if (series.coverUrl != null && series.coverUrl!.isNotEmpty) return;
    await updateSeries(series.copyWith(coverUrl: imageUrl));
  }

  Future<void> linkItemToVolume({
    required String itemId,
    required String seriesId,
    required String volumeId,
  }) async {
    await _client.from('collection_items').update({
      'series_id': seriesId,
      'volume_id': volumeId,
    }).eq('id', itemId);
  }

  static const _seriesCacheTtl = Duration(minutes: 10);
  static List<BookSeries>? _rootSeriesCache;
  static DateTime? _rootSeriesCacheAt;
  static String? _rootSeriesCacheUserId;
  static Future<List<BookSeries>>? _rootSeriesInFlight;

  static void invalidateSeriesCache() {
    _rootSeriesCache = null;
    _rootSeriesCacheAt = null;
    _rootSeriesCacheUserId = null;
    _rootSeriesInFlight = null;
  }

  Future<List<BookSeries>> fetchAllRootSeries({
    bool includeHidden = false,
    bool force = false,
  }) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null || userId.isEmpty) return const [];

    final now = DateTime.now();
    if (!force &&
        _rootSeriesCache != null &&
        _rootSeriesCacheUserId == userId &&
        _rootSeriesCacheAt != null &&
        now.difference(_rootSeriesCacheAt!) < _seriesCacheTtl) {
      final all = _rootSeriesCache!;
      return includeHidden ? all : _visibleSeries(all);
    }
    if (!force &&
        _rootSeriesInFlight != null &&
        _rootSeriesCacheUserId == userId) {
      final all = await _rootSeriesInFlight!;
      return includeHidden ? all : _visibleSeries(all);
    }

    final future = () async {
      final rows = await _client
          .from('book_series')
          .select(_bookSeriesSelect)
          .eq('owner_id', userId)
          .filter('parent_series_id', 'is', null)
          .order('name');
      final all = _seriesList(rows);
      _rootSeriesCache = all;
      _rootSeriesCacheAt = DateTime.now();
      _rootSeriesCacheUserId = userId;
      return all;
    }();
    _rootSeriesInFlight = future;
    _rootSeriesCacheUserId = userId;
    try {
      final all = await future;
      return includeHidden ? all : _visibleSeries(all);
    } finally {
      if (identical(_rootSeriesInFlight, future)) _rootSeriesInFlight = null;
    }
  }

  List<BookSeries> _seriesList(dynamic rows) {
    if (rows is! List) return const [];
    final out = <BookSeries>[];
    for (final row in rows) {
      if (row is! Map) continue;
      try {
        final series = BookSeries.fromJson(Map<String, dynamic>.from(row));
        if (series.id.isEmpty) continue;
        out.add(series);
      } catch (_) {}
    }
    return out;
  }

  List<BookSeries> _visibleSeries(List<BookSeries> list) => list
      .where((s) => s.metadata['hidden_from_collection'] != true)
      .toList();

  /// Retire la série de « Mes livres » sans toucher aux tomes / notes / éditions.
  Future<void> hideSeriesFromCollection(String id) async {
    final series = await fetchSeriesById(id);
    if (series == null) return;
    final meta = Map<String, dynamic>.from(series.metadata);
    meta['hidden_from_collection'] = true;
    await updateSeries(series.copyWith(metadata: meta));
  }

  /// Oui : retire tous les exemplaires puis la série (tomes inclus).
  Future<void> deleteSeriesAndOwnedVolumes(String id) async {
    final items = await fetchSeriesItems(id);
    for (final item in items) {
      if (item.id.startsWith('local-')) continue;
      await removeVolumeItem(item.id);
    }
    await deleteSeries(id);
  }

  Map<String, List<CollectionItem>> _bookItemsBySeries(dynamic rows) {
    final itemsBySeries = <String, List<CollectionItem>>{};
    if (rows is! List) return itemsBySeries;
    for (final row in rows) {
      if (row is! Map) continue;
      try {
        final item = CollectionItem.fromJson(Map<String, dynamic>.from(row));
        if (item.id.isEmpty) continue;
        if (item.addedBy != _userId && item.locationUserId != _userId) {
          continue;
        }
        final sid = item.seriesId;
        if (sid == null || sid.isEmpty) continue;
        itemsBySeries.putIfAbsent(sid, () => []).add(item);
      } catch (_) {}
    }
    return itemsBySeries;
  }

  List<BookVolume> _volumeList(dynamic rows) {
    if (rows is! List) return const [];
    final out = <BookVolume>[];
    for (final row in rows) {
      if (row is! Map) continue;
      try {
        final volume = BookVolume.fromJson(Map<String, dynamic>.from(row));
        if (volume.id.isEmpty || volume.seriesId.isEmpty) continue;
        out.add(volume);
      } catch (_) {}
    }
    return out;
  }

  Future<void> removeVolumeItem(String itemId) async {
    if (!_isPersistedItemId(itemId)) return;
    await _client.from('collection_items').delete().eq('id', itemId);
    invalidateAfterVolumeMutation();
  }

  Future<CollectionItem> addVolumeQuick({
    required BookSeries series,
    required BookVolume volume,
    bool markAsRead = false,
  }) async {
    await ProfileService().ensureCurrentUserProfile();

    // Anti-doublon : une seule entrée possédée par volume_id.
    final existing = await fetchSeriesItems(series.id, force: true);
    final dupes = existing
        .where((i) => i.volumeId == volume.id && !i.isWishlist && !i.isSold)
        .toList();
    if (dupes.isNotEmpty) {
      final keep = dupes.first;
      for (final d in dupes.skip(1)) {
        await removeVolumeItem(d.id);
      }
      if (markAsRead && !keep.isRead) {
        await setItemRead(keep.id, true);
      }
      return keep;
    }

    final n = volume.volumeNumber.ceil();
    final customTitle = volume.volumeTitle;
    final title = customTitle != null && customTitle.isNotEmpty
        ? '${series.name} — $customTitle'
        : '${series.name} - Tome $n';
    final read = markAsRead || volume.isRead;
    final row = await _insertCollectionItem({
      'title': title,
      'category': CollectionCategory.book.dbValue,
      'subcategory': series.subcategory.dbValue,
      'series_id': series.id,
      'volume_id': volume.id,
      'is_wishlist': false,
      'is_read': read,
      'quantity': 1,
      'added_by': _userId,
      'location_user_id': _userId,
      'metadata': {
        if (volume.metadata['cover_url'] != null)
          'image_url': volume.metadata['cover_url'],
      },
    });
    if (read) {
      await setVolumeReadFlag(volume.id, false);
    }
    final coverUrl = volume.coverUrl;
    if (coverUrl != null && coverUrl.isNotEmpty) {
      await ensureSeriesCoverFromItem(seriesId: series.id, imageUrl: coverUrl);
    }
    invalidateAfterVolumeMutation(series.id);
    return CollectionItem.fromJson(row);
  }

  Future<void> toggleVolumeOwned({
    required BookSeries series,
    required BookVolumeSlot slot,
    required bool owned,
  }) async {
    if (owned) {
      // Possession ON → retire automatiquement de la wishlist.
      final current = await fetchSeriesItems(series.id, force: true);
      for (final i in current.where(
        (e) => e.volumeId == slot.volume.id && e.isWishlist && !e.isSold,
      )) {
        await removeVolumeItem(i.id);
      }
      await patchVolumeMetadata(slot.volume.id, {'wishlisted': false});
      final item = await addVolumeQuick(series: series, volume: slot.volume);
      if (series.wishlistEntireSeries) {
        await setSeriesWishlist(series.id, false);
      }
      // Note / lu hors possession → reporter sur l'exemplaire.
      final raw = slot.volume.metadata['personal_rating'];
      final kept = raw is num
          ? raw.toDouble()
          : double.tryParse('$raw');
      if (kept != null && item.rating == null) {
        await setItemRating(item.id, kept);
        await setItemRead(item.id, true);
      } else if (slot.volume.isRead && !item.isRead) {
        await setItemRead(item.id, true);
      }
      return;
    }
    // Retire la possession UNIQUEMENT — conserve Lu + Note sur book_volumes.
    final items = await fetchSeriesItems(series.id, force: true);
    final toRemove = items
        .where((i) =>
            i.volumeId == slot.volume.id && !i.isWishlist && !i.isSold)
        .toList();
    var keepReadFlag = slot.volume.isRead;
    double? keepRating;
    final rawKept = slot.volume.metadata['personal_rating'];
    if (rawKept is num) {
      keepRating = rawKept.toDouble();
    } else {
      keepRating = double.tryParse('$rawKept');
    }
    for (final item in toRemove) {
      if (item.isRead) keepReadFlag = true;
      keepRating ??= item.rating;
      if (item.rating != null) keepReadFlag = true;
      await removeVolumeItem(item.id);
    }
    final meta = <String, dynamic>{};
    if (keepReadFlag || keepRating != null) {
      meta['is_read'] = true;
      await setVolumeReadFlag(slot.volume.id, true);
    }
    if (keepRating != null) {
      meta['personal_rating'] = keepRating;
    }
    if (meta.isNotEmpty) {
      await patchVolumeMetadata(slot.volume.id, meta);
    }
    invalidateAfterVolumeMutation(series.id);
  }

  /// Déduplique les `collection_items` d'une série (1 ligne / volume_id).
  Future<int> dedupeVolumeItems(
    String seriesId, {
    List<CollectionItem>? knownItems,
  }) async {
    final items = knownItems ?? await fetchSeriesItems(seriesId);
    final byVol = <String, List<CollectionItem>>{};
    for (final i in items) {
      if (i.volumeId == null || i.isWishlist || i.isSold) continue;
      byVol.putIfAbsent(i.volumeId!, () => []).add(i);
    }
    var removed = 0;
    for (final list in byVol.values) {
      if (list.length < 2) continue;
      list.sort((a, b) {
        final ar = a.isRead ? 1 : 0;
        final br = b.isRead ? 1 : 0;
        if (ar != br) return br.compareTo(ar);
        return a.id.compareTo(b.id);
      });
      for (final extra in list.skip(1)) {
        await removeVolumeItem(extra.id);
        removed++;
      }
    }
    return removed;
  }

  /// Fusionne toutes les séries au même nom normalisé → 1 seule ligne.
  Future<int> dedupeDuplicateSeriesFolders() async {
    final all = await fetchAllRootSeries();
    final groups = <String, List<BookSeries>>{};
    for (final s in all) {
      final key = BookSeriesNormalizer.mergeKey(s.name);
      if (key.isEmpty) continue;
      groups.putIfAbsent(key, () => []).add(s);
    }

    var merged = 0;
    for (final entry in groups.entries) {
      final list = entry.value;
      // Aussi fusionner un seul dossier mal nommé « Thorgal - Tome ».
      final needsRename = list.length == 1 &&
          BookSeriesNormalizer.parse(list.first.name).hasVolume;
      if (list.length < 2 && !needsRename) continue;

      list.sort((a, b) {
        final aScore = _seriesCanonicalScore(a);
        final bScore = _seriesCanonicalScore(b);
        return bScore.compareTo(aScore);
      });
      final canonical = list.first;
      var expected = canonical.expectedVolumeCount ?? 0;
      for (final s in list) {
        final e = s.expectedVolumeCount ?? 0;
        if (e > expected) expected = e;
      }
      if (expected < 1) expected = 1;

      final canonName = BookSeriesNormalizer.displaySeriesName(canonical.name);
      await updateSeries(
        canonical.copyWith(
          name: canonName,
          subcategory: canonical.subcategory,
          expectedVolumeCount: expected,
          metadata: {
            ...canonical.metadata,
            'is_standalone': expected <= 1,
          },
        ),
      );
      if (expected > 0) await ensureVolumeSlots(canonical.id, expected);

      for (final dup in list.skip(1)) {
        final items = await fetchSeriesItems(dup.id);
        for (final item in items) {
          final parsed = BookSeriesNormalizer.parse(item.title);
          double? fromOldVol;
          if (item.volumeId != null) {
            final oldVols = await fetchVolumes(dup.id);
            for (final v in oldVols) {
              if (v.id == item.volumeId) {
                fromOldVol = v.volumeNumber;
                break;
              }
            }
          }
          final volNum = parsed.volumeNumber ?? fromOldVol ?? 1.0;
          final vol = await getOrCreateVolume(canonical.id, volNum);
          await linkItemToVolume(
            itemId: item.id,
            seriesId: canonical.id,
            volumeId: vol.id,
          );
        }
        final oldVols = await fetchVolumes(dup.id);
        for (final ov in oldVols) {
          final target =
              await getOrCreateVolume(canonical.id, ov.volumeNumber);
          if (ov.coverUrl != null &&
              ov.coverUrl!.isNotEmpty &&
              (target.coverUrl == null || target.coverUrl!.isEmpty)) {
            await setVolumeCoverUrl(target.id, ov.coverUrl!);
          }
        }
        try {
          await deleteSeries(dup.id);
        } catch (_) {}
        merged++;
      }

      await dedupeVolumeItems(canonical.id);
      // Persiste le nom nettoyé même sans doublon.
      if (list.length == 1 && list.first.name.trim() != canonName) {
        await updateSeries(
          (await fetchSeriesById(canonical.id))!.copyWith(
            name: canonName,
            expectedVolumeCount: expected,
          ),
        );
      }
    }
    return merged;
  }

  int _seriesCanonicalScore(BookSeries s) {
    var score = 0;
    if (!s.isStandalone) score += 100;
    score += (s.expectedVolumeCount ?? 0);
    if (s.coverUrl != null && s.coverUrl!.isNotEmpty) score += 20;
    if (s.subcategory == BookSubcategory.novel) score -= 30;
    return score;
  }

  /// Nettoie les doublons de tomes d'une série (menu « Réinitialiser »).
  Future<({int removedDupes, int ownedLeft})> cleanupSeriesVolumes(
    String seriesId,
  ) async {
    final removed = await dedupeVolumeItems(seriesId);
    final items = await fetchSeriesItems(seriesId);
    final owned =
        items.where((i) => !i.isWishlist && !i.isSold).length;
    return (removedDupes: removed, ownedLeft: owned);
  }

  /// Supprime tous les tomes possédés (remet la série à 0 possédé).
  Future<int> resetOwnedVolumes(String seriesId) async {
    final items = await fetchSeriesItems(seriesId);
    var n = 0;
    for (final i in items) {
      if (i.isWishlist || i.isSold) continue;
      await removeVolumeItem(i.id);
      n++;
    }
    return n;
  }

  bool _isPersistedItemId(String id) =>
      id.isNotEmpty && !id.startsWith('local-');

  Future<void> setItemRead(String itemId, bool isRead) async {
    if (!_isPersistedItemId(itemId)) return;
    await _client
        .from('collection_items')
        .update({'is_read': isRead})
        .eq('id', itemId);
    invalidateAfterVolumeMutation();
  }

  Future<void> setItemRating(String itemId, double? rating) async {
    if (!_isPersistedItemId(itemId)) return;
    final value = rating == null
        ? null
        : double.parse(rating.clamp(0.0, 5.0).toStringAsFixed(1));
    await _client.from('collection_items').update({
      'rating': value,
    }).eq('id', itemId);
    invalidateAfterVolumeMutation();
  }

  Future<void> toggleVolumeRead({
    required BookVolumeSlot slot,
    required bool read,
  }) async {
    // Lu possible sans possession (scan / bibliothèque) via flag volume.
    final item = slot.item;
    if (!read) {
      if (item != null && _isPersistedItemId(item.id)) {
        await setItemRating(item.id, null);
      }
      await patchVolumeMetadata(slot.volume.id, {'personal_rating': null});
    }
    if (item != null && !item.isWishlist && _isPersistedItemId(item.id)) {
      await setItemRead(item.id, read);
      await setVolumeReadFlag(slot.volume.id, read);
      return;
    }
    await setVolumeReadFlag(slot.volume.id, read);
  }

  Future<void> setVolumeEdition({
    required String volumeId,
    required BookVolumeEdition edition,
  }) async {
    await patchVolumeMetadata(volumeId, {
      'edition': edition.dbValue,
    });
  }

  /// `fr` | `ja` | `en` — langue de l'exemplaire physique.
  Future<void> setVolumeEditionLanguage({
    required String volumeId,
    required String language,
  }) async {
    await patchVolumeMetadata(volumeId, {
      'edition_language': language,
    });
  }

  /// Nettoie le nom série (« One Piece - Édition originale » → « One Piece »)
  /// et persiste immédiatement en base si différent.
  Future<BookSeries> sanitizeSeriesName(BookSeries series) async {
    final raw = series.name.trim();
    var clean = BookSeriesNormalizer.displaySeriesName(raw);
    if (clean.isEmpty) clean = BookSeriesNormalizer.stripEditionSuffix(raw);
    if (clean.isEmpty) clean = raw;
    if (clean == raw) return series;
    final updated = series.copyWith(name: clean);
    try {
      await updateSeries(updated);
    } catch (_) {
      // Retry minimal : update name seul.
      try {
        await _client
            .from('book_series')
            .update({'name': clean})
            .eq('id', series.id)
            .eq('owner_id', _userId);
      } catch (_) {
        return series;
      }
    }
    return updated;
  }

  Future<BookSeries?> findSeriesByName(
    String name,
    BookSubcategory subcategory,
  ) async {
    final all = await fetchSeries(subcategory: subcategory, rootsOnly: true);
    for (final s in all) {
      if (BookSeriesNormalizer.namesMatch(s.name, name)) return s;
    }
    return null;
  }

  /// Cherche une série par nom dans toutes les sous-catégories.
  Future<BookSeries?> findSeriesByNameAnySub(String name) async {
    final all = await fetchAllRootSeries(includeHidden: true);
    for (final s in all) {
      if (BookSeriesNormalizer.namesMatch(s.name, name) ||
          BookSeriesNormalizer.mergeKey(s.name) ==
              BookSeriesNormalizer.mergeKey(name)) {
        return s;
      }
    }
    return null;
  }

  Future<BookSeries> findOrCreateSeries({
    required String name,
    required BookSubcategory subcategory,
    int? expectedVolumeCount,
    String? coverUrl,
    String? author,
  }) async {
    // Évite doublons cross-sous-catégorie (même nom normalisé).
    var existing = await findSeriesByName(name, subcategory);
    existing ??= await findSeriesByNameAnySub(name);
    if (existing != null) {
      var updated = existing;
      if (expectedVolumeCount != null &&
          (existing.expectedVolumeCount ?? 0) < expectedVolumeCount) {
        updated = updated.copyWith(expectedVolumeCount: expectedVolumeCount);
        await ensureVolumeSlots(existing.id, expectedVolumeCount);
      }
      if (coverUrl != null &&
          coverUrl.isNotEmpty &&
          (existing.coverUrl == null || existing.coverUrl!.isEmpty)) {
        updated = updated.copyWith(coverUrl: coverUrl);
      }
      // Auteur dynamique depuis la recherche (si pas encore stocké).
      if (author != null &&
          author.trim().isNotEmpty &&
          (updated.author == null || updated.author!.isEmpty)) {
        updated = updated.withAuthor(author);
      }
      // Retire le flag standalone si multi-tomes.
      final exp = updated.expectedVolumeCount ?? expectedVolumeCount ?? 0;
      final meta = Map<String, dynamic>.from(updated.metadata);
      var metaChanged = false;
      if (exp > 1 && meta['is_standalone'] == true) {
        meta['is_standalone'] = false;
        metaChanged = true;
      }
      // Remettre une série masquée dans la collection.
      if (meta['hidden_from_collection'] == true) {
        meta.remove('hidden_from_collection');
        metaChanged = true;
      }
      if (metaChanged) {
        updated = updated.copyWith(metadata: meta);
      }
      // Persiste le nom nettoyé (« One Piece - Édition originale » → « One Piece »).
      final clean = BookSeriesNormalizer.displaySeriesName(updated.name);
      if (clean != updated.name.trim()) {
        updated = updated.copyWith(name: clean);
      }
      if (updated != existing) await updateSeries(updated);
      return (await fetchSeriesById(updated.id)) ?? updated;
    }
    return createSeries(
      name: BookSeriesNormalizer.displaySeriesName(name),
      subcategory: subcategory,
      expectedVolumeCount: expectedVolumeCount,
      coverUrl: coverUrl,
      author: author,
    );
  }

  Future<BookVolume> getOrCreateVolume(
    String seriesId,
    double volumeNumber,
  ) async {
    final volumes = await fetchVolumes(seriesId);
    for (final v in volumes) {
      if (v.volumeNumber == volumeNumber) return v;
    }
    final label = volumeNumber == volumeNumber.roundToDouble()
        ? 'Tome ${volumeNumber.toInt()}'
        : 'Tome $volumeNumber';
    final row = await _client
        .from('book_volumes')
        .insert({
          'series_id': seriesId,
          'volume_number': volumeNumber,
          'sort_index': volumeNumber,
          'label': label,
        })
        .select()
        .single();
    return BookVolume.fromJson(row);
  }

  /// Crée ou met à jour série + tome à partir du titre du livre.
  Future<({String seriesId, String? volumeId, String itemTitle})?>
      resolveSeriesFromTitle({
    required String title,
    required BookSubcategory subcategory,
    int? estimatedTotalVolumes,
    String? coverUrl,
    String? author,
  }) async {
    var parsed = BookSeriesNormalizer.parse(title);
    // Titre nu (« Kingdom ») → dossier série si estimate fourni ou nom utile.
    if (!parsed.hasSeries) {
      final clean = BookSeriesNormalizer.displaySeriesName(title);
      final hasEstimate =
          estimatedTotalVolumes != null && estimatedTotalVolumes > 1;
      if (hasEstimate || clean.length >= 2) {
        parsed = ParsedBookTitle(
          rawTitle: title,
          seriesName: clean.isNotEmpty ? clean : title.trim(),
        );
      } else {
        return null;
      }
    } else {
      parsed = ParsedBookTitle(
        rawTitle: parsed.rawTitle,
        seriesName: BookSeriesNormalizer.displaySeriesName(parsed.seriesName!),
        volumeNumber: parsed.volumeNumber,
      );
    }

    // Ne JAMAIS plafonner au seul tome X ajouté : total VF de la série.
    final solidVfEstimate =
        estimatedTotalVolumes != null && estimatedTotalVolumes >= 1;
    var total = estimatedTotalVolumes;
    final volCeil = parsed.volumeNumber?.ceil() ?? 0;

    if (!solidVfEstimate || (total != null && total < volCeil)) {
      // Batch GB FR avant MangaDex (évite de s'arrêter au tome X).
      try {
        final gb = await BookIntelligenceService.batchFetchSeriesCovers(
          seriesName: parsed.seriesName!,
          subcategory: subcategory,
          authorHint: author,
          maxPages: subcategory == BookSubcategory.manga ? 2 : 3,
        );
        if (gb.isNotEmpty) {
          final gbMax = gb.keys.reduce((a, b) => a > b ? a : b);
          if (gbMax > (total ?? 0)) total = gbMax;
        }
      } catch (_) {}
    }

    // Hybrid : max(VF, MangaDex JP) pour garder la suite VO (ex. T12).
    if (subcategory == BookSubcategory.manga) {
      try {
        final fromDex =
            await MangaDexService.lookupManga(parsed.seriesName!);
        final dexVols = fromDex?.volumesPublished;
        if (dexVols != null && dexVols > (total ?? 0)) total = dexVols;
      } catch (_) {}
      if (total == null || total < volCeil) {
        final fromAni = await AnilistMangaService.estimateVolumeCount(
          parsed.seriesName!,
        );
        if (fromAni != null && fromAni > (total ?? 0)) total = fromAni;
      }
    }
    if (total == null || total < volCeil) {
      final fromOl = await OpenLibraryService.estimateSeriesVolumeCount(
        parsed.seriesName!,
        subcategory,
      );
      if (fromOl != null && fromOl > (total ?? 0)) {
        total = fromOl;
      } else if (volCeil > 0 && (total == null || total < volCeil)) {
        total = volCeil;
      }
    }
    final vfEst = estimatedTotalVolumes;
    if (vfEst != null && vfEst > (total ?? 0)) {
      total = vfEst;
    }
    if (total != null && volCeil > total) total = volCeil;

    final series = await findOrCreateSeries(
      name: parsed.seriesName!,
      subcategory: subcategory,
      expectedVolumeCount: total,
      coverUrl: coverUrl,
      author: author,
    );

    if (total != null && total > 0) {
      await ensureVolumeSlots(series.id, total);
    } else if (volCeil > 0) {
      await ensureVolumeSlots(series.id, volCeil);
    }

    String? volumeId;
    if (parsed.hasVolume) {
      final vol = await getOrCreateVolume(series.id, parsed.volumeNumber!);
      volumeId = vol.id;
      if (coverUrl != null &&
          coverUrl.isNotEmpty &&
          (vol.coverUrl == null || vol.coverUrl!.isEmpty)) {
        await setVolumeCoverUrl(vol.id, coverUrl);
      }
    }

    return (
      seriesId: series.id,
      volumeId: volumeId,
      itemTitle: parsed.itemTitle,
    );
  }

  Future<List<CollectionItem>> fetchAllBooksInSubcategory(
    BookSubcategory subcategory,
  ) async {
    final rows = await _client
        .from('collection_items')
        .select(InventoryService.hubSelect)
        .eq('category', 'book')
        .eq('subcategory', subcategory.dbValue);

    return List<Map<String, dynamic>>.from(rows)
        .map(CollectionItem.fromJson)
        .where((i) =>
            i.addedBy == _userId || i.locationUserId == _userId)
        .toList();
  }

  /// Marque une plage de tomes comme possédés (crée des entrées minimales).
  Future<int> markVolumesOwned({
    required BookSeries series,
    required int fromVolume,
    required int toVolume,
    bool markAsRead = false,
  }) async {
    final low = fromVolume < toVolume ? fromVolume : toVolume;
    final high = fromVolume < toVolume ? toVolume : fromVolume;
    final numbers = [for (var n = low; n <= high; n++) n];
    return markVolumesOwnedNumbers(
      series: series,
      volumeNumbers: numbers,
      markAsRead: markAsRead,
    );
  }

  /// Retire la possession d'une plage (garde notes / lu sur le volume).
  Future<int> markVolumesUnowned({
    required BookSeries series,
    required int fromVolume,
    required int toVolume,
  }) async {
    final low = fromVolume < toVolume ? fromVolume : toVolume;
    final high = fromVolume < toVolume ? toVolume : fromVolume;
    final volumes = await fetchVolumes(series.id, force: true);
    final byNum = {
      for (final v in volumes)
        if (!v.isHorsSerie) v.volumeNumber.round(): v,
    };
    final items = await fetchSeriesItems(series.id, force: true);
    var removed = 0;
    for (var n = low; n <= high; n++) {
      final vol = byNum[n];
      if (vol == null) continue;
      final toRemove = items
          .where((i) =>
              i.volumeId == vol.id && !i.isWishlist && !i.isSold)
          .toList();
      for (final item in toRemove) {
        if (item.rating != null) {
          await patchVolumeMetadata(vol.id, {
            'personal_rating': item.rating,
            'is_read': true,
          });
        } else if (item.isRead) {
          await setVolumeReadFlag(vol.id, true);
        }
        await removeVolumeItem(item.id);
        removed++;
      }
    }
    invalidateAfterVolumeMutation(series.id);
    return removed;
  }

  /// Marque lus une plage (possédés ou flag volume).
  Future<int> markVolumesRead({
    required BookSeries series,
    required int fromVolume,
    required int toVolume,
    bool ownedOnly = false,
  }) async {
    final low = fromVolume < toVolume ? fromVolume : toVolume;
    final high = fromVolume < toVolume ? toVolume : fromVolume;
    final volumes = await fetchVolumes(series.id, force: true);
    final items = await fetchSeriesItems(series.id, force: true);
    final byVolId = {
      for (final i in items)
        if (i.volumeId != null && !i.isWishlist && !i.isSold) i.volumeId!: i,
    };
    final itemIds = <String>[];
    final volumePatches = <BookVolume>[];
    for (final vol in volumes) {
      if (vol.isHorsSerie) continue;
      final num = vol.volumeNumber.round();
      if (num < low || num > high) continue;
      final item = byVolId[vol.id];
      if (ownedOnly && item == null) continue;
      if (item != null) {
        if (!item.isRead) itemIds.add(item.id);
      } else if (!vol.isRead) {
        final meta = Map<String, dynamic>.from(vol.metadata)..['is_read'] = true;
        volumePatches.add(vol.copyWith(metadata: meta));
      }
    }
    if (itemIds.isNotEmpty) {
      await _client
          .from('collection_items')
          .update({'is_read': true})
          .inFilter('id', itemIds);
    }
    await _batchUpsertVolumeMetadata(volumePatches);
    invalidateAfterVolumeMutation(series.id);
    return itemIds.length + volumePatches.length;
  }

  /// Marque une liste de numéros de tomes (sélection multiple).
  Future<int> markVolumesOwnedNumbers({
    required BookSeries series,
    required List<int> volumeNumbers,
    bool markAsRead = false,
  }) async {
    if (volumeNumbers.isEmpty) return 0;

    await ProfileService().ensureCurrentUserProfile();

    final unique = volumeNumbers.toSet().toList()..sort();
    final maxNum = unique.last;
    final cap = maxNum > (series.expectedVolumeCount ?? 0)
        ? maxNum
        : (series.expectedVolumeCount ?? maxNum);
    if (cap > 0) {
      await ensureVolumeSlots(series.id, cap);
      if ((series.expectedVolumeCount ?? 0) < cap) {
        await updateSeries(
          series.copyWith(expectedVolumeCount: cap),
        );
      }
    }

    final existing = await fetchSeriesItems(series.id, force: true);
    final byVolumeId = {
      for (final i in existing)
        if (i.volumeId != null) i.volumeId!: i,
    };
    final volumes = await fetchVolumes(series.id, force: true);
    final byNum = {
      for (final v in volumes)
        if (!v.isHorsSerie) v.volumeNumber.round(): v,
    };

    final toInsert = <Map<String, dynamic>>[];
    for (final n in unique) {
      final vol = byNum[n];
      if (vol == null) continue;
      final existingItem = byVolumeId[vol.id];
      if (existingItem != null &&
          !existingItem.isWishlist &&
          !existingItem.isSold) {
        continue;
      }
      if (existingItem != null && existingItem.isWishlist) {
        await removeVolumeItem(existingItem.id);
      }
      toInsert.add(_itemPayload({
        'title': '${series.name} - Tome $n',
        'category': CollectionCategory.book.dbValue,
        'subcategory': series.subcategory.dbValue,
        'series_id': series.id,
        'volume_id': vol.id,
        'is_wishlist': false,
        'is_read': markAsRead,
        'quantity': 1,
        'added_by': _userId,
        'location_user_id': _userId,
        'metadata': {},
      }));
    }
    if (toInsert.isEmpty) {
      invalidateAfterVolumeMutation(series.id);
      return 0;
    }
    // Un seul INSERT batch — jamais une boucle d'upserts HTTP.
    try {
      await _client.from('collection_items').insert(toInsert);
    } on PostgrestException catch (e) {
      if (_isSubcategoryCheckFailure(e)) {
        final fallback = switch (series.subcategory.dbValue) {
          'comics' => 'comic',
          'roman' => 'novel',
          'bd' => 'comic',
          _ => null,
        };
        if (fallback != null) {
          for (final row in toInsert) {
            row['subcategory'] = fallback;
          }
          await _client.from('collection_items').insert(toInsert);
        } else {
          rethrow;
        }
      } else {
        rethrow;
      }
    }
    if (series.wishlistEntireSeries) {
      await setSeriesWishlist(series.id, false);
    }
    invalidateAfterVolumeMutation(series.id);
    return toInsert.length;
  }

  Future<void> recomputeSeriesValues(String seriesId) async {
    final series = await fetchSeriesById(seriesId);
    if (series == null) return;
    final items = await fetchSeriesItems(seriesId);
    var totalNew = 0.0;
    var totalUsed = 0.0;
    for (final i in items.where((x) => !x.isWishlist && !x.isSold)) {
      final meta = i.metadata ?? {};
      totalNew += _num(meta['value_new']);
      totalUsed += _num(meta['value_used']);
      if (i.purchasePrice != null) totalUsed += i.purchasePrice!;
    }
    final meta = Map<String, dynamic>.from(series.metadata);
    meta['total_value_new'] = totalNew;
    meta['total_value_used'] = totalUsed;
    await updateSeries(series.copyWith(metadata: meta));
  }

  Future<double> _nextHorsSerieNumber(String seriesId) async {
    final volumes = await fetchVolumes(seriesId);
    final hors = volumes
        .where((v) => v.isHorsSerie)
        .map((v) => v.volumeNumber)
        .toList();
    if (hors.isEmpty) return -1;
    return hors.reduce((a, b) => a < b ? a : b) - 1;
  }

  Future<void> updateVolumeMetadata(
    String volumeId,
    Map<String, dynamic> patch,
  ) async {
    final row = await _client
        .from('book_volumes')
        .select('metadata, label')
        .eq('id', volumeId)
        .maybeSingle();
    if (row == null) return;
    final meta = Map<String, dynamic>.from(row['metadata'] as Map? ?? {});
    meta.addAll(patch);
    final updates = <String, dynamic>{'metadata': meta};
    final title = patch['volume_title']?.toString();
    if (title != null && title.isNotEmpty) {
      updates['label'] = title;
    }
    await _client.from('book_volumes').update(updates).eq('id', volumeId);
  }

  /// Crée un tome manuel (hors-série ou placeholder futur).
  Future<BookVolume> createManualVolume({
    required BookSeries series,
    String? volumeNumberText,
    required String title,
    String? description,
    String? coverUrl,
    bool owned = false,
    bool read = false,
  }) async {
    final trimmedTitle = title.trim();
    if (trimmedTitle.isEmpty) throw ArgumentError('Titre requis');

    final isHorsSerie =
        volumeNumberText == null || volumeNumberText.trim().isEmpty;
    late final double volumeNumber;
    late final double sortIndex;
    late final String label;

    if (isHorsSerie) {
      volumeNumber = await _nextHorsSerieNumber(series.id);
      sortIndex = 10000 + volumeNumber.abs();
      label = trimmedTitle;
    } else {
      volumeNumber = double.parse(volumeNumberText.trim().replaceAll(',', '.'));
      sortIndex = volumeNumber;
      label = 'Tome ${volumeNumber.round()}';
    }

    final existing = await fetchVolumes(series.id);
    if (!isHorsSerie) {
      final dup = existing.where(
        (v) =>
            !v.isHorsSerie &&
            (v.volumeNumber - volumeNumber).abs() < 0.01 &&
            !v.isManualPlaceholder,
      );
      if (dup.isNotEmpty) {
        throw StateError('Le tome ${volumeNumber.round()} existe déjà');
      }
    }

    final meta = <String, dynamic>{
      'volume_title': trimmedTitle,
      if (description != null && description.trim().isNotEmpty)
        'description': description.trim(),
      if (isHorsSerie) 'is_hors_serie': true,
      if (!isHorsSerie) 'is_manual_placeholder': true,
      if (coverUrl != null && coverUrl.isNotEmpty) 'cover_url': coverUrl,
      if (read) 'is_read': true,
    };

    final row = await _client
        .from('book_volumes')
        .insert({
          'series_id': series.id,
          'volume_number': volumeNumber,
          'sort_index': sortIndex,
          'label': label,
          'metadata': meta,
        })
        .select()
        .single();

    final volume = BookVolume.fromJson(row);
    if (!isHorsSerie && volumeNumber > (series.expectedVolumeCount ?? 0)) {
      await updateSeries(
        series.copyWith(expectedVolumeCount: volumeNumber.ceil()),
      );
    }
    if (owned) {
      await addVolumeQuick(
        series: series,
        volume: volume,
        markAsRead: read,
      );
    }
    return volume;
  }

  /// Fusionne les placeholders quand le catalogue officiel les reconnaît.
  Future<String?> fuseManualPlaceholders({required BookSeries series}) async {
    final volumes = await fetchVolumes(series.id);
    final placeholders = volumes.where((v) => v.isManualPlaceholder).toList();
    if (placeholders.isEmpty) return null;

    final batch = await BookIntelligenceService.batchFetchSeriesCovers(
      seriesName: series.name,
      subcategory: series.subcategory,
      authorHint: series.author,
      maxPages: 2,
    );

    final patched = <BookVolume>[];
    String? fusedLabel;
    for (final ph in placeholders) {
      final hit = batch[ph.volumeNumber.round()];
      final cover = hit?.coverUrl;
      if (cover == null || cover.isEmpty) continue;

      final meta = Map<String, dynamic>.from(ph.metadata);
      meta
        ..remove('is_manual_placeholder')
        ..['cover_url'] = cover;
      patched.add(ph.copyWith(
        metadata: meta,
        label: ph.volumeTitle ?? ph.label,
      ));
      fusedLabel ??= 'Hé, on dirait qu\'un nouveau tome officiel est sorti ! '
          'Ton exemplaire (T.${ph.displayNumber}) a été fusionné.';
      break;
    }
    await _batchUpsertVolumeMetadata(patched);
    return fusedLabel;
  }
}
