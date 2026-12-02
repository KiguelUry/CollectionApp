import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:http/http.dart' as http;

import '../models/category_metadata.dart';

/// API Discogs — idéal pour vinyles (pochettes, pressages, catalogues).
/// Token personnel : https://www.discogs.com/settings/developers → `DISCOGS_TOKEN` dans `.env`
class DiscogsService {
  static const _userAgent =
      'Collectingo/1.0 +https://github.com/collectingo/collection-app';

  static String? get _token {
    final t = dotenv.env['DISCOGS_TOKEN']?.trim();
    return (t != null && t.isNotEmpty) ? t : null;
  }

  static bool get isConfigured => _token != null;

  static Map<String, String> get _headers {
    final headers = <String, String>{
      'Accept': 'application/json',
      if (_token != null) 'Authorization': 'Discogs token=$_token',
    };
    if (!kIsWeb) headers['User-Agent'] = _userAgent;
    return headers;
  }

  static String? _formatParam(MediaFormat format) => switch (format) {
        MediaFormat.vinyl => 'Vinyl',
        MediaFormat.cd => 'CD',
        MediaFormat.cassette => 'Cassette',
      };

  static Future<List<Map<String, String>>> searchReleases(
    String query, {
    MediaFormat format = MediaFormat.vinyl,
    int limit = 20,
  }) async {
    if (!isConfigured) return [];
    final q = query.trim();
    if (q.length < 2) return [];

    try {
      final fmt = _formatParam(format);
      final url = Uri.https('api.discogs.com', '/database/search', {
        'q': q,
        'type': 'release',
        if (fmt != null) 'format': fmt,
        'per_page': '${limit.clamp(1, 50)}',
      });
      final response = await http.get(url, headers: _headers);
      if (response.statusCode != 200) return [];

      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final results = data['results'] as List<dynamic>? ?? [];
      final out = <Map<String, String>>[];
      for (final raw in results) {
        final mapped = _mapSearchResult(raw as Map<String, dynamic>);
        if (mapped != null) out.add(mapped);
      }
      return out;
    } catch (e) {
      if (kDebugMode) debugPrint('Discogs search: $e');
      return [];
    }
  }

  /// Découverte : sorties les plus « wanted » Discogs (approx. populaires).
  static Future<List<Map<String, String>>> discoverPopular({
    MediaFormat format = MediaFormat.vinyl,
    int limit = 24,
  }) async {
    if (!isConfigured) return [];
    try {
      final fmt = _formatParam(format);
      final url = Uri.https('api.discogs.com', '/database/search', {
        'type': 'release',
        if (fmt != null) 'format': fmt,
        'sort': 'want',
        'sort_order': 'desc',
        'per_page': '${limit.clamp(1, 50)}',
      });
      final response = await http.get(url, headers: _headers);
      if (response.statusCode != 200) return [];
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final results = data['results'] as List<dynamic>? ?? [];
      final out = <Map<String, String>>[];
      for (final raw in results) {
        final mapped = _mapSearchResult(raw as Map<String, dynamic>);
        if (mapped != null) out.add(mapped);
      }
      return out;
    } catch (e) {
      if (kDebugMode) debugPrint('Discogs discover: $e');
      return [];
    }
  }

  static Future<Map<String, String>?> lookupByBarcode(
    String barcode, {
    MediaFormat format = MediaFormat.vinyl,
  }) async {
    if (!isConfigured) return null;
    final cleaned = barcode.replaceAll(RegExp(r'\D'), '');
    if (cleaned.length < 8) return null;

    try {
      final fmt = _formatParam(format);
      final url = Uri.https('api.discogs.com', '/database/search', {
        'barcode': cleaned,
        'type': 'release',
        if (fmt != null) 'format': fmt,
        'per_page': '5',
      });
      final response = await http.get(url, headers: _headers);
      if (response.statusCode != 200) return null;

      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final results = data['results'] as List<dynamic>? ?? [];
      for (final raw in results) {
        final mapped = _mapSearchResult(raw as Map<String, dynamic>);
        if (mapped != null) {
          mapped['barcode'] = cleaned;
          return mapped;
        }
      }
    } catch (e) {
      if (kDebugMode) debugPrint('Discogs barcode: $e');
    }
    return null;
  }

  static Map<String, String>? _mapSearchResult(Map<String, dynamic> r) {
    if (r['type'] != 'release') return null;

    final id = r['id'];
    if (id == null) return null;

    final fullTitle = r['title'] as String? ?? '';
    if (fullTitle.isEmpty) return null;

    var artist = '';
    var title = fullTitle;
    final dash = fullTitle.indexOf(' - ');
    if (dash > 0) {
      artist = fullTitle.substring(0, dash).trim();
      title = fullTitle.substring(dash + 3).trim();
    }

    final year = r['year']?.toString() ?? '';
    final thumb = r['thumb'] as String? ?? '';
    final cover = r['cover_image'] as String? ?? '';
    final imageUrl = cover.isNotEmpty ? cover : thumb;

    final labels = r['label'] as List<dynamic>? ?? [];
    final label = labels.isNotEmpty ? labels.first.toString() : '';

    final catnos = r['catno'] as String? ?? '';
    final country = r['country'] as String? ?? '';

    final formats = r['format'] as List<dynamic>? ?? [];
    final formatLabel =
        formats.isNotEmpty ? formats.map((e) => e.toString()).join(', ') : '';

    return {
      'title': title,
      'artist': artist,
      'year': year,
      'image_url': imageUrl,
      'discogs_release_id': '$id',
      if (label.isNotEmpty) 'label': label,
      if (catnos.isNotEmpty) 'catalog_number': catnos,
      if (country.isNotEmpty) 'country': country,
      if (formatLabel.isNotEmpty) 'pressing_format': formatLabel,
      'source': 'discogs',
    };
  }

  /// Prix marché Discogs (min / médian / max) pour un release.
  static Future<DiscogsMarketStats?> fetchMarketStats(int releaseId) async {
    if (!isConfigured) return null;
    try {
      final url = Uri.https(
        'api.discogs.com',
        '/marketplace/stats/$releaseId',
      );
      final response = await http.get(url, headers: _headers);
      if (response.statusCode != 200) return null;

      return _parseMarketStats(response.body);
    } catch (e) {
      if (kDebugMode) debugPrint('Discogs market stats: $e');
      return null;
    }
  }

  /// ID exact puis recherche artiste + titre si besoin.
  static Future<DiscogsMarketStats?> fetchMarketStatsWithFallback({
    int? releaseId,
    String? artist,
    String? title,
  }) async {
    if (releaseId != null) {
      final direct = await fetchMarketStats(releaseId);
      if (direct != null) return direct;
    }

    final parts = <String>[
      if (artist != null && artist.trim().isNotEmpty) artist.trim(),
      if (title != null && title.trim().isNotEmpty) title.trim(),
    ];
    if (parts.isEmpty) return null;

    final results = await searchReleases(parts.join(' '), limit: 5);
    for (final hit in results) {
      final id = int.tryParse(hit['discogs_release_id'] ?? '');
      if (id == null) continue;
      final stats = await fetchMarketStats(id);
      if (stats != null) {
        return stats.copyWith(fromFallbackSearch: true);
      }
    }
    return null;
  }

  static DiscogsMarketStats? _parseMarketStats(String body) {
    try {
      final data = jsonDecode(body) as Map<String, dynamic>;
      double? parsePrice(dynamic v) {
        if (v == null) return null;
        if (v is num) return v.toDouble();
        return double.tryParse('$v');
      }

      final lowest = parsePrice(data['lowest_price']);
      final median = parsePrice(data['median_price']);
      final highest = parsePrice(data['highest_price']);
      if (lowest == null && median == null && highest == null) return null;

      return DiscogsMarketStats(
        lowest: lowest,
        median: median,
        highest: highest,
        currency: data['currency'] as String? ?? 'EUR',
      );
    } catch (_) {
      return null;
    }
  }
}

class DiscogsMarketStats {
  final double? lowest;
  final double? median;
  final double? highest;
  final String currency;
  final bool fromFallbackSearch;

  const DiscogsMarketStats({
    this.lowest,
    this.median,
    this.highest,
    this.currency = 'EUR',
    this.fromFallbackSearch = false,
  });

  DiscogsMarketStats copyWith({bool? fromFallbackSearch}) {
    return DiscogsMarketStats(
      lowest: lowest,
      median: median,
      highest: highest,
      currency: currency,
      fromFallbackSearch: fromFallbackSearch ?? this.fromFallbackSearch,
    );
  }

  String format(double? v) =>
      v == null ? '—' : '${v.toStringAsFixed(2)} $currency';
}
