import '../models/category_metadata.dart';
import '../models/collection_item.dart';
import '../utils/media_catalog_clean.dart';
import 'catalog_unavailable_exception.dart';
import 'discogs_service.dart';
import 'musicbrainz_service.dart';
import 'rolling_stone_catalog.dart';

/// Vinyles / CD : Discogs en priorité (si token), sinon MusicBrainz.
class MediaCatalogService {
  static bool get discogsEnabled => DiscogsService.isConfigured;

  static String catalogLabel({MediaFormat? format}) {
    if (!discogsEnabled) return 'MusicBrainz · Cover Art Archive';
    if (format == MediaFormat.vinyl) {
      return 'Discogs (vinyles) + MusicBrainz · pochettes Discogs / CAA';
    }
    return 'Discogs + MusicBrainz · pochettes catalogue';
  }

  static Future<List<Map<String, String>>> searchReleases(
    String query, {
    MediaFormat format = MediaFormat.vinyl,
    int limit = 20,
  }) async {
    return searchReleasesAdvanced(
      format: format,
      limit: limit,
      query: query,
    );
  }

  /// Découverte Discogs (pages / tris variés) — vide si pas de token.
  static Future<List<Map<String, String>>> discover({
    MediaFormat format = MediaFormat.vinyl,
    int limit = 24,
    int? page,
    String? style,
  }) {
    return DiscogsService.discoverPopular(
      format: format,
      limit: limit,
      page: page,
      style: style,
    );
  }

  /// Recherche par titre, artiste, ou les deux combinés.
  static Future<List<Map<String, String>>> searchReleasesAdvanced({
    MediaFormat? format = MediaFormat.vinyl,
    int limit = 20,
    String? query,
    String? artist,
    String? title,
  }) async {
    final parts = <String>[
      if (artist != null && artist.trim().isNotEmpty) artist.trim(),
      if (title != null && title.trim().isNotEmpty) title.trim(),
    ];
    if (parts.isEmpty && query != null && query.trim().isNotEmpty) {
      parts.add(query.trim());
    }
    final q = parts.join(' ');
    if (q.length < 2) return [];

    if (discogsEnabled) {
      try {
        final discogs = await DiscogsService.searchReleases(
          q,
          format: format,
          limit: limit,
        );
        if (discogs.isNotEmpty) return discogs;
      } catch (_) {
        // Discogs 429 / réseau : on tente MusicBrainz sans bloquer l'UI.
      }
    }

    try {
      return await MusicbrainzService.searchReleases(q, limit: limit);
    } catch (_) {
      return [];
    }
  }

  /// Discogs puis MusicBrainz. `null` = introuvable ; lève
  /// [CatalogUnavailableException] si un catalogue n'a pas pu répondre et
  /// que l'autre n'a rien trouvé.
  static Future<Map<String, String>?> lookupByBarcode(
    String barcode, {
    MediaFormat? format,
  }) async {
    CatalogUnavailableException? issue;
    if (discogsEnabled) {
      try {
        final discogs = await DiscogsService.lookupByBarcode(
          barcode,
          format: format,
        );
        if (discogs != null) return discogs;
      } on CatalogUnavailableException catch (e) {
        issue = e;
      }
    }
    try {
      final mb = await MusicbrainzService.lookupByBarcode(barcode);
      if (mb != null) return mb;
    } on CatalogUnavailableException catch (e) {
      issue ??= e;
    }
    if (issue != null) throw issue;
    return null;
  }

  /// EAN numérique, sinon n° catalogue (ABCS 1502…), sinon null.
  /// Même contrat d'erreur que [lookupByBarcode].
  static Future<Map<String, String>?> lookupByCodeOrCatno(
    String raw, {
    MediaFormat? format,
  }) async {
    final input = raw.trim();
    if (input.isEmpty) return null;
    CatalogUnavailableException? issue;

    if (looksLikeCatalogNumber(input) && discogsEnabled) {
      try {
        final byCat = await DiscogsService.lookupByCatno(input, format: format);
        if (byCat != null) return byCat;
      } on CatalogUnavailableException catch (e) {
        issue = e;
      }
    }

    final digits = input.replaceAll(RegExp(r'\D'), '');
    if (digits.length >= 8) {
      try {
        final byEan = await lookupByBarcode(digits, format: format);
        if (byEan != null) return byEan;
      } on CatalogUnavailableException catch (e) {
        issue ??= e;
      }
    }

    // Inutile d'insister sur un catalogue qui vient d'échouer.
    if (issue != null) throw issue;

    // Dernier recours catno même si le motif est ambigu.
    if (discogsEnabled && input.length >= 3) {
      return DiscogsService.lookupByCatno(input, format: format);
    }
    return null;
  }

  /// Format réel du hit catalogue, sinon le format choisi dans l’UI.
  static MediaFormat resolvedFormat(
    Map<String, String> album,
    MediaFormat fallback,
  ) {
    final raw = album['format'];
    if (raw != null && raw.isNotEmpty) {
      return MediaFormat.fromDbValue(raw);
    }
    final pressing = album['pressing_format'];
    if (pressing != null && pressing.isNotEmpty) {
      return mediaFormatFromPressing(pressing);
    }
    return fallback;
  }

  static Map<String, dynamic> metadataFromLookup(
    Map<String, String> album,
    MediaFormat format,
  ) {
    final artist = cleanDiscogsArtistName(album['artist'] ?? '');
    final resolved = resolvedFormat(album, format);
    return {
      'format': resolved.dbValue,
      if (artist.isNotEmpty) 'artist': artist,
      if ((album['year'] ?? '').isNotEmpty) 'year': album['year']!,
      if ((album['barcode'] ?? '').isNotEmpty) 'barcode': album['barcode']!,
      if ((album['label'] ?? '').isNotEmpty) 'label': album['label']!,
      if ((album['catalog_number'] ?? '').isNotEmpty)
        'catalog_number': album['catalog_number']!,
      if ((album['country'] ?? '').isNotEmpty) 'country': album['country']!,
      if ((album['pressing_format'] ?? '').isNotEmpty)
        'pressing_format': album['pressing_format']!,
      if (_rpmOf(album) != null) 'rpm': _rpmOf(album)!,
      if ((album['musicbrainz_release_id'] ?? '').isNotEmpty)
        'musicbrainz_release_id': album['musicbrainz_release_id']!,
      if ((album['discogs_release_id'] ?? '').isNotEmpty)
        'discogs_release_id': album['discogs_release_id']!,
      if ((album['discogs_master_id'] ?? '').isNotEmpty)
        'discogs_master_id': album['discogs_master_id']!,
      'catalog_source': album['source'] ?? 'musicbrainz',
    };
  }

  static String? _rpmOf(Map<String, String> album) {
    final direct = album['rpm']?.trim();
    if (direct != null && direct.isNotEmpty) return direct;
    return vinylRpmFromPressing(album['pressing_format']);
  }

  /// Recherche artiste : MusicBrainz d’abord, fallback Discogs.
  static Future<List<Map<String, String>>> searchArtists(
    String query, {
    int limit = 8,
  }) async {
    final mb = await MusicbrainzService.searchArtists(query, limit: limit);
    if (mb.isNotEmpty) return mb;
    if (discogsEnabled) {
      return DiscogsService.searchArtists(query, limit: limit);
    }
    return [];
  }

  static Future<String?> fetchArtistBio(String? musicbrainzArtistId) {
    final id = musicbrainzArtistId?.trim() ?? '';
    if (id.isEmpty) return Future.value(null);
    return MusicbrainzService.fetchArtistBio(id);
  }

  /// Albums distincts d’un artiste (MB release-groups ou Discogs releases),
  /// enrichis want/have Discogs + badge Rolling Stone si match.
  static Future<List<Map<String, String>>> fetchArtistAlbums({
    String? musicbrainzArtistId,
    String? discogsArtistId,
    String? artistName,
    int limit = 50,
  }) async {
    final name = artistName?.trim() ?? '';
    var albums = <Map<String, String>>[];

    final mbId = musicbrainzArtistId?.trim() ?? '';
    if (mbId.isNotEmpty) {
      final groups =
          await MusicbrainzService.fetchArtistReleaseGroups(mbId, limit: limit);
      if (groups.isNotEmpty) {
        albums = [
          for (final g in groups)
            {
              ...g,
              if (name.isNotEmpty) 'artist': name,
            },
        ];
      }
    }

    if (albums.isEmpty) {
      var dId = discogsArtistId?.trim() ?? '';
      if (dId.isEmpty && discogsEnabled && name.isNotEmpty) {
        final hits = await DiscogsService.searchArtists(name, limit: 1);
        dId = hits.isNotEmpty ? (hits.first['discogs_artist_id'] ?? '') : '';
      }
      if (dId.isNotEmpty && discogsEnabled) {
        final releases =
            await DiscogsService.fetchArtistReleases(dId, limit: limit);
        albums = [
          for (final r in releases)
            {
              ...r,
              if (name.isNotEmpty && (r['artist'] ?? '').isEmpty) 'artist': name,
            },
        ];
      }
    }

    if (albums.isEmpty) return [];
    albums = await _mergeDiscogsPopularity(albums, artistName: name);
    albums = await _enrichTopRatings(albums);
    albums = await RollingStoneCatalog.annotateAlbums(
      albums,
      artistFallback: name,
    );
    return albums;
  }

  /// Notes communauté sur les masters les plus want (évite le spam API).
  static Future<List<Map<String, String>>> _enrichTopRatings(
    List<Map<String, String>> albums,
  ) async {
    if (!discogsEnabled) return albums;
    final ranked = List<Map<String, String>>.from(albums)
      ..sort((a, b) {
        final wa = int.tryParse(a['discogs_want'] ?? '') ?? 0;
        final wb = int.tryParse(b['discogs_want'] ?? '') ?? 0;
        return wb.compareTo(wa);
      });
    final targets = ranked
        .where((a) =>
            (a['discogs_master_id'] ?? '').isNotEmpty &&
            (a['discogs_rating'] ?? '').isEmpty)
        .take(12)
        .toList();
    if (targets.isEmpty) return albums;

    final stats = await Future.wait([
      for (final t in targets)
        DiscogsService.fetchMasterCommunity(t['discogs_master_id']!),
    ]);

    final byMaster = <String, Map<String, String>>{};
    for (var i = 0; i < targets.length; i++) {
      final s = stats[i];
      if (s == null) continue;
      byMaster[targets[i]['discogs_master_id']!] = s;
    }
    if (byMaster.isEmpty) return albums;

    return [
      for (final a in albums)
        if (byMaster.containsKey(a['discogs_master_id']))
          {...a, ...byMaster[a['discogs_master_id']]!}
        else
          a,
    ];
  }

  /// Fusionne want/have/note depuis une recherche Discogs masters (sort want).
  static Future<List<Map<String, String>>> _mergeDiscogsPopularity(
    List<Map<String, String>> albums, {
    required String artistName,
  }) async {
    if (!discogsEnabled || artistName.isEmpty) return albums;
    final popular = await DiscogsService.searchArtistMastersPopular(
      artistName,
      limit: 50,
    );
    if (popular.isEmpty) return albums;

    String norm(String s) => s
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();

    final byTitle = <String, Map<String, String>>{};
    for (final p in popular) {
      final key = norm(p['title'] ?? '');
      if (key.isEmpty) continue;
      byTitle.putIfAbsent(key, () => p);
    }

    final merged = <Map<String, String>>[];
    final usedKeys = <String>{};
    for (final a in albums) {
      final key = norm(a['title'] ?? '');
      final hit = byTitle[key];
      if (hit == null) {
        merged.add(a);
        continue;
      }
      usedKeys.add(key);
      merged.add({
        ...a,
        if ((a['image_url'] ?? '').isEmpty &&
            (hit['image_url'] ?? '').isNotEmpty)
          'image_url': hit['image_url']!,
        if ((a['discogs_master_id'] ?? '').isEmpty &&
            (hit['discogs_master_id'] ?? '').isNotEmpty)
          'discogs_master_id': hit['discogs_master_id']!,
        if ((hit['discogs_want'] ?? '').isNotEmpty)
          'discogs_want': hit['discogs_want']!,
        if ((hit['discogs_have'] ?? '').isNotEmpty)
          'discogs_have': hit['discogs_have']!,
        if ((hit['year'] ?? '').isNotEmpty && (a['year'] ?? '').isEmpty)
          'year': hit['year']!,
      });
    }

    // Masters Discogs populaires absents de MB (compilations filtrées etc.).
    for (final e in byTitle.entries) {
      if (usedKeys.contains(e.key)) continue;
      final want = int.tryParse(e.value['discogs_want'] ?? '') ?? 0;
      if (want < 50) continue; // évite le bruit.
      merged.add(e.value);
    }
    return merged;
  }

  static List<Map<String, String>> sortArtistAlbums(
    List<Map<String, String>> albums,
    ArtistAlbumSort sort,
  ) {
    final copy = List<Map<String, String>>.from(albums);
    int asInt(Map<String, String> a, String k) =>
        int.tryParse(a[k] ?? '') ?? 0;
    double asDouble(Map<String, String> a, String k) =>
        double.tryParse(a[k] ?? '') ?? 0;
    switch (sort) {
      case ArtistAlbumSort.year:
        copy.sort((a, b) => asInt(b, 'year').compareTo(asInt(a, 'year')));
      case ArtistAlbumSort.popular:
        copy.sort((a, b) {
          final c = asInt(b, 'discogs_want').compareTo(asInt(a, 'discogs_want'));
          if (c != 0) return c;
          return asInt(b, 'discogs_have').compareTo(asInt(a, 'discogs_have'));
        });
      case ArtistAlbumSort.rating:
        copy.sort((a, b) {
          final c = asDouble(b, 'discogs_rating')
              .compareTo(asDouble(a, 'discogs_rating'));
          if (c != 0) return c;
          return asInt(b, 'discogs_want').compareTo(asInt(a, 'discogs_want'));
        });
      case ArtistAlbumSort.rollingStone:
        copy.sort((a, b) {
          final ra = asInt(a, 'rolling_stone_rank');
          final rb = asInt(b, 'rolling_stone_rank');
          if (ra == 0 && rb == 0) {
            return asInt(b, 'year').compareTo(asInt(a, 'year'));
          }
          if (ra == 0) return 1;
          if (rb == 0) return -1;
          return ra.compareTo(rb);
        });
    }
    return copy;
  }

  /// Pressages Discogs d’un master, sinon recherche artiste+titre.
  /// [format] null = tous formats (recommandé depuis la fiche artiste).
  static Future<List<Map<String, String>>> fetchPressings({
    required String title,
    String? artist,
    String? discogsMasterId,
    MediaFormat? format,
    int limit = 40,
  }) async {
    final master = discogsMasterId?.trim() ?? '';
    if (master.isNotEmpty && discogsEnabled) {
      final versions =
          await DiscogsService.fetchMasterVersions(master, limit: limit);
      if (versions.isNotEmpty) {
        final a = artist?.trim() ?? '';
        var out = [
          for (final v in versions)
            {
              ...v,
              if (a.isNotEmpty && (v['artist'] ?? '').isEmpty) 'artist': a,
              if ((v['title'] ?? '').isEmpty) 'title': title,
            },
        ];
        if (format != null) {
          out = out
              .where((v) => resolvedFormat(v, format) == format)
              .toList();
        }
        return out;
      }
    }
    if (!discogsEnabled) return [];
    final q = [
      if (artist != null && artist.trim().isNotEmpty) artist.trim(),
      title.trim(),
    ].join(' ');
    if (q.length < 2) return [];
    // Sans master : cherche tous formats, puis filtre éventuel.
    final hits = await DiscogsService.searchReleases(
      q,
      format: null,
      limit: limit,
    );
    if (format == null) return hits;
    return hits.where((v) => resolvedFormat(v, format) == format).toList();
  }

  /// Rails Découvrir (pages / styles random + rail perso si collection).
  static Future<Map<String, List<Map<String, String>>>> discoverRails({
    MediaFormat format = MediaFormat.vinyl,
    int perRail = 12,
    List<String> seedArtists = const [],
    Set<String> ownedKeys = const {},
  }) async {
    if (!discogsEnabled) {
      return {
        'Récents': const [],
        'Tendances': const [],
        'Classiques': const [],
        'Niche': const [],
      };
    }
    final rng = DateTime.now().microsecondsSinceEpoch;
    final nicheStyles = const [
      'Jazz',
      'Techno',
      'Punk',
      'Soul',
      'Hip Hop',
      'Electronic',
      'Rock',
      'Folk',
      'House',
      'Metal',
    ];
    final shuffledNiche = [...nicheStyles]..shuffle();
    final nicheStyle = shuffledNiche[rng % shuffledNiche.length];

    // Pages 1–8 random pour que « Actualiser » change vraiment le contenu.
    final basePage = 1 + (rng % 8);
    int page(int salt) => 1 + (basePage + salt) % 8;

    final artists = [
      for (final a in seedArtists)
        if (a.trim().isNotEmpty) cleanDiscogsArtistName(a.trim()),
    ]..shuffle();

    final futures = <Future<List<Map<String, String>>>>[
      DiscogsService.discoverPopular(
        format: format,
        limit: perRail,
        sort: 'hot',
        page: page(0),
        shuffle: true,
      ),
      DiscogsService.discoverPopular(
        format: format,
        limit: perRail,
        sort: 'want',
        page: page(1),
        shuffle: true,
      ),
      DiscogsService.discoverPopular(
        format: format,
        limit: perRail,
        sort: 'year',
        sortOrder: 'asc', // classiques = plus anciens
        page: page(2),
        shuffle: true,
      ),
      DiscogsService.discoverPopular(
        format: format,
        limit: perRail,
        sort: 'want',
        style: nicheStyle,
        page: page(3),
        shuffle: true,
      ),
    ];
    if (artists.isNotEmpty) {
      futures.add(
        _discoverForArtists(
          artists.take(8).toList(),
          format,
          perRail,
          ownedKeys: ownedKeys,
        ),
      );
    }

    final results = await Future.wait(futures);

    final out = <String, List<Map<String, String>>>{
      'Récents': results[0],
      'Tendances': results[1],
      'Classiques': results[2],
      'Niche · $nicheStyle': results[3],
    };
    if (artists.isNotEmpty && results.length > 4 && results[4].isNotEmpty) {
      out['Pour toi'] = results[4];
    }
    return out;
  }

  /// Albums liés aux artistes déjà possédés (recherche Discogs).
  /// Round-robin, max 2 / artiste, exclut titres déjà en collection.
  static Future<List<Map<String, String>>> _discoverForArtists(
    List<String> artists,
    MediaFormat format,
    int limit, {
    Set<String> ownedKeys = const {},
  }) async {
    final pool = artists.take(8).toList();
    if (pool.isEmpty) return const [];

    final perArtist = <String, List<Map<String, String>>>{};
    for (final artist in pool) {
      final hits = await DiscogsService.searchReleases(
        artist,
        format: format,
        limit: 8,
      );
      final kept = <Map<String, String>>[];
      final seenArtist = <String>{};
      for (final h in hits) {
        final id = (h['discogs_release_id'] ?? '').trim();
        final title = (h['title'] ?? '').trim().toLowerCase();
        final art = cleanDiscogsArtistName(h['artist'] ?? artist).toLowerCase();
        final key = id.isNotEmpty ? 'id:$id' : 't:$art|$title';
        if (id.isEmpty && title.isEmpty) continue;
        if (ownedKeys.contains(key) ||
            ownedKeys.contains('t:$art|$title') ||
            (id.isNotEmpty && ownedKeys.contains('id:$id'))) {
          continue;
        }
        if (!seenArtist.add(key)) continue;
        kept.add(h);
        if (kept.length >= 2) break; // max 2 / artiste
      }
      if (kept.isNotEmpty) perArtist[artist] = kept;
    }

    // Round-robin pour éviter qu’un seul artiste mange tout le rail.
    final out = <Map<String, String>>[];
    final seen = <String>{};
    var round = 0;
    while (out.length < limit) {
      var added = false;
      for (final artist in pool) {
        final list = perArtist[artist];
        if (list == null || round >= list.length) continue;
        final h = list[round];
        final id = h['discogs_release_id'] ?? h['title'] ?? '';
        if (id.isEmpty || !seen.add(id)) continue;
        out.add(h);
        added = true;
        if (out.length >= limit) break;
      }
      if (!added) break;
      round++;
    }
    out.shuffle();
    return out;
  }

  static Set<String> ownedDiscogsKeys(Iterable<CollectionItem> owned) {
    final keys = <String>{};
    for (final i in owned) {
      final id = i.metadata?['discogs_release_id']?.toString().trim() ?? '';
      if (id.isNotEmpty) keys.add('id:$id');
      final art = cleanDiscogsArtistName(
        i.metadata?['artist']?.toString() ?? '',
      ).toLowerCase();
      final title = i.title.trim().toLowerCase();
      if (art.isNotEmpty && title.isNotEmpty) {
        keys.add('t:$art|$title');
      }
    }
    return keys;
  }
}

enum ArtistAlbumSort {
  year,
  popular,
  rating,
  rollingStone,
}
