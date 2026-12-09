import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../config/app_brand.dart';
import '../utils/media_catalog_clean.dart';

/// MusicBrainz + Cover Art Archive (gratuit, sans clé).
/// https://musicbrainz.org/doc/MusicBrainz_API
class MusicbrainzService {
  static const _userAgent = kAppHttpUserAgent;

  static Map<String, String> get _headers {
    final headers = <String, String>{'Accept': 'application/json'};
    if (!kIsWeb) headers['User-Agent'] = _userAgent;
    return headers;
  }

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
      final response = await http.get(url, headers: _headers);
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
      final response = await http.get(url, headers: _headers);
      if (response.statusCode != 200) return null;

      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final releases = data['releases'] as List<dynamic>? ?? [];
      for (final raw in releases) {
        final mapped = await _mapRelease(raw as Map<String, dynamic>);
        if (mapped != null) {
          mapped['barcode'] = cleaned;
          return mapped;
        }
      }
    } catch (e) {
      if (kDebugMode) debugPrint('MusicBrainz barcode: $e');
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
}
