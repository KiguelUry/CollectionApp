import '../models/category_metadata.dart';
import '../utils/media_catalog_clean.dart';
import 'discogs_service.dart';
import 'musicbrainz_service.dart';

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
      final discogs = await DiscogsService.searchReleases(
        q,
        format: format,
        limit: limit,
      );
      if (discogs.isNotEmpty) return discogs;
    }

    return MusicbrainzService.searchReleases(q, limit: limit);
  }

  static Future<Map<String, String>?> lookupByBarcode(
    String barcode, {
    MediaFormat? format,
  }) async {
    if (discogsEnabled) {
      final discogs = await DiscogsService.lookupByBarcode(
        barcode,
        format: format,
      );
      if (discogs != null) return discogs;
    }
    return MusicbrainzService.lookupByBarcode(barcode);
  }

  /// EAN numérique, sinon n° catalogue (ABCS 1502…), sinon null.
  static Future<Map<String, String>?> lookupByCodeOrCatno(
    String raw, {
    MediaFormat? format,
  }) async {
    final input = raw.trim();
    if (input.isEmpty) return null;

    if (looksLikeCatalogNumber(input) && discogsEnabled) {
      final byCat = await DiscogsService.lookupByCatno(input, format: format);
      if (byCat != null) return byCat;
    }

    final digits = input.replaceAll(RegExp(r'\D'), '');
    if (digits.length >= 8) {
      final byEan = await lookupByBarcode(digits, format: format);
      if (byEan != null) return byEan;
    }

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

  /// Albums distincts d’un artiste (MB release-groups ou Discogs releases).
  static Future<List<Map<String, String>>> fetchArtistAlbums({
    String? musicbrainzArtistId,
    String? discogsArtistId,
    String? artistName,
    int limit = 50,
  }) async {
    final mbId = musicbrainzArtistId?.trim() ?? '';
    if (mbId.isNotEmpty) {
      final groups =
          await MusicbrainzService.fetchArtistReleaseGroups(mbId, limit: limit);
      if (groups.isNotEmpty) {
        final name = artistName?.trim() ?? '';
        return [
          for (final g in groups)
            {
              ...g,
              if (name.isNotEmpty) 'artist': name,
            },
        ];
      }
    }

    var dId = discogsArtistId?.trim() ?? '';
    if (dId.isEmpty && discogsEnabled && (artistName?.trim().isNotEmpty ?? false)) {
      final hits = await DiscogsService.searchArtists(artistName!, limit: 1);
      dId = hits.isNotEmpty ? (hits.first['discogs_artist_id'] ?? '') : '';
    }
    if (dId.isNotEmpty && discogsEnabled) {
      final releases =
          await DiscogsService.fetchArtistReleases(dId, limit: limit);
      final name = artistName?.trim() ?? '';
      return [
        for (final r in releases)
          {
            ...r,
            if (name.isNotEmpty && (r['artist'] ?? '').isEmpty) 'artist': name,
          },
      ];
    }
    return [];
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

  /// Rails Découvrir (sorts Discogs distincts).
  static Future<Map<String, List<Map<String, String>>>> discoverRails({
    MediaFormat format = MediaFormat.vinyl,
    int perRail = 12,
  }) async {
    if (!discogsEnabled) {
      return {
        'Récents': const [],
        'Tendances': const [],
        'Classiques': const [],
        'Niche': const [],
      };
    }
    final nicheStyles = const [
      'Jazz',
      'Techno',
      'Punk',
      'Soul',
      'Hip Hop',
      'Electronic',
    ];
    final nicheStyle =
        nicheStyles[DateTime.now().millisecondsSinceEpoch % nicheStyles.length];

    final results = await Future.wait([
      DiscogsService.discoverPopular(
        format: format,
        limit: perRail,
        sort: 'hot',
        page: 1,
        shuffle: false,
      ),
      DiscogsService.discoverPopular(
        format: format,
        limit: perRail,
        sort: 'want',
        page: 1,
        shuffle: false,
      ),
      DiscogsService.discoverPopular(
        format: format,
        limit: perRail,
        sort: 'have',
        page: 2,
        shuffle: false,
      ),
      DiscogsService.discoverPopular(
        format: format,
        limit: perRail,
        sort: 'want',
        style: nicheStyle,
        page: 1,
        shuffle: false,
      ),
    ]);

    return {
      'Récents': results[0],
      'Tendances': results[1],
      'Classiques': results[2],
      'Niche · $nicheStyle': results[3],
    };
  }
}
