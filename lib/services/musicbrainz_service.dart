import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../config/app_brand.dart';
import '../utils/media_catalog_clean.dart';
import '../utils/musicbrainz_gate.dart';
import 'catalog_unavailable_exception.dart';

/// MusicBrainz + Cover Art Archive (gratuit, sans clé).
/// https://musicbrainz.org/doc/MusicBrainz_API
class MusicbrainzService {
  static const _userAgent = kAppHttpUserAgent;

  static Map<String, String> get _headers {
    final headers = <String, String>{'Accept': 'application/json'};
    if (!kIsWeb) headers['User-Agent'] = _userAgent;
    return headers;
  }

  static Future<http.Response> _mbGet(Uri url) =>
      MusicbrainzGate.run(() => http.get(url, headers: _headers));

  static Future<List<Map<String, String>>> searchReleases(
    String query, {
    int limit = 20,
  }) async {
    final q = query.trim();
    if (q.length < 2) return [];

    try {
      final url = Uri.https('musicbrainz.org', '/ws/2/release', {
        'query': q,
        'fmt': 'json',
        'limit': '$limit',
      });
      final response = await _mbGet(url);
      if (response.statusCode != 200) return [];

      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final releases = data['releases'] as List<dynamic>? ?? [];
      final out = <Map<String, String>>[];
      for (final raw in releases) {
        final mapped = await _mapRelease(raw as Map<String, dynamic>);
        if (mapped != null) out.add(mapped);
      }
      return out;
    } catch (e) {
      if (kDebugMode) debugPrint('MusicBrainz search: $e');
      return [];
    }
  }

  /// Code-barres EAN (vinyle / CD).
  static Future<Map<String, String>?> lookupByBarcode(String barcode) async {
    final cleaned = barcode.replaceAll(RegExp(r'\D'), '');
    if (cleaned.length < 8) return null;

    try {
      final url = Uri.https('musicbrainz.org', '/ws/2/release', {
        'query': 'barcode:$cleaned',
        'fmt': 'json',
        'limit': '5',
      });
      final response = await _mbGet(url);
      if (response.statusCode != 200) {
        throw CatalogUnavailableException.fromStatus(
          'MusicBrainz',
          response.statusCode,
        );
      }

      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final releases = data['releases'] as List<dynamic>? ?? [];
      for (final raw in releases) {
        final mapped = await _mapRelease(raw as Map<String, dynamic>);
        if (mapped != null) {
          mapped['barcode'] = cleaned;
          return mapped;
        }
      }
    } on CatalogUnavailableException {
      rethrow;
    } catch (e) {
      if (kDebugMode) debugPrint('MusicBrainz barcode: $e');
      throw const CatalogUnavailableException('MusicBrainz');
    }
    return null;
  }

  static Future<Map<String, String>?> _mapRelease(
    Map<String, dynamic> release,
  ) async {
    final title = release['title'] as String?;
    if (title == null || title.isEmpty) return null;

    final id = release['id'] as String?;
    final date = release['date'] as String? ?? '';
    final year = date.length >= 4 ? date.substring(0, 4) : date;

    final credits = release['artist-credit'] as List<dynamic>? ?? [];
    final artist = credits.isNotEmpty
        ? cleanDiscogsArtistName(
            (credits.first as Map)['name'] as String? ?? '',
          )
        : '';

    final country = release['country'] as String? ?? '';
    final status = release['status'] as String? ?? '';
    final media = release['media'] as List<dynamic>? ?? const [];
    final formatLabels = <String>[];
    for (final m in media) {
      if (m is Map && m['format'] != null) {
        formatLabels.add(m['format'].toString());
      }
    }
    final barcode = release['barcode']?.toString() ?? '';

    String imageUrl = '';
    if (id != null) {
      imageUrl = await _fetchCoverUrl(id) ?? '';
    }

    return {
      'title': title,
      'artist': artist,
      'year': year,
      'image_url': imageUrl,
      'musicbrainz_release_id': id ?? '',
      if (formatLabels.isNotEmpty) ...{
        'pressing_format': formatLabels.join(', '),
        'format': mediaFormatFromLabels(formatLabels).dbValue,
      },
      if (barcode.isNotEmpty) 'barcode': barcode,
      if (country.isNotEmpty) 'country': country,
      if (status.isNotEmpty) 'release_status': status,
      'source': 'musicbrainz',
    };
  }

  static Future<String?> _fetchCoverUrl(String releaseId) async {
    try {
      final url = Uri.https(
        'coverartarchive.org',
        '/release/$releaseId/front',
      );
      final headHeaders = <String, String>{};
      if (!kIsWeb) headHeaders['User-Agent'] = _userAgent;
      final response = await http.head(url, headers: headHeaders);
      if (response.statusCode == 307 || response.statusCode == 200) {
        return response.headers['location'] ??
            'https://coverartarchive.org/release/$releaseId/front-1200';
      }
      if (response.statusCode == 404) return null;
      return 'https://coverartarchive.org/release/$releaseId/front-1200';
    } catch (_) {
      return null;
    }
  }

  /// Recherche artiste MusicBrainz.
  static Future<List<Map<String, String>>> searchArtists(
    String query, {
    int limit = 8,
  }) async {
    final q = query.trim();
    if (q.length < 2) return [];
    try {
      final url = Uri.https('musicbrainz.org', '/ws/2/artist', {
        'query': q,
        'fmt': 'json',
        'limit': '$limit',
      });
      final response = await _mbGet(url);
      if (response.statusCode != 200) return [];
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final artists = data['artists'] as List<dynamic>? ?? [];
      final out = <Map<String, String>>[];
      for (final raw in artists) {
        if (raw is! Map) continue;
        final id = raw['id']?.toString();
        final name = raw['name']?.toString() ?? '';
        if (id == null || name.isEmpty) continue;
        final disambig = raw['disambiguation']?.toString() ?? '';
        final type = raw['type']?.toString() ?? '';
        final area = (raw['area'] is Map)
            ? (raw['area'] as Map)['name']?.toString() ?? ''
            : '';
        out.add({
          'musicbrainz_artist_id': id,
          'name': name,
          if (disambig.isNotEmpty) 'disambiguation': disambig,
          if (type.isNotEmpty) 'artist_type': type,
          if (area.isNotEmpty) 'area': area,
          'source': 'musicbrainz',
        });
      }
      return out;
    } catch (e) {
      if (kDebugMode) debugPrint('MusicBrainz artists: $e');
      return [];
    }
  }

  /// Bio courte (annotation) si dispo.
  static Future<String?> fetchArtistBio(String artistId) async {
    final id = artistId.trim();
    if (id.isEmpty) return null;
    try {
      final url = Uri.https('musicbrainz.org', '/ws/2/artist/$id', {
        'inc': 'annotation',
        'fmt': 'json',
      });
      final response = await _mbGet(url);
      if (response.statusCode != 200) return null;
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final annotation = data['annotation'];
      if (annotation is Map) {
        final text = annotation['text']?.toString().trim() ?? '';
        if (text.isNotEmpty) {
          return text.length > 480 ? '${text.substring(0, 477)}…' : text;
        }
      }
      return null;
    } catch (e) {
      if (kDebugMode) debugPrint('MusicBrainz artist bio: $e');
      return null;
    }
  }

  /// Albums distincts (release-groups) d’un artiste.
  static Future<List<Map<String, String>>> fetchArtistReleaseGroups(
    String artistId, {
    int limit = 50,
  }) async {
    final id = artistId.trim();
    if (id.isEmpty) return [];
    try {
      final url = Uri.https('musicbrainz.org', '/ws/2/release-group', {
        'artist': id,
        'type': 'album',
        'fmt': 'json',
        'limit': '$limit',
      });
      final response = await _mbGet(url);
      if (response.statusCode != 200) return [];
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final groups = data['release-groups'] as List<dynamic>? ?? [];
      final out = <Map<String, String>>[];
      for (final raw in groups) {
        if (raw is! Map) continue;
        final title = raw['title']?.toString() ?? '';
        final rgId = raw['id']?.toString() ?? '';
        if (title.isEmpty) continue;
        final date = raw['first-release-date']?.toString() ?? '';
        final year = date.length >= 4 ? date.substring(0, 4) : date;
        final secondary = raw['secondary-types'] as List<dynamic>? ?? const [];
        // Skip live / compilation noise when primary is Album + secondary Live.
        final skip = secondary.any((t) {
          final s = t.toString().toLowerCase();
          return s.contains('live') || s.contains('compilation');
        });
        if (skip) continue;
        out.add({
          'title': title,
          'year': year,
          'musicbrainz_release_group_id': rgId,
          'source': 'musicbrainz',
        });
      }
      out.sort((a, b) {
        final ya = int.tryParse(a['year'] ?? '') ?? 0;
        final yb = int.tryParse(b['year'] ?? '') ?? 0;
        return yb.compareTo(ya);
      });
      return out;
    } catch (e) {
      if (kDebugMode) debugPrint('MusicBrainz release-groups: $e');
      return [];
    }
  }

  /// Concerts / events à venir liés à un artiste (couverture MB inégale).
  static Future<List<Map<String, String>>> searchUpcomingEvents(
    String artistName, {
    int limit = 5,
  }) async {
    final name = artistName.trim();
    if (name.length < 2) return const [];
    final safe = name.replaceAll('"', '');
    final year = DateTime.now().year;
    try {
      final url = Uri.https('musicbrainz.org', '/ws/2/event', {
        'query': 'artist:"$safe" AND begin:[$year-01-01 TO 2099-12-31]',
        'fmt': 'json',
        'limit': '$limit',
      });
      final response = await _mbGet(url);
      if (response.statusCode != 200) return const [];
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final events = data['events'] as List<dynamic>? ?? const [];
      final out = <Map<String, String>>[];
      for (final raw in events) {
        if (raw is! Map) continue;
        final title = raw['name']?.toString() ?? '';
        if (title.isEmpty) continue;
        final id = raw['id']?.toString() ?? '';
        final life = raw['life-span'];
        String begin = '';
        if (life is Map) {
          begin = life['begin']?.toString() ?? '';
        }
        final type = raw['type']?.toString() ?? '';
        out.add({
          'title': title,
          if (begin.isNotEmpty) 'date': begin,
          if (type.isNotEmpty) 'event_type': type,
          if (id.isNotEmpty) 'musicbrainz_event_id': id,
          'artist': name,
          'source': 'musicbrainz',
          if (id.isNotEmpty) 'url': 'https://musicbrainz.org/event/$id',
        });
      }
      return out;
    } catch (e) {
      if (kDebugMode) debugPrint('MusicBrainz events: $e');
      return const [];
    }
  }
}
