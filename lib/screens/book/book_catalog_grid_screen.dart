import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../constants/book_accent.dart';
import '../../models/book_subcategory.dart';
import '../../services/anilist_manga_service.dart';
import '../../services/book_catalog_service.dart';
import '../../services/book_intelligence_service.dart';
import '../../services/book_search_history.dart';
import '../../services/book_series_service.dart';
import '../../utils/book_series_resync.dart';
import '../../services/google_books_service.dart';
import '../../services/itunes_books_service.dart';
import '../../services/mangadex_service.dart';
import '../../utils/book_series_normalizer.dart';
import '../../utils/book_title_parser.dart';
import '../../utils/book_vf_edition.dart';
import '../../utils/web_image_proxy.dart';
import '../../widgets/app_app_bar.dart';
import '../../widgets/book_series_search_update_button.dart';
import '../../widgets/catalog/catalog_item_tile.dart';
import '../../widgets/ui/empty_state.dart';

/// Grille visuelle de recherche livres (Google Books + iTunes).
class BookCatalogGridScreen extends StatefulWidget {
  final BookSubcategory? initialSub;
  final String? initialQuery;
  final void Function(Map<String, String> book, BookSubcategory sub)?
      onBookSelected;
  final Future<bool> Function(
    String seriesName,
    BookSubcategory sub, {
    int? volumeCount,
    Map<int, String>? coversByVolume,
    Map<int, String>? publishedDatesByVolume,
    String? author,
  })? onAddSeries;
  final Future<void> Function({
    required String seriesName,
    required BookSubcategory subcategory,
    required int volumeNumber,
    required String title,
    String? coverUrl,
    String? author,
    required bool wishlist,
  })? onQuickAddVolume;

  const BookCatalogGridScreen({
    super.key,
    this.initialSub,
    this.initialQuery,
    this.onBookSelected,
    this.onAddSeries,
    this.onQuickAddVolume,
  });

  @override
  State<BookCatalogGridScreen> createState() => _BookCatalogGridScreenState();
}

class _OwnedSeriesInfo {
  final String seriesId;
  final int owned;
  final int total;
  final Set<int> ownedVolumes;

  const _OwnedSeriesInfo({
    required this.seriesId,
    required this.owned,
    required this.total,
    required this.ownedVolumes,
  });
}

class _BookCatalogGridScreenState extends State<BookCatalogGridScreen> {
  static const _accent = BookAccent.primary;

  /// `null` = Tous (défaut).
  BookSubcategory? _sub;
  final _titleController = TextEditingController();
  final _authorController = TextEditingController();
  final _publisherController = TextEditingController();
  final _volumeController = TextEditingController();
  final _titleFocus = FocusNode();

  List<EnrichedBookHit> _hits = [];
  List<SeriesBannerCandidate> _banners = [];
  final Set<String> _addedSeriesKeys = {};
  final Set<String> _updatingSeriesKeys = {};
  final Map<String, _OwnedSeriesInfo> _ownedByKey = {};
  List<String> _recent = [];
  bool _loading = false;
  bool _searched = false;
  bool _showRecent = true;

  @override
  void initState() {
    super.initState();
    _sub = widget.initialSub; // null = Tous
    _titleFocus.addListener(() {
      if (_titleFocus.hasFocus && _titleController.text.trim().isEmpty) {
        setState(() => _showRecent = true);
      }
    });
    _loadRecent();
    _loadOwnedIndex();
    if (widget.initialQuery != null && widget.initialQuery!.length >= 2) {
      _titleController.text = widget.initialQuery!;
      _search();
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _authorController.dispose();
    _publisherController.dispose();
    _volumeController.dispose();
    _titleFocus.dispose();
    super.dispose();
  }

  Future<void> _loadRecent() async {
    final list = await BookSearchHistory.load();
    if (mounted) setState(() => _recent = list);
  }

  Future<void> _loadOwnedIndex() async {
    try {
      final service = BookSeriesService();
      final bundle = await service.fetchCollectionBundle();
      final map = <String, _OwnedSeriesInfo>{};
      for (final series in bundle.series) {
        final volumes = bundle.volumesBySeries[series.id] ?? const [];
        final items = bundle.itemsBySeries[series.id] ?? const [];
        final stats = service.computeStats(
          series: series,
          volumes: volumes,
          items: items,
        );
        final ownedNums = <int>{};
        for (final item in items) {
          if (item.isWishlist || item.isSold) continue;
          for (final v in volumes) {
            if (v.id == item.volumeId) {
              ownedNums.add(v.volumeNumber.round());
            }
          }
        }
        map[BookSeriesNormalizer.mergeKey(series.name)] = _OwnedSeriesInfo(
          seriesId: series.id,
          owned: stats.ownedCount,
          total: stats.totalSlots,
          ownedVolumes: ownedNums,
        );
      }
      if (mounted) {
        setState(() {
          _ownedByKey
            ..clear()
            ..addAll(map);
        });
      }
    } catch (_) {}
  }

  BookSearchFilters get _filters => BookSearchFilters(
        titleQuery: _titleController.text,
        authorQuery: _authorController.text,
        publisherQuery: _publisherController.text,
      );

  BookSubcategory get _effectiveSub => _sub ?? BookSubcategory.other;

  int? get _volumeFilter {
    final fromField = int.tryParse(_volumeController.text.trim());
    if (fromField != null && fromField > 0) return fromField;
    return BookSeriesNormalizer.parseCatalogSearchQuery(
      _titleController.text,
    ).volumeNumber;
  }

  Future<void> _search() async {
    final filters = _filters;
    final rawTitle = filters.titleQuery.trim();
    final parsed = BookSeriesNormalizer.parseCatalogSearchQuery(rawTitle);
    final seriesQ = parsed.seriesQuery.trim().isNotEmpty
        ? parsed.seriesQuery.trim()
        : rawTitle;
    final volumeHint = _volumeFilter;
    final apiQuery = [
      seriesQ,
      if (volumeHint != null) 'Tome $volumeHint',
      filters.authorQuery.trim(),
    ].where((s) => s.isNotEmpty).join(' ');

    if (apiQuery.length < 2 && filters.publisherQuery.trim().length < 2) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Saisis au moins 2 caractères (titre ou auteur).'),
        ),
      );
      return;
    }

    setState(() {
      _loading = true;
      _searched = true;
      _showRecent = false;
    });

    final historyLabel = volumeHint != null && seriesQ.isNotEmpty
        ? '$seriesQ $volumeHint'
        : (rawTitle.isNotEmpty ? rawTitle : apiQuery);
    // ignore: unawaited_futures
    BookSearchHistory.add(historyLabel).then((list) {
      if (mounted) setState(() => _recent = list);
    });

    final searchFilters = BookSearchFilters(
      titleQuery: seriesQ,
      authorQuery: filters.authorQuery,
      publisherQuery: filters.publisherQuery,
    );

    const srcTimeout = Duration(seconds: 8);
    // Toujours sonder AniList/MangaDex (même onglet Roman) pour exclure les mangas.
    final wantMangaOfficial = seriesQ.length >= 2;
    final includeMangaUi =
        _sub == null || _sub == BookSubcategory.manga;

    // AniList + MangaDex + Google Books EN PARALLÈLE (≤4s / source).
    final mdFuture = wantMangaOfficial
        ? MangaDexService.searchManga(
            seriesQ,
            authorHint: filters.authorQuery.trim().isEmpty
                ? null
                : filters.authorQuery.trim(),
            limit: 3,
          ).timeout(srcTimeout, onTimeout: () => <MangaDexSeriesMeta>[])
        : Future.value(<MangaDexSeriesMeta>[]);
    final aniFuture = wantMangaOfficial
        ? AnilistMangaService.searchManga(seriesQ, limit: 3).timeout(
            srcTimeout,
            onTimeout: () => <AnilistMangaMeta>[],
          )
        : Future.value(<AnilistMangaMeta>[]);
    final gbQuery = apiQuery.length >= 2 ? apiQuery : filters.publisherQuery;
    final gbFuture = BookCatalogService.searchBooks(
      gbQuery,
      subcategory: _effectiveSub,
      filters: searchFilters,
    ).timeout(srcTimeout, onTimeout: () => <Map<String, String>>[]);

    final mdList = await mdFuture;
    final aniResults = await aniFuture;
    var raw = await gbFuture;
    // Les 3 futures tournent déjà en parallèle via démarrage avant await.

    final qKey = BookSeriesNormalizer.mergeKey(seriesQ);
    // Exact match AniList/MangaDex UNIQUEMENT (jamais Shinigami Boy Kim pour « vagabond »).
    MangaDexSeriesMeta? exactMd;
    String? exactAuthor;
    for (final md in mdList) {
      if (BookSeriesNormalizer.mergeKey(md.title) == qKey) {
        exactMd = md;
        exactAuthor = md.author;
        break;
      }
    }
    for (final ani in aniResults) {
      if (BookSeriesNormalizer.mergeKey(ani.title) == qKey) {
        exactAuthor ??= ani.author;
        break;
      }
    }
    if (mdList.isNotEmpty) {
      mdList.sort((a, b) {
        final ae = BookSeriesNormalizer.mergeKey(a.title) == qKey;
        final be = BookSeriesNormalizer.mergeKey(b.title) == qKey;
        if (ae != be) return ae ? -1 : 1;
        return (b.volumesPublished ?? 0).compareTo(a.volumesPublished ?? 0);
      });
    }
    // Série principale = exact match, sinon 1er MD trié.
    MangaDexSeriesMeta? primaryMangaDex =
        exactMd ?? (mdList.isNotEmpty ? mdList.first : null);

    // Même méthode que book_series_service : lookupManga + /cover (Vagabond 37).
    // Le timeout parallèle peut renvoyer une liste vide / pauvre → force ici.
    if (wantMangaOfficial && seriesQ.length >= 2) {
      final coverN = primaryMangaDex?.coverByVolume.length ?? 0;
      final pubN = primaryMangaDex?.volumesPublished ?? 0;
      final needForce = primaryMangaDex == null ||
          BookSeriesNormalizer.mergeKey(primaryMangaDex.title) != qKey ||
          coverN < 8 ||
          (pubN > 0 && coverN + 2 < pubN);
      if (needForce) {
        try {
          final looked = await MangaDexService.lookupManga(
            seriesQ,
            authorHint: filters.authorQuery.trim().isEmpty
                ? exactAuthor
                : filters.authorQuery.trim(),
          ).timeout(const Duration(seconds: 12));
          if (looked != null &&
              BookSeriesNormalizer.mergeKey(looked.title) == qKey) {
            primaryMangaDex = looked;
            exactMd = looked;
            exactAuthor ??= looked.author;
            final idx = mdList.indexWhere((m) => m.id == looked.id);
            if (idx >= 0) {
              mdList[idx] = looked;
            } else {
              mdList.insert(0, looked);
            }
          } else if (primaryMangaDex != null &&
              BookSeriesNormalizer.mergeKey(primaryMangaDex.title) == qKey &&
              primaryMangaDex.coverByVolume.length < 5) {
            final covers =
                await MangaDexService.fetchAllCovers(primaryMangaDex.id)
                    .timeout(
              const Duration(seconds: 8),
              onTimeout: () => primaryMangaDex!.coverByVolume,
            );
            if (covers.isNotEmpty) {
              final coverMax = covers.keys.reduce((a, b) => a > b ? a : b);
              final vols = [
                primaryMangaDex.volumesPublished ?? 0,
                coverMax,
              ].reduce((a, b) => a > b ? a : b);
              primaryMangaDex = MangaDexSeriesMeta(
                id: primaryMangaDex.id,
                title: primaryMangaDex.title,
                author: primaryMangaDex.author ?? exactAuthor,
                volumesPublished: vols > 0 ? vols : null,
                coverByVolume: covers,
                seriesCoverUrl: covers[1] ?? primaryMangaDex.seriesCoverUrl,
              );
              exactMd = primaryMangaDex;
              final enrichedMd = primaryMangaDex;
              final i = mdList.indexWhere((m) => m.id == enrichedMd.id);
              if (i >= 0) mdList[i] = enrichedMd;
            }
          }
        } catch (_) {}
      }
    }

    // GB ciblée séquentielle : seulement si la 1ʳᵉ passe n'a aucun tome de la série.
    final hasSeriesTome = raw.any((h) {
      final title = h['title'] ?? '';
      return BookSeriesNormalizer.hitBelongsToSeries(title, seriesQ) &&
          BookTitleParser.extractVolumeNumberStrict(title) != null;
    });
    if (!hasSeriesTome &&
        seriesQ.length >= 2 &&
        (exactMd != null ||
            (exactAuthor != null && exactAuthor.trim().isNotEmpty))) {
      final authorParts =
          (exactAuthor ?? exactMd?.author ?? '').trim().split(RegExp(r'\s+'));
      final authorLast = authorParts.isNotEmpty ? authorParts.last : '';
      final targetedQueries = <String>[
        if (authorLast.length >= 2) '"$seriesQ" $authorLast',
        if (wantMangaOfficial) '"$seriesQ" Tome',
        '"$seriesQ"',
      ];
      try {
        for (final targeted in targetedQueries) {
          final extra = await GoogleBooksService.search(
            targeted,
            maxResults: 25,
            langRestrict: 'fr',
          ).timeout(srcTimeout, onTimeout: () => <Map<String, String>>[]);
          if (extra.isEmpty) continue;
          final seen = {for (final r in raw) (r['title'] ?? '').toLowerCase()};
          for (final h in extra) {
            final t = (h['title'] ?? '').toLowerCase();
            if (t.isEmpty || seen.contains(t)) continue;
            seen.add(t);
            raw.add(h);
          }
          break;
        }
      } catch (_) {}
    }

    // Fusionne AniList + MangaDex → bannières officielles Manga.
    final officialBanners = <SeriesBannerCandidate>[];
    final byKey = <String, SeriesBannerCandidate>{};
    for (final md in mdList) {
      if (!md.isAsianOrigin) continue;
      final key = BookSeriesNormalizer.mergeKey(md.title);
      final vols = md.volumesPublished ?? 0;
      final coverMax = md.coverByVolume.isEmpty
          ? 0
          : md.coverByVolume.keys.reduce((a, b) => a > b ? a : b);
      final count = [vols, coverMax].reduce((a, b) => a > b ? a : b);
      byKey[key] = SeriesBannerCandidate(
        name: md.title,
        volumeCount: count > 0 ? count : 0,
        coversByVolume: Map<int, String>.from(md.coverByVolume),
        detectedSubcategory: BookSubcategory.manga,
        author: md.author,
        coverUrl: md.seriesCoverUrl ?? md.coverByVolume[1],
        fromAnilist: true,
      );
    }
    for (final ani in aniResults) {
      if (!ani.isAsianOrigin) continue;
      final key = BookSeriesNormalizer.mergeKey(ani.title);
      final existing = byKey[key];
      final mdVols = existing?.volumeCount ?? 0;
      final aniVols = ani.volumes ?? 0;
      final coverMax = existing == null || existing.coversByVolume.isEmpty
          ? 0
          : existing.coversByVolume.keys.reduce((a, b) => a > b ? a : b);
      final count =
          [aniVols, mdVols, coverMax].reduce((a, b) => a > b ? a : b);
      final covers = <int, String>{
        ...?existing?.coversByVolume,
        if (ani.coverUrl != null && ani.coverUrl!.isNotEmpty)
          1: existing?.coversByVolume[1] ?? ani.coverUrl!,
      };
      byKey[key] = SeriesBannerCandidate(
        name: existing?.name ?? ani.title,
        volumeCount: count,
        coversByVolume: covers,
        detectedSubcategory: BookSubcategory.manga,
        author: BookSeriesNormalizer.preferRicherAuthor(
          existing?.author,
          ani.author,
        ),
        coverUrl: existing?.coverUrl ?? ani.coverUrl ?? covers[1],
        fromAnilist: true,
      );
    }
    // Exact match query en tête des bannières officielles.
    final qBannerKey = BookSeriesNormalizer.mergeKey(seriesQ);
    final officialSorted = byKey.values.toList()
      ..sort((a, b) {
        final ae = BookSeriesNormalizer.mergeKey(a.name) == qBannerKey;
        final be = BookSeriesNormalizer.mergeKey(b.name) == qBannerKey;
        if (ae != be) return ae ? -1 : 1;
        return b.volumeCount.compareTo(a.volumeCount);
      });
    for (final e in officialSorted) {
      if (e.volumeCount < 1 && e.coversByVolume.isEmpty) continue;
      officialBanners.add(
        SeriesBannerCandidate(
          name: e.name,
          volumeCount: e.volumeCount > 0
              ? e.volumeCount
              : (e.coversByVolume.keys.isEmpty
                  ? 0
                  : e.coversByVolume.keys.reduce((a, b) => a > b ? a : b)),
          coversByVolume: e.coversByVolume,
          detectedSubcategory: BookSubcategory.manga,
          author: e.author,
          coverUrl: e.coverUrl,
          fromAnilist: true,
        ),
      );
    }

    final withPhotos = await BookCatalogService.enrichAuthorPhotos(raw)
        .timeout(srcTimeout, onTimeout: () => raw);
    var enriched = BookIntelligenceService.enrichAndRank(
      withPhotos,
      subcategory: _effectiveSub,
      filters: searchFilters,
    );
    if (enriched.isEmpty && withPhotos.isNotEmpty) {
      enriched = BookIntelligenceService.sortByVolumeThenScore(
        BookIntelligenceService.dedupeBySeriesVolume(
          withPhotos
              .map(
                (h) => BookIntelligenceService.enrichSingle(h, _effectiveSub),
              )
              .toList(),
        ),
      );
    }

    // RÉCONCILIATION : hits GB Glénat (Berserk) → Manga si AniList/MD match.
    final officialMergeKeysEarly = {
      for (final o in officialBanners) BookSeriesNormalizer.mergeKey(o.name),
    };
    enriched = BookIntelligenceService.forceMangaForOfficialSeries(
      enriched,
      officialMergeKeysEarly,
    );

    // Manga confirmé (Pluto, Monster…) : jamais dans l’onglet Roman / BD / Comics.
    if (!includeMangaUi) {
      enriched = enriched.where((h) {
        if (h.detectedSubcategory == BookSubcategory.manga) return false;
        final sn = h.parsed.seriesName ?? h.displayTitle;
        return !officialMergeKeysEarly
            .contains(BookSeriesNormalizer.mergeKey(sn));
      }).toList();
      officialBanners.clear();
    }

    // Série officielle exacte → filtre strict « Tomes reliés » (pas Crooked Kingdom).
    final primarySeries = officialBanners.isNotEmpty
        ? officialBanners.first.name
        : seriesQ;
    final hasExactOfficial = officialBanners.any(
      (b) => BookSeriesNormalizer.namesMatch(b.name, seriesQ),
    );
    if (hasExactOfficial) {
      String? bannerAuthor = exactAuthor;
      for (final b in officialBanners) {
        if (BookSeriesNormalizer.mergeKey(b.name) !=
            BookSeriesNormalizer.mergeKey(primarySeries)) {
          continue;
        }
        if (b.author != null && b.author!.trim().isNotEmpty) {
          bannerAuthor = b.author;
          break;
        }
      }
      enriched = enriched.where((h) {
        final title = h.raw['title'] ?? h.displayTitle;
        if (BookSeriesNormalizer.normalizeKey(title) ==
            BookSeriesNormalizer.normalizeKey(seriesQ)) {
          return true;
        }
        if (!BookSeriesNormalizer.hitBelongsToSeries(title, primarySeries)) {
          return false;
        }
        final src = (h.raw['source'] ?? '').toLowerCase();
        if (src.contains('mangadex') || src.contains('anilist')) return true;
        if (bannerAuthor == null || bannerAuthor.trim().isEmpty) return true;
        if (h.author == null || h.author!.trim().isEmpty) return false;
        return BookSeriesNormalizer.authorsMatch(bannerAuthor, h.author);
      }).toList();
    }

    // Anti-US : « Vol. N » toujours ; EN GB/iTunes seulement si des FR existent.
    final hasFrHit = enriched.any(
      (h) => BookVfEdition.isFrenchLanguage(h.raw['language']),
    );
    enriched = enriched.where((h) {
      final title = h.raw['title'] ?? h.displayTitle;
      return BookVfEdition.keepInSearchResults(
        title: title,
        language: h.raw['language'],
        source: h.raw['source'],
        frenchResultsPresent: hasFrHit,
      );
    }).toList();

    // MangaDex : fill covers manquantes + suite JP — SANS iTunes tome-par-tome.
    if (includeMangaUi && primaryMangaDex != null) {
      final md = primaryMangaDex;
      final mdAuthor = md.author ?? exactAuthor;
      final frVols = <int>{
        for (final h in enriched)
          if (h.parsed.volumeNumber != null &&
              BookSeriesNormalizer.mergeKey(
                    h.parsed.seriesName ?? h.displayTitle,
                  ) ==
                  BookSeriesNormalizer.mergeKey(md.title) &&
              (mdAuthor == null ||
                  mdAuthor.trim().isEmpty ||
                  BookSeriesNormalizer.authorMatchesExpected(
                    h.author,
                    mdAuthor,
                  )))
            h.parsed.volumeNumber!.round(),
      };
      final maxFr = frVols.isEmpty ? 0 : frVols.reduce((a, b) => a > b ? a : b);

      for (var i = 0; i < enriched.length; i++) {
        final h = enriched[i];
        final n = h.parsed.volumeNumber?.round();
        if (n == null) continue;
        final seriesKey = BookSeriesNormalizer.mergeKey(
          h.parsed.seriesName ?? h.displayTitle,
        );
        if (seriesKey != BookSeriesNormalizer.mergeKey(md.title)) continue;
        final mdCover = md.coverByVolume[n];
        String? cover = h.imageUrl;
        var source = h.raw['source'] ?? 'google_books';
        if ((cover == null || cover.isEmpty) &&
            mdCover != null &&
            mdCover.trim().isNotEmpty) {
          // Stocker l'URL MangaDex brute (.512.jpg) — wsrv au display.
          cover = mdCover;
          source = 'mangadex';
        }
        if (cover != null &&
            cover.isNotEmpty &&
            (h.imageUrl == null || h.imageUrl!.isEmpty || h.imageUrl != cover)) {
          final rawHit = Map<String, String>.from(h.raw);
          rawHit['image_url'] = cover;
          rawHit['source'] = source;
          enriched[i] = EnrichedBookHit(
            raw: rawHit,
            parsed: h.parsed,
            displayTitle: h.displayTitle,
            author: h.author ?? md.author,
            publisher: h.publisher,
            estimatedTotalVolumes: h.estimatedTotalVolumes,
            score: h.score,
            detectedSubcategory: BookSubcategory.manga,
          );
        }
      }

      // Suite japonaise MangaDex au-delà du dernier tome VF (ex. T12 / T37).
      final present = <int>{
        for (final h in enriched)
          if (h.parsed.volumeNumber != null &&
              BookSeriesNormalizer.mergeKey(
                    h.parsed.seriesName ?? h.displayTitle,
                  ) ==
                  BookSeriesNormalizer.mergeKey(md.title) &&
              (mdAuthor == null ||
                  mdAuthor.trim().isEmpty ||
                  BookSeriesNormalizer.authorMatchesExpected(
                    h.author,
                    mdAuthor,
                  ) ||
                  (h.raw['source'] ?? '').toLowerCase().contains('mangadex')))
            h.parsed.volumeNumber!.round(),
      };
      final mdMax = md.volumesPublished ??
          (md.coverByVolume.isEmpty
              ? 0
              : md.coverByVolume.keys.reduce((a, b) => a > b ? a : b));
      // Remplit aussi les trous VF manquants (covers MD) pour 1..maxFr.
      for (var n = 1; n <= mdMax; n++) {
        if (present.contains(n)) continue;
        final mdCover = md.coverByVolume[n];
        if (mdCover == null || mdCover.trim().isEmpty) continue;
        enriched.add(
          EnrichedBookHit(
            raw: {
              'title': '${md.title} - Tome $n',
              'series_title': md.title,
              'series_volume': '$n',
              if (md.author != null) 'author': md.author!,
              'image_url': mdCover,
              'source': 'mangadex',
            },
            parsed: BookSeriesNormalizer.parse('${md.title} - Tome $n'),
            displayTitle: '${md.title} - Tome $n',
            author: md.author,
            score: (maxFr >= 1 && n <= maxFr) ? 12000.0 - n : 5000.0 - n,
            estimatedTotalVolumes: mdMax,
            detectedSubcategory: BookSubcategory.manga,
          ),
        );
        present.add(n);
      }

      // Met à jour le compte bannière officielle avec max VF + MD.
      final vfHitsMax = present.isEmpty
          ? 0
          : present.reduce((a, b) => a > b ? a : b);
      for (var i = 0; i < officialBanners.length; i++) {
        final b = officialBanners[i];
        if (BookSeriesNormalizer.mergeKey(b.name) !=
            BookSeriesNormalizer.mergeKey(md.title)) {
          continue;
        }
        final count = [
          b.volumeCount,
          mdMax,
          vfHitsMax,
        ].reduce((a, b) => a > b ? a : b);
        if (count > b.volumeCount) {
          officialBanners[i] = SeriesBannerCandidate(
            name: b.name,
            volumeCount: count,
            coversByVolume: b.coversByVolume,
            publishedDatesByVolume: b.publishedDatesByVolume,
            detectedSubcategory: BookSubcategory.manga,
            author: b.author,
            coverUrl: b.coverUrl,
            fromAnilist: true,
          );
        }
      }

      final qKey = BookSeriesNormalizer.normalizeKey(seriesQ);
      enriched.sort((a, b) {
        final ar = BookIntelligenceService.exactSeriesRank(a, qKey);
        final br = BookIntelligenceService.exactSeriesRank(b, qKey);
        if (ar != br) return ar.compareTo(br);
        final av = a.parsed.volumeNumber?.round() ?? 9999;
        final bv = b.parsed.volumeNumber?.round() ?? 9999;
        if (volumeHint != null) {
          final aHit = av == volumeHint ? 0 : 1;
          final bHit = bv == volumeHint ? 0 : 1;
          if (aHit != bHit) return aHit.compareTo(bHit);
        }
        return av.compareTo(bv);
      });
    }

    if (_sub != null) {
      enriched = enriched.where((h) {
        final det = h.detectedSubcategory ??
            BookSeriesNormalizer.detectSubcategory(
              seriesName: h.parsed.seriesName,
              title: h.displayTitle,
              publisher: h.publisher,
            );
        return det == null || det == _sub;
      }).toList();
    }

    var banners = BookIntelligenceService.extractSeriesBanners(
      enriched,
      query: seriesQ.isNotEmpty ? seriesQ : rawTitle,
      subcategory: _effectiveSub,
    );
    if (_sub != null) {
      banners = banners.where((b) {
        final det = b.detectedSubcategory ??
            BookSeriesNormalizer.detectSubcategory(seriesName: b.name);
        return det == null || det == _sub;
      }).toList();
    }

    // Officiel (AniList/MangaDex) en tête, puis écrasé par la grille VF.
    final officialMergeKeys = {
      for (final o in officialBanners) BookSeriesNormalizer.mergeKey(o.name),
    };
    final mergedBanners = <SeriesBannerCandidate>[];
    final seenKeys = <String>{};
    for (final b in [...officialBanners, ...banners]) {
      final mergeKey = BookSeriesNormalizer.mergeKey(b.name);
      final fromOfficial = b.fromAnilist || officialMergeKeys.contains(mergeKey);
      final det = fromOfficial
          ? BookSubcategory.manga
          : (b.detectedSubcategory ??
              BookSeriesNormalizer.detectSubcategory(seriesName: b.name) ??
              BookSubcategory.manga);
      final key = fromOfficial
          ? 'official|$mergeKey'
          : BookSeriesNormalizer.seriesSubcategoryKey(b.name, det);
      if (fromOfficial && seenKeys.contains('official|$mergeKey')) continue;
      if (!seenKeys.add(key)) continue;
      if (!b.fromAnilist && b.volumeCount < 1) continue;

      // Hits VF de la grille = source de vérité (covers, dates, max tome).
      final vf = vfCatalogFromHits(enriched, b.name);
      var count = b.volumeCount;
      final covers = Map<int, String>.from(b.coversByVolume);
      final dates = Map<int, String>.from(b.publishedDatesByVolume);

      if (vf.maxVol >= 1) {
        // VF écrase 1..maxVF ; conserve la suite JP MangaDex au-delà.
        for (final e in vf.covers.entries) {
          covers[e.key] = e.value;
        }
        for (final e in vf.dates.entries) {
          dates[e.key] = e.value;
        }
        final coverMax = covers.isEmpty
            ? vf.maxVol
            : covers.keys.reduce((a, b) => a > b ? a : b);
        count = [vf.maxVol, count, coverMax].reduce((a, b) => a > b ? a : b);
        // BD / Comics : le nombre de tomes reliés VF (Tome 1..N), pas les issues US.
        if (det != BookSubcategory.manga) {
          count = vf.maxVol;
          covers.removeWhere((k, _) => k > vf.maxVol);
        }
      } else {
        for (final o in officialBanners) {
          if (BookSeriesNormalizer.mergeKey(o.name) == mergeKey) {
            if (o.volumeCount > count) count = o.volumeCount;
          }
        }
      }
      // Jamais « 1 tomes parus » à côté de « (0/37) » : max avec la collection.
      final ownedInfo = _ownedByKey[mergeKey];
      if (ownedInfo != null && ownedInfo.total > count) {
        count = ownedInfo.total;
      }
      if (count < 1) continue;

      // Miniature bannière = Tome 1 VF en priorité absolue.
      final t1Vf = covers[1];
      final coverUrl = (t1Vf != null &&
              t1Vf.isNotEmpty &&
              !t1Vf.contains('mangadex'))
          ? t1Vf
          : (t1Vf ?? b.coverUrl ?? covers[1]);

      mergedBanners.add(
        SeriesBannerCandidate(
          name: BookSeriesNormalizer.displaySeriesName(b.name),
          volumeCount: count,
          coversByVolume: covers,
          publishedDatesByVolume: dates,
          detectedSubcategory: det,
          author: b.author,
          coverUrl: coverUrl,
          fromAnilist: fromOfficial,
        ),
      );
    }

    // Doublon Manga d'une BD / Comics occidentale déjà riche (≥ 3 tomes VF).
    final westernKeys = <String>{
      for (final b in mergedBanners)
        if ((b.detectedSubcategory == BookSubcategory.bd ||
                b.detectedSubcategory == BookSubcategory.comics) &&
            b.volumeCount >= 3)
          BookSeriesNormalizer.normalizeSeriesKey(b.name),
    };
    if (westernKeys.isNotEmpty) {
      mergedBanners.removeWhere((b) {
        final mangaBanner =
            b.fromAnilist || b.detectedSubcategory == BookSubcategory.manga;
        if (!mangaBanner) return false;
        return westernKeys
            .contains(BookSeriesNormalizer.normalizeSeriesKey(b.name));
      });
    }

    // Exact match query toujours en 1re bannière.
    // Une adaptation manga d'un seul tome ne passe pas devant la saga.
    final qSort = BookSeriesNormalizer.normalizeKey(seriesQ);
    mergedBanners.sort((a, b) {
      final ak = BookSeriesNormalizer.normalizeKey(a.name);
      final bk = BookSeriesNormalizer.normalizeKey(b.name);
      final aExact = qSort.isNotEmpty && ak == qSort;
      final bExact = qSort.isNotEmpty && bk == qSort;
      if (aExact != bExact) return aExact ? -1 : 1;
      final aThin = a.fromAnilist && a.volumeCount <= 2;
      final bThin = b.fromAnilist && b.volumeCount <= 2;
      if (aThin != bThin) return aThin ? 1 : -1;
      if (a.fromAnilist != b.fromAnilist) return a.fromAnilist ? -1 : 1;
      return b.volumeCount.compareTo(a.volumeCount);
    });

    // Grille = série principale (exact query) uniquement : pas d'homonymes
    // ni d'intégrales mélangées aux tomes standard.
    if (mergedBanners.isNotEmpty) {
      final primary = mergedBanners.first;
      final primaryKey = BookSeriesNormalizer.mergeKey(primary.name);
      final qMatch = qSort.isNotEmpty &&
          (primaryKey == qSort ||
              BookSeriesNormalizer.normalizeKey(primary.name) == qSort ||
              BookSeriesNormalizer.textMentionsSeries(primary.name, seriesQ));
      final thinManga =
          primary.fromAnilist && primary.volumeCount <= 2;
      if (qMatch && !thinManga) {
        enriched = enriched.where((h) {
          final title = h.raw['title'] ?? h.displayTitle;
          if (BookSeriesNormalizer.normalizeKey(title) == qSort) return true;
          if (!BookSeriesNormalizer.hitBelongsToSeries(title, primary.name)) {
            return false;
          }
          if (primary.author != null &&
              primary.author!.trim().isNotEmpty &&
              h.author != null &&
              h.author!.trim().isNotEmpty &&
              !(h.raw['source'] ?? '').toLowerCase().contains('mangadex')) {
            return BookSeriesNormalizer.authorsMatch(primary.author, h.author);
          }
          return true;
        }).toList();
      }
    }

    final qLower = seriesQ.toLowerCase().trim();
    if (filters.authorQuery.trim().isEmpty && qLower.length >= 3) {
      final leads = <String>[];
      void consider(EnrichedBookHit h, {required bool first}) {
        final title = h.raw['title'] ?? h.displayTitle;
        final mentioned = BookSeriesNormalizer.textMentionsSeries(
              title,
              seriesQ,
            ) ||
            BookSeriesNormalizer.normalizeKey(title) ==
                BookSeriesNormalizer.normalizeKey(seriesQ);
        if (!mentioned) return;
        final lead = BookSeriesNormalizer.leadAuthorName(h.author);
        if (lead == null || leads.contains(lead)) return;
        if (first) {
          leads.insert(0, lead);
        } else {
          leads.add(lead);
        }
      }

      for (final h in enriched) {
        final manga = h.detectedSubcategory == BookSubcategory.manga ||
            (h.raw['source'] ?? '').toLowerCase().contains('anilist');
        consider(h, first: !manga);
      }
      final seen = {
        for (final h in enriched) (h.raw['title'] ?? h.displayTitle).toLowerCase(),
      };
      for (final leadAuthor in leads.take(2)) {
        try {
          final more = await ItunesBooksService.search(
            '$seriesQ $leadAuthor',
            limit: 50,
            allowAudiobook: _effectiveSub == BookSubcategory.novel,
          ).timeout(srcTimeout, onTimeout: () => <Map<String, String>>[]);
          final extra = more
              .map(
                (h) => BookIntelligenceService.enrichSingle(
                  h,
                  _effectiveSub,
                  queryHint: seriesQ,
                ),
              )
              .toList();
          for (final h in extra) {
            if (!BookSeriesNormalizer.authorsMatch(h.author, leadAuthor)) {
              continue;
            }
            final title = h.raw['title'] ?? h.displayTitle;
            if (BookTitleParser.isCompanionOrStudyTitle(title) ||
                BookVfEdition.isRejectedCatalogTitle(
                  title,
                  subtitle: h.raw['subtitle'],
                  author: h.author,
                  publisher: h.publisher,
                )) {
              continue;
            }
            final desc = h.raw['description'] ?? '';
            final inTitle = BookSeriesNormalizer.queryWordsMatchIdentity(
              query: seriesQ,
              title: title,
              subtitle: h.raw['subtitle'],
              collectionName: h.raw['collection_name'],
              seriesTitle: h.raw['series_title'],
            );
            final cited = BookSeriesNormalizer.textMentionsSeries(
                  desc,
                  seriesQ,
                ) &&
                BookSeriesNormalizer.titleSharesQueryWord(seriesQ, title);
            if (!inTitle && !cited) continue;
            if (!seen.add(title.toLowerCase())) continue;
            enriched.add(h);
          }
        } catch (_) {}
      }
    }
    if (qLower.length >= 3) {
      enriched.sort((a, b) {
        int bucket(EnrichedBookHit h) {
          final title = h.raw['title'] ?? h.displayTitle;
          if (BookSeriesNormalizer.normalizeKey(title) ==
              BookSeriesNormalizer.normalizeKey(seriesQ)) {
            return 0;
          }
          if (BookSeriesNormalizer.queryWordsMatchIdentity(
            query: seriesQ,
            title: title,
            subtitle: h.raw['subtitle'],
            collectionName: h.raw['collection_name'],
            seriesTitle: h.raw['series_title'] ?? h.parsed.seriesName,
          )) {
            return 1;
          }
          return 2;
        }

        final exact = bucket(a).compareTo(bucket(b));
        if (exact != 0) return exact;
        int unitRank(EnrichedBookHit h) {
          final title = (h.raw['title'] ?? h.displayTitle).toLowerCase();
          final unit = h.parsed.volumeNumber == null;
          if (unit && title.contains(qLower)) return 0;
          return 1;
        }

        final c = unitRank(a).compareTo(unitRank(b));
        if (c != 0) return c;
        final va = a.parsed.volumeNumber;
        final vb = b.parsed.volumeNumber;
        if (va != null && vb != null && (va - vb).abs() > 0.01) {
          return va.compareTo(vb);
        }
        return b.score.compareTo(a.score);
      });
    }

    if (!mounted) return;
    setState(() {
      _hits = enriched;
      _banners = mergedBanners;
      _loading = false;
    });
  }

  Future<void> _updateSeriesFromBanner(
    SeriesBannerCandidate banner,
    _OwnedSeriesInfo owned,
  ) async {
    final key = BookSeriesNormalizer.mergeKey(banner.name);
    if (_updatingSeriesKeys.contains(key)) return;
    setState(() => _updatingSeriesKeys.add(key));
    try {
      final service = BookSeriesService();
      final series = await service.fetchSeriesById(owned.seriesId);
      if (!mounted) return;
      if (series == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Série introuvable')),
        );
        return;
      }
      final result = await service.resyncPublications(
        series,
        force: true,
        catalogCountHint: banner.volumeCount,
        coversHint: banner.coversByVolume,
        datesHint: banner.publishedDatesByVolume,
      );
      if (!mounted) return;
      await _loadOwnedIndex();
      if (!mounted) return;
      final added = result.addedVolumeCount > 0
          ? result.addedVolumeCount
          : (result.plan.nextTotal - result.plan.previousTotal);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(bookSeriesResyncSnackLabel(added, silent: false)),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Erreur: $e')),
      );
    } finally {
      if (mounted) {
        setState(() => _updatingSeriesKeys.remove(key));
      }
    }
  }

  Future<void> _addSeries(SeriesBannerCandidate banner) async {
    // AniList / MangaDex → toujours Manga.
    final preferred = banner.fromAnilist
        ? BookSubcategory.manga
        : (banner.detectedSubcategory ??
            BookSeriesNormalizer.detectSubcategory(seriesName: banner.name) ??
            _effectiveSub);
    // Clé = nom normalisé seul (pas auteur / sous-catégorie).
    final key = BookSeriesNormalizer.mergeKey(banner.name);
    if (_addedSeriesKeys.contains(key) || _ownedFor(banner.name) != null) {
      return;
    }

    final cb = widget.onAddSeries;
    if (cb != null) {
      try {
        final ok = await cb(
          banner.name,
          preferred,
          volumeCount: banner.volumeCount,
          coversByVolume: banner.coversByVolume,
          publishedDatesByVolume: banner.publishedDatesByVolume,
          author: banner.author,
        );
        if (!mounted) return;
        if (!ok) return;
        setState(() => _addedSeriesKeys.add(key));
        await _loadOwnedIndex();
      } catch (e) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erreur: $e')),
        );
      }
      return;
    }
    _select(
      EnrichedBookHit(
        raw: {
          'title': banner.name,
          'series_title': banner.name,
          'estimated_volumes': '${banner.volumeCount}',
          if (banner.author != null) 'author': banner.author!,
          if (banner.coversByVolume[1] != null)
            'image_url': banner.coversByVolume[1]!,
          'volume_covers_json': banner.coversByVolume.entries
              .map((e) => '${e.key}:${e.value}')
              .join('|'),
          if (banner.publishedDatesByVolume.isNotEmpty)
            'volume_dates_json': banner.publishedDatesByVolume.entries
                .map((e) => '${e.key}:${e.value}')
                .join('|'),
        },
        parsed: BookSeriesNormalizer.parse(banner.name),
        displayTitle: banner.name,
        score: 999,
        estimatedTotalVolumes: banner.volumeCount,
        author: banner.author,
      ),
    );
  }

  Future<void> _promptQuickVolume(
    EnrichedBookHit hit,
    int volumeNumber, {
    bool numbered = true,
  }) async {
    final seriesName = hit.parsed.seriesName ?? hit.displayTitle;
    final sub = hit.detectedSubcategory ??
        BookSeriesNormalizer.detectSubcategory(
          seriesName: hit.parsed.seriesName,
          title: hit.displayTitle,
          publisher: hit.publisher,
        ) ??
        _effectiveSub;
    final cover = hit.imageUrl;
    final choice = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF1E293B),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) {
        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: cover != null && cover.isNotEmpty
                    ? Image.network(
                        coverUrlForWeb(cover),
                        height: 180,
                        width: 128,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => const SizedBox(
                          height: 180,
                          width: 128,
                          child: Center(
                            child: Text('📚', style: TextStyle(fontSize: 40)),
                          ),
                        ),
                      )
                    : const SizedBox(
                        height: 180,
                        width: 128,
                        child: Center(
                          child: Text('📚', style: TextStyle(fontSize: 40)),
                        ),
                      ),
              ),
              const SizedBox(height: 12),
              Text(
                numbered ? '$seriesName — Tome $volumeNumber' : hit.displayTitle,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w800,
                  fontSize: 16,
                ),
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF10B981),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  onPressed: () => Navigator.pop(ctx, false),
                  child: const Text('✓ Ajouter à ma collection (Possédé)'),
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF7C3AED),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  onPressed: () => Navigator.pop(ctx, true),
                  child: const Text('♡ Ajouter à ma Wishlist'),
                ),
              ),
            ],
          ),
        );
      },
    );
    if (choice == null || !mounted) return;
    final quick = widget.onQuickAddVolume;
    if (quick != null) {
      await quick(
        seriesName: seriesName,
        subcategory: sub,
        volumeNumber: volumeNumber,
        title: hit.displayTitle,
        coverUrl: cover,
        author: hit.author,
        wishlist: choice,
      );
      return;
    }
    _select(hit);
  }

  void _select(EnrichedBookHit hit) {
    final callback = widget.onBookSelected;
    final sub = hit.detectedSubcategory ??
        BookSeriesNormalizer.detectSubcategory(
          seriesName: hit.parsed.seriesName,
          title: hit.displayTitle,
          publisher: hit.publisher,
        ) ??
        _effectiveSub;
    final raw = Map<String, String>.from(hit.raw);
    final seriesKey = BookSeriesNormalizer.mergeKey(
      hit.parsed.seriesName ?? hit.displayTitle,
    );
    SeriesBannerCandidate? banner;
    for (final b in _banners) {
      if (BookSeriesNormalizer.mergeKey(b.name) == seriesKey) {
        banner = b;
        break;
      }
    }
    // Toujours le total VF de la bannière (ex. 11), jamais seulement le tome X.
    final estimated = banner?.volumeCount ?? hit.estimatedTotalVolumes;
    if (estimated != null && estimated > 0) {
      raw['estimated_volumes'] = '$estimated';
    }
    final covers = banner?.coversByVolume;
    if (covers != null && covers.isNotEmpty) {
      raw['volume_covers_json'] =
          covers.entries.map((e) => '${e.key}:${e.value}').join('|');
      if ((raw['image_url'] ?? '').isEmpty && covers[1] != null) {
        raw['image_url'] = covers[1]!;
      }
    }
    final dates = banner?.publishedDatesByVolume;
    if (dates != null && dates.isNotEmpty) {
      raw['volume_dates_json'] =
          dates.entries.map((e) => '${e.key}:${e.value}').join('|');
    }
    if (callback != null) {
      callback(raw, sub);
      return;
    }
    Navigator.pop(context, (raw, sub));
  }

  String _subBadge(BookSubcategory? sub) {
    if (sub == null) return '';
    return switch (sub) {
      BookSubcategory.manga => '⛩️ Manga',
      BookSubcategory.bd => '💬 BD',
      BookSubcategory.comics => '🦸 Comics',
      BookSubcategory.novel => '📖 Roman',
      _ => sub.label,
    };
  }

  _OwnedSeriesInfo? _ownedFor(String name) =>
      _ownedByKey[BookSeriesNormalizer.mergeKey(name)];

  Widget _filterChip({
    required String label,
    String? emoji,
    required bool selected,
    required VoidCallback onTap,
  }) {
    final fg = selected ? Colors.white : null;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: FilterChip(
        avatar: emoji != null
            ? Text(emoji, style: TextStyle(color: fg, fontSize: 14))
            : null,
        label: Text(
          label,
          style: TextStyle(
            color: fg,
            fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
          ),
        ),
        selected: selected,
        selectedColor: _accent,
        checkmarkColor: Colors.white,
        showCheckmark: false,
        backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest,
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
        labelPadding: const EdgeInsets.only(left: 2, right: 8),
        side: BorderSide(
          color: selected
              ? _accent
              : Theme.of(context).colorScheme.outlineVariant,
        ),
        onSelected: (_) => onTap(),
      ),
    );
  }

  Widget _buildRecentPills() {
    if (_recent.isEmpty || !_showRecent || _titleController.text.trim().isNotEmpty) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '🕘 Recherches récentes',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final q in _recent.take(8))
                InputChip(
                  label: Text(q, style: const TextStyle(fontSize: 12)),
                  onPressed: () {
                    _titleController.text = q;
                    final parsed =
                        BookSeriesNormalizer.parseCatalogSearchQuery(q);
                    if (parsed.volumeNumber != null) {
                      _volumeController.text = '${parsed.volumeNumber}';
                      _titleController.text = parsed.seriesQuery;
                    }
                    _search();
                  },
                  onDeleted: () async {
                    final list = await BookSearchHistory.remove(q);
                    if (mounted) setState(() => _recent = list);
                  },
                  deleteIconColor: Colors.grey,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  visualDensity: VisualDensity.compact,
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildFilters() {
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 920),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    _filterChip(
                      label: 'Tous',
                      selected: _sub == null,
                      onTap: () {
                        setState(() => _sub = null);
                        if (_searched) _search();
                      },
                    ),
                    for (final s in BookSubcategory.filterChips)
                      _filterChip(
                        label: s.label,
                        emoji: s.filterEmoji,
                        selected: _sub == s,
                        onTap: () {
                          setState(() => _sub = s);
                          if (_searched) _search();
                        },
                      ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _titleController,
                      focusNode: _titleFocus,
                      textInputAction: TextInputAction.search,
                      onChanged: (v) {
                        if (v.trim().isEmpty) {
                          setState(() => _showRecent = true);
                        }
                      },
                      onSubmitted: (_) => _search(),
                      decoration: const InputDecoration(
                        hintText: 'Rechercher un titre, une série...',
                        isDense: true,
                        prefixIcon: Icon(Icons.menu_book_outlined, size: 20),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    onPressed: _loading ? null : _search,
                    icon: _loading
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.search),
                  ),
                ],
              ),
            ),
            _buildRecentPills(),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _authorController,
                      decoration: const InputDecoration(
                        hintText: 'Auteur',
                        isDense: true,
                        prefixIcon: Icon(Icons.person_outline, size: 20),
                      ),
                      onSubmitted: (_) => _search(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _publisherController,
                      decoration: const InputDecoration(
                        hintText: 'Éditeur',
                        isDense: true,
                        prefixIcon: Icon(Icons.business_outlined, size: 20),
                      ),
                      onSubmitted: (_) => _search(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 140,
                    child: TextField(
                      controller: _volumeController,
                      keyboardType: TextInputType.number,
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                      ],
                      decoration: const InputDecoration(
                        hintText: 'N° de tome',
                        isDense: true,
                        prefixIcon: Icon(Icons.tag, size: 20),
                      ),
                      onSubmitted: (_) => _search(),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 12),
              child: Text(
                'AniList + MangaDex + Google Books · couvertures HD',
                style: TextStyle(
                  fontSize: 11,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _buildHitSections() {
    final volumes = <EnrichedBookHit>[];
    final chapters = <EnrichedBookHit>[];
    for (final h in _hits) {
      final title = h.raw['title'] ?? h.displayTitle;
      if (BookVfEdition.isRejectedCatalogTitle(
        title,
        subtitle: h.raw['subtitle'],
        author: h.raw['author'],
        publisher: h.raw['publisher'],
      )) {
        continue;
      }
      if (BookSeriesNormalizer.looksLikeChapterOrScan(title)) {
        chapters.add(h);
      } else {
        volumes.add(h);
      }
    }
    // Dédoublonnage final (série, tome) — garde la meilleure VF.
    final dedupedVolumes =
        BookIntelligenceService.dedupeBySeriesVolume(volumes);
    return [
      if (dedupedVolumes.isNotEmpty) ...[
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: Text(
              'Tomes reliés (${dedupedVolumes.length})',
              style: TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 13,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ),
        _hitsGrid(dedupedVolumes, chapterBadge: false),
      ],
      if (chapters.isNotEmpty) ...[
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Text(
              'Chapitres / scans (${chapters.length})',
              style: TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 13,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ),
        _hitsGrid(chapters, chapterBadge: true),
      ],
      const SliverToBoxAdapter(child: SizedBox(height: 24)),
    ];
  }

  Widget _hitsGrid(List<EnrichedBookHit> hits, {required bool chapterBadge}) {
    final voBySeries = <String, ({int maxVf, int? firstUpcomingVf})>{};
    if (!chapterBadge) {
      for (final h in hits) {
        final key = BookSeriesNormalizer.mergeKey(
          h.parsed.seriesName ?? h.displayTitle,
        );
        voBySeries.putIfAbsent(
          key,
          () => BookIntelligenceService.vfExtentFromHits(
            hits,
            h.parsed.seriesName ?? h.displayTitle,
          ),
        );
      }
    }
    return SliverPadding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 0),
      sliver: SliverGrid(
        gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
          maxCrossAxisExtent: 150,
          childAspectRatio: 0.62,
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
        ),
        delegate: SliverChildBuilderDelegate(
          (context, index) {
            final hit = hits[index];
            final det = hit.detectedSubcategory;
            final seriesName = hit.parsed.seriesName ?? hit.displayTitle;
            final owned = _ownedFor(seriesName);
            final vol = hit.parsed.volumeNumber?.round();
            final alreadyOwned = !chapterBadge &&
                owned != null &&
                vol != null &&
                owned.ownedVolumes.contains(vol);
            final voExtent = voBySeries[BookSeriesNormalizer.mergeKey(
              seriesName,
            )];
            final isMangaHit = det == BookSubcategory.manga;
            final japanOnly = isMangaHit &&
                !chapterBadge &&
                voExtent != null &&
                BookIntelligenceService.hitIsJapanReleaseOnly(
                  hit,
                  maxVf: voExtent.maxVf,
                  firstUpcomingVf: voExtent.firstUpcomingVf,
                );
            final voCover = isMangaHit &&
                !chapterBadge &&
                voExtent != null &&
                BookIntelligenceService.hitShowsVoCover(
                  hit,
                  maxVf: voExtent.maxVf,
                  firstUpcomingVf: voExtent.firstUpcomingVf,
                );
            final upcoming = !chapterBadge && hit.isUpcoming;
            final jpBadge = upcoming
                ? (hit.upcomingLabel ?? '⏳ À paraître')
                : japanOnly
                    ? '🇯🇵 Paru au Japon'
                    : (voCover ? '🇯🇵 Couv. VO (Japon)' : null);
            return Stack(
              children: [
                CatalogItemTile(
                  name: hit.displayTitle,
                  subtitle: [
                    if (chapterBadge) '📄 Scan',
                    if (_sub == null && det != null) _subBadge(det),
                    if (hit.author != null && hit.author!.isNotEmpty)
                      hit.author!,
                    if (!chapterBadge && vol != null) 'Tome $vol',
                  ].where((s) => s.isNotEmpty).join(' · '),
                  imageUrl: hit.imageUrl,
                  accent: chapterBadge
                      ? Colors.blueGrey
                      : (det ?? _effectiveSub).color,
                  aspectRatio: 0.62,
                  highQualityImage: true,
                  placeholderIcon: chapterBadge
                      ? Icons.article_outlined
                      : Icons.menu_book_outlined,
                  onTap: () {
                    if (!chapterBadge) {
                      _promptQuickVolume(hit, vol ?? 1, numbered: vol != null);
                      return;
                    }
                    _select(hit);
                  },
                ),
                if (chapterBadge)
                  Positioned(
                    top: 4,
                    left: 4,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.blueGrey.shade700,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: const Text(
                        'Chapitre',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 9,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                if (jpBadge != null)
                  Positioned(
                    top: 4,
                    left: 4,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: upcoming
                            ? Colors.blueGrey.shade700
                            : const Color(0xFF1B2838),
                        borderRadius: BorderRadius.circular(6),
                        boxShadow: const [
                          BoxShadow(color: Colors.black45, blurRadius: 3),
                        ],
                      ),
                      child: Text(
                        jpBadge,
                        style: const TextStyle(
                          color: Color(0xFFE3EEF8),
                          fontSize: 9,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  )
                else if (!chapterBadge && hit.isUpcoming)
                  Positioned(
                    top: 4,
                    left: 4,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFF546E7A),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        hit.upcomingLabel ?? '⏳ À paraître',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 9,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                if (alreadyOwned)
                  Positioned(
                    top: 4,
                    left: 4,
                    right: 4,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFF26A69A),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: const Text(
                        '✓ Dans ma collection',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 9,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
          childCount: hits.length,
        ),
      ),
    );
  }

  Widget _buildBanner(SeriesBannerCandidate banner) {
    final key = BookSeriesNormalizer.mergeKey(banner.name);
    final added = _addedSeriesKeys.contains(key);
    final owned = _ownedFor(banner.name);
    // Présence = série en collection (nom normalisé), auteur ignoré.
    final inCollection = owned != null;
    final storedTotal = owned?.total ?? 0;
    final update = BookSeriesSearchUpdateAction(
      alreadyTracked: inCollection || added,
      catalogCount: banner.volumeCount,
      storedCount: storedTotal > 0 ? storedTotal : banner.volumeCount,
    );
    final updating = _updatingSeriesKeys.contains(key);
    final rawCover = banner.coverUrl ?? banner.coversByVolume[1];
    final cover =
        rawCover != null && rawCover.isNotEmpty ? coverUrlForWeb(rawCover) : null;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
      child: Material(
        color: _accent.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          onTap: update.canUpdate && owned != null && !updating
              ? () => _updateSeriesFromBanner(banner, owned)
              : ((added || inCollection) ? null : () => _addSeries(banner)),
          borderRadius: BorderRadius.circular(14),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: cover != null && cover.isNotEmpty
                      ? Image.network(
                          cover,
                          width: 44,
                          height: 62,
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => const SizedBox(
                            width: 44,
                            height: 62,
                            child: Center(
                              child: Text('📚', style: TextStyle(fontSize: 22)),
                            ),
                          ),
                        )
                      : const SizedBox(
                          width: 44,
                          height: 62,
                          child: Center(
                            child: Text('📚', style: TextStyle(fontSize: 22)),
                          ),
                        ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Série : ${banner.name}',
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 15,
                        ),
                      ),
                      Text(
                        [
                          if (banner.detectedSubcategory != null)
                            _subBadge(banner.detectedSubcategory),
                          if (banner.author != null &&
                              banner.author!.trim().isNotEmpty)
                            banner.author!,
                          '${banner.volumeCount} tomes parus',
                          if (inCollection)
                            '✓ Dans ma collection (${owned.owned}/${owned.total})'
                          else if (added)
                            'Déjà dans ta collection'
                          else
                            'Ajouter la série',
                        ].where((s) => s.isNotEmpty).join(' — '),
                        style: TextStyle(
                          fontSize: 12,
                          color: inCollection
                              ? const Color(0xFF26A69A)
                              : Colors.grey.shade400,
                          fontWeight:
                              inCollection ? FontWeight.w700 : FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
                BookSeriesSearchUpdateButton(
                  action: update,
                  busy: updating,
                  onAdd: () => _addSeries(banner),
                  onUpdate: owned == null
                      ? null
                      : () => _updateSeriesFromBanner(banner, owned),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      resizeToAvoidBottomInset: true,
      appBar: AppAppBar(
        title: 'Recherche livres',
        backgroundColor: _accent,
        foregroundColor: Colors.white,
      ),
      body: CustomScrollView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        slivers: [
          SliverToBoxAdapter(child: _buildFilters()),
          if (!_searched)
            SliverFillRemaining(
              hasScrollBody: false,
              child: EmptyState(
                icon: Icons.auto_stories_outlined,
                title: 'Catalogue visuel',
                message:
                    'Ex. « Kingdom 2 », « One Piece », auteur « Hara »…',
                iconColor: _accent,
              ),
            )
          else if (_loading && _hits.isEmpty && _banners.isEmpty)
            const SliverFillRemaining(
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_hits.isEmpty && _banners.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: EmptyState(
                icon: Icons.menu_book_outlined,
                title: 'Aucun résultat',
                message: 'Affine titre, auteur, éditeur ou n° de tome.',
                iconColor: _effectiveSub.color,
              ),
            )
          else ...[
            if (_banners.isNotEmpty)
              SliverToBoxAdapter(
                child: Align(
                  alignment: Alignment.topCenter,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 920),
                    child: Column(
                      children: [
                        for (final b in _banners) _buildBanner(b),
                        const SizedBox(height: 4),
                      ],
                    ),
                  ),
                ),
              ),
            ..._buildHitSections(),
          ],
        ],
      ),
    );
  }
}
