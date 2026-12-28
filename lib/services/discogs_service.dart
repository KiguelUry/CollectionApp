import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/app_brand.dart';
import '../config/app_env.dart';
import '../models/category_metadata.dart';
import '../utils/keyed_catalog_proxy.dart' show catalogUsesServerSecret;
import '../utils/media_catalog_clean.dart';
import 'catalog_unavailable_exception.dart';
import 'discogs_token_store.dart';

/// API Discogs — idéal pour vinyles (pochettes, pressages, catalogues).
/// Token personnel : https://www.discogs.com/settings/developers → `DISCOGS_TOKEN` dans `.env`
class DiscogsService {
  static const _userAgent = kAppHttpUserAgent;

  /// Jeton envoyé par l'app : celui de l'utilisateur, sinon (hors Web
  /// uniquement) celui du `.env` local.
  static String? get _token {
    final own = DiscogsTokenStore.token;
    if (own != null || kIsWeb) return own;
    final t = dotenv.env['DISCOGS_TOKEN']?.trim();
    return (t != null && t.isNotEmpty) ? t : null;
  }

  /// Web sans jeton personnel : la fonction `discogs-api` injecte le sien.
  static bool get isConfigured => _token != null || catalogUsesServerSecret();

  static Map<String, String> get _headers {
    final headers = <String, String>{
      'Accept': 'application/json',
      if (_token != null) 'Authorization': 'Discogs token=$_token',
    };
    if (!kIsWeb) headers['User-Agent'] = _userAgent;
    return headers;
  }

  static final Map<String, Future<http.Response>> _inFlight = {};

  static Future<http.Response> _get(Uri url) {
    final key = url.toString();
    final pending = _inFlight[key];
    if (pending != null) return pending;
    final future = _getOnce(url);
    _inFlight[key] = future;
    future.whenComplete(() {
      if (identical(_inFlight[key], future)) _inFlight.remove(key);
    });
    return future;
  }

  /// Web sans jeton personnel : Edge Function Supabase (Discogs bride l'IP du
  /// Worker Cloudflare). Avec un jeton ou hors Web : appel direct.
  @visibleForTesting
  static Uri requestUriFor(Uri url, {required bool web, required bool token}) {
    if (!web || token) return url;
    final base = AppEnv.supabaseUrl.replaceAll(RegExp(r'/+$'), '');
    return Uri.parse('$base/functions/v1/discogs-api')
        .replace(queryParameters: {'url': url.toString()});
  }

  /// La fonction n'accepte que les utilisateurs connectés.
  static Map<String, String> get _relayHeaders {
    final session = Supabase.instance.client.auth.currentSession;
    return {
      'Accept': 'application/json',
      'apikey': AppEnv.supabaseAnonKey,
      if (session != null) 'Authorization': 'Bearer ${session.accessToken}',
    };
  }

  static Future<http.Response> _send(Uri url) {
    final uri = requestUriFor(url, web: kIsWeb, token: _token != null);
    return http.get(uri, headers: uri == url ? _headers : _relayHeaders);
  }

  static Future<http.Response> _getOnce(Uri url) async {
    var response = await _send(url);
    if (response.statusCode == 429) {
      await Future<void>.delayed(const Duration(milliseconds: 1100));
      response = await _send(url);
    }
    return response;
  }

  /// Recherche exacte (code-barres, n° catalogue). Lève
  /// [CatalogUnavailableException] plutôt que de répondre « rien ».
  static Future<List<dynamic>> _exactSearch(Uri url) async {
    try {
      final response = await _get(url);
      if (response.statusCode != 200) {
        throw CatalogUnavailableException.fromStatus(
          'Discogs',
          response.statusCode,
        );
      }
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      return data['results'] as List<dynamic>? ?? const [];
    } on CatalogUnavailableException {
      rethrow;
    } catch (e) {
      if (kDebugMode) debugPrint('Discogs exact search: $e');
      throw const CatalogUnavailableException('Discogs');
    }
  }

  static String? _formatParam(MediaFormat format) => switch (format) {
    MediaFormat.vinyl => 'Vinyl',
    MediaFormat.cd => 'CD',
    MediaFormat.cassette => 'Cassette',
  };

  static Future<List<Map<String, String>>> searchReleases(
    String query, {
    MediaFormat? format = MediaFormat.vinyl,
    int limit = 20,
  }) async {
    if (!isConfigured) return [];
    final q = query.trim();
    if (q.length < 2) return [];

    try {
      final fmt = format == null ? null : _formatParam(format);
      final url = Uri.https('api.discogs.com', '/database/search', {
        'q': q,
        'type': 'release',
        'format': ?fmt,
        'per_page': '${limit.clamp(1, 50)}',
      });
      final response = await _get(url);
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

  /// Découverte : mix want/hot/have + page rotative (+ style optionnel).
  static Future<List<Map<String, String>>> discoverPopular({
    MediaFormat format = MediaFormat.vinyl,
    int limit = 24,
    int? page,
    String? style,
    String? sort,
    String sortOrder = 'desc',
    bool shuffle = true,
  }) async {
    if (!isConfigured) return [];
    try {
      final fmt = _formatParam(format);
      final sorts = const ['want', 'hot', 'have'];
      final resolvedSort =
          sort ?? sorts[DateTime.now().millisecondsSinceEpoch % sorts.length];
      final resolvedPage =
          page ?? (DateTime.now().millisecondsSinceEpoch % 10) + 1;
      final url = Uri.https('api.discogs.com', '/database/search', {
        'type': 'release',
        'format': ?fmt,
        if (style != null && style.isNotEmpty) 'style': style,
        'sort': resolvedSort,
        'sort_order': sortOrder,
        'page': '$resolvedPage',
        'per_page': '${limit.clamp(1, 50)}',
      });
      final response = await _get(url);
      if (response.statusCode != 200) return [];
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final results = data['results'] as List<dynamic>? ?? [];
      final out = <Map<String, String>>[];
      for (final raw in results) {
        final mapped = _mapSearchResult(raw as Map<String, dynamic>);
        if (mapped != null) out.add(mapped);
      }
      if (shuffle) out.shuffle();
      return out;
    } catch (e) {
      if (kDebugMode) debugPrint('Discogs discover: $e');
      return [];
    }
  }

  static Future<Map<String, String>?> lookupByBarcode(
    String barcode, {
    MediaFormat? format,
  }) async {
    if (!isConfigured) return null;
    final cleaned = barcode.replaceAll(RegExp(r'\D'), '');
    if (cleaned.length < 8) return null;

    // D’abord sans filtre format : l’EAN détermine CD vs vinyle.
    final unrestricted = await _barcodeSearch(cleaned, format: null);
    if (unrestricted != null) return unrestricted;
    if (format != null) {
      return _barcodeSearch(cleaned, format: format);
    }
    return null;
  }

  /// Recherche par n° catalogue Discogs (ex. ABCS 1502).
  static Future<Map<String, String>?> lookupByCatno(
    String catno, {
    MediaFormat? format,
  }) async {
    if (!isConfigured) return null;
    final q = catno.trim();
    if (q.length < 3) return null;
    final fmt = format == null ? null : _formatParam(format);
    final url = Uri.https('api.discogs.com', '/database/search', {
      'catno': q,
      'type': 'release',
      'format': ?fmt,
      'per_page': '8',
    });
    for (final raw in await _exactSearch(url)) {
      final mapped = _mapSearchResult(raw as Map<String, dynamic>);
      if (mapped != null) return enrichReleaseImages(mapped);
    }
    return null;
  }

  static Future<Map<String, String>?> _barcodeSearch(
    String cleaned, {
    MediaFormat? format,
  }) async {
    final fmt = format == null ? null : _formatParam(format);
    final url = Uri.https('api.discogs.com', '/database/search', {
      'barcode': cleaned,
      'type': 'release',
      'format': ?fmt,
      'per_page': '8',
    });
    for (final raw in await _exactSearch(url)) {
      final mapped = _mapSearchResult(raw as Map<String, dynamic>);
      if (mapped != null) {
        mapped['barcode'] = cleaned;
        return enrichReleaseImages(mapped);
      }
    }
    return null;
  }

  /// Remplace la vignette par la plus grande image primaire du release.
  static Future<Map<String, String>> enrichReleaseImages(
    Map<String, String> mapped,
  ) async {
    final id = mapped['discogs_release_id'];
    if (id == null || id.isEmpty) return mapped;
    try {
      final url = Uri.https('api.discogs.com', '/releases/$id');
      final response = await _get(url);
      if (response.statusCode != 200) return mapped;
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final images = data['images'] as List<dynamic>? ?? const [];
      String? best;
      for (final raw in images) {
        if (raw is! Map) continue;
        final type = raw['type']?.toString();
        final uri = raw['uri']?.toString();
        if (uri == null || uri.isEmpty) continue;
        if (type == 'primary') {
          best = uri;
          break;
        }
        best ??= uri;
      }
      if (best != null) mapped['image_url'] = best;
      // Formats + descriptions (33 RPM, Limited…) depuis la fiche release.
      final formats = data['formats'] as List<dynamic>? ?? const [];
      final labels = <String>[];
      for (final f in formats) {
        if (f is! Map) continue;
        if (f['name'] != null) labels.add(f['name'].toString());
        final descs = f['descriptions'];
        if (descs is List) {
          for (final d in descs) {
            final s = d?.toString() ?? '';
            if (s.isNotEmpty) labels.add(s);
          }
        }
      }
      if (labels.isNotEmpty) {
        mapped['pressing_format'] = labels.join(', ');
        mapped['format'] = mediaFormatFromLabels(labels).dbValue;
        final rpm = vinylRpmFromLabels(labels);
        if (rpm != null) mapped['rpm'] = rpm;
      }
      final artists = data['artists'] as List<dynamic>? ?? const [];
      if (artists.isNotEmpty && artists.first is Map) {
        final name = (artists.first as Map)['name']?.toString() ?? '';
        if (name.isNotEmpty) {
          mapped['artist'] = cleanDiscogsArtistName(name);
        }
      }
    } catch (e) {
      if (kDebugMode) debugPrint('Discogs enrich: $e');
    }
    return mapped;
  }

  /// Pistes d’un release Discogs (`position`, `title`, `duration`).
  static Future<List<DiscogsTrack>> fetchReleaseTracklist(
    String releaseId,
  ) async {
    if (!isConfigured) return [];
    final id = releaseId.trim();
    if (id.isEmpty) return [];
    try {
      final url = Uri.https('api.discogs.com', '/releases/$id');
      final response = await _get(url);
      if (response.statusCode != 200) return [];
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      return _parseTracklist(data['tracklist'] as List<dynamic>?);
    } catch (e) {
      if (kDebugMode) debugPrint('Discogs tracklist: $e');
      return [];
    }
  }

  /// Master → main_release puis tracklist.
  static Future<List<DiscogsTrack>> fetchMasterTracklist(
    String masterId,
  ) async {
    if (!isConfigured) return [];
    final id = masterId.trim();
    if (id.isEmpty) return [];
    try {
      final url = Uri.https('api.discogs.com', '/masters/$id');
      final response = await _get(url);
      if (response.statusCode != 200) return [];
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final mainId = data['main_release']?.toString() ?? '';
      if (mainId.isEmpty) return [];
      return fetchReleaseTracklist(mainId);
    } catch (e) {
      if (kDebugMode) debugPrint('Discogs master tracklist: $e');
      return [];
    }
  }

  static Future<List<DiscogsTrack>> fetchTracklistForHit(
    Map<String, String> hit,
  ) async {
    final releaseId = hit['discogs_release_id']?.trim() ?? '';
    if (releaseId.isNotEmpty) {
      final tracks = await fetchReleaseTracklist(releaseId);
      if (tracks.isNotEmpty) return tracks;
    }
    final masterId = hit['discogs_master_id']?.trim() ?? '';
    if (masterId.isNotEmpty) {
      return fetchMasterTracklist(masterId);
    }
    return [];
  }

  static List<DiscogsTrack> _parseTracklist(List<dynamic>? raw) {
    if (raw == null || raw.isEmpty) return [];
    final out = <DiscogsTrack>[];
    for (final t in raw) {
      if (t is! Map) continue;
      final type = t['type']?.toString() ?? 'track';
      if (type != 'track' && type != 'index') continue;
      final title = t['title']?.toString().trim() ?? '';
      if (title.isEmpty) continue;
      out.add(
        DiscogsTrack(
          position: t['position']?.toString() ?? '',
          title: title,
          duration: t['duration']?.toString() ?? '',
          isHeading: type == 'index',
        ),
      );
    }
    return out;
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
      artist = cleanDiscogsArtistName(fullTitle.substring(0, dash).trim());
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
    final formatStrings = formats.map((e) => e.toString()).toList();
    final formatLabel = formatStrings.join(', ');
    final detected = mediaFormatFromLabels(formatStrings);
    final rpm = vinylRpmFromLabels(formatStrings);

    final barcodes = r['barcode'] as List<dynamic>? ?? const [];
    final barcode = barcodes.isNotEmpty ? barcodes.first.toString() : '';
    final masterId = r['master_id']?.toString() ?? '';
    final community = r['community'];
    String want = '';
    String have = '';
    if (community is Map) {
      want = community['want']?.toString() ?? '';
      have = community['have']?.toString() ?? '';
    }

    return {
      'title': title,
      'artist': artist,
      'year': year,
      'image_url': imageUrl,
      'discogs_release_id': '$id',
      if (masterId.isNotEmpty) 'discogs_master_id': masterId,
      'format': detected.dbValue,
      if (label.isNotEmpty) 'label': label,
      if (catnos.isNotEmpty) 'catalog_number': catnos,
      if (country.isNotEmpty) 'country': country,
      if (formatLabel.isNotEmpty) 'pressing_format': formatLabel,
      'rpm': ?rpm,
      if (barcode.isNotEmpty) 'barcode': barcode,
      if (want.isNotEmpty) 'discogs_want': want,
      if (have.isNotEmpty) 'discogs_have': have,
      'source': 'discogs',
    };
  }

  /// Masters d’un artiste triés par want Discogs (proxy « succès »).
  static Future<List<Map<String, String>>> searchArtistMastersPopular(
    String artistName, {
    int limit = 50,
  }) async {
    if (!isConfigured) return [];
    final q = artistName.trim();
    if (q.length < 2) return [];
    try {
      final url = Uri.https('api.discogs.com', '/database/search', {
        'artist': q,
        'type': 'master',
        'sort': 'want',
        'sort_order': 'desc',
        'per_page': '${limit.clamp(1, 100)}',
      });
      final response = await _get(url);
      if (response.statusCode != 200) return [];
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final results = data['results'] as List<dynamic>? ?? [];
      final out = <Map<String, String>>[];
      for (final raw in results) {
        if (raw is! Map) continue;
        // Master search hits: type master, id = master id.
        final id = raw['id']?.toString() ?? '';
        final title = raw['title']?.toString() ?? '';
        if (id.isEmpty || title.isEmpty) continue;
        var artist = '';
        var albumTitle = title;
        final dash = title.indexOf(' - ');
        if (dash > 0) {
          artist = cleanDiscogsArtistName(title.substring(0, dash).trim());
          albumTitle = title.substring(dash + 3).trim();
        }
        final community = raw['community'];
        String want = '';
        String have = '';
        if (community is Map) {
          want = community['want']?.toString() ?? '';
          have = community['have']?.toString() ?? '';
        }
        out.add({
          'title': albumTitle,
          'artist': artist.isNotEmpty ? artist : cleanDiscogsArtistName(q),
          'year': raw['year']?.toString() ?? '',
          'image_url': (raw['cover_image'] ?? raw['thumb'])?.toString() ?? '',
          'discogs_master_id': id,
          if (want.isNotEmpty) 'discogs_want': want,
          if (have.isNotEmpty) 'discogs_have': have,
          'source': 'discogs',
        });
      }
      return out;
    } catch (e) {
      if (kDebugMode) debugPrint('Discogs artist masters: $e');
      return [];
    }
  }

  /// Stats communauté d’un master (want / have / note).
  static Future<Map<String, String>?> fetchMasterCommunity(
    String masterId,
  ) async {
    if (!isConfigured) return null;
    final id = masterId.trim();
    if (id.isEmpty) return null;
    try {
      final url = Uri.https('api.discogs.com', '/masters/$id');
      final response = await _get(url);
      if (response.statusCode != 200) return null;
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final community = data['community'];
      if (community is! Map) return null;
      final rating = community['rating'];
      final avg = rating is Map ? rating['average']?.toString() ?? '' : '';
      final count = rating is Map ? rating['count']?.toString() ?? '' : '';
      return {
        if (community['want'] != null)
          'discogs_want': community['want'].toString(),
        if (community['have'] != null)
          'discogs_have': community['have'].toString(),
        if (avg.isNotEmpty) 'discogs_rating': avg,
        if (count.isNotEmpty) 'discogs_rating_count': count,
      };
    } catch (e) {
      if (kDebugMode) debugPrint('Discogs master community: $e');
      return null;
    }
  }

  /// Collection Discogs d’un utilisateur (dossier « All » = 0).
  /// Le token app suffit si la collection est publique, ou si c’est ton compte.
  static Future<List<Map<String, String>>> fetchUserCollection(
    String username, {
    int maxPages = 5,
    int perPage = 100,
  }) async {
    if (!isConfigured) return [];
    final user = username.trim();
    if (user.isEmpty) return [];
    final out = <Map<String, String>>[];
    try {
      for (var page = 1; page <= maxPages; page++) {
        final url = Uri.https(
          'api.discogs.com',
          '/users/$user/collection/folders/0/releases',
          {
            'page': '$page',
            'per_page': '${perPage.clamp(1, 100)}',
            'sort': 'added',
            'sort_order': 'desc',
          },
        );
        final response = await _get(url);
        if (response.statusCode != 200) break;
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        final releases = data['releases'] as List<dynamic>? ?? [];
        if (releases.isEmpty) break;
        for (final raw in releases) {
          if (raw is! Map<String, dynamic>) continue;
          final basic = raw['basic_information'] as Map<String, dynamic>?;
          if (basic == null) continue;
          final mapped = _mapCollectionRelease(basic);
          if (mapped != null) out.add(mapped);
        }
        final pagination = data['pagination'] as Map<String, dynamic>?;
        final pages = pagination?['pages'];
        if (pages is num && page >= pages.toInt()) break;
        await Future<void>.delayed(const Duration(milliseconds: 220));
      }
    } catch (e) {
      if (kDebugMode) debugPrint('Discogs collection: $e');
    }
    return out;
  }

  static Map<String, String>? _mapCollectionRelease(Map<String, dynamic> r) {
    final id = r['id'];
    if (id == null) return null;
    final title = r['title']?.toString().trim() ?? '';
    if (title.isEmpty) return null;
    final artists = r['artists'] as List<dynamic>? ?? const [];
    var artist = '';
    if (artists.isNotEmpty && artists.first is Map) {
      artist = cleanDiscogsArtistName(
        (artists.first as Map)['name']?.toString() ?? '',
      );
    }
    final year = r['year']?.toString() ?? '';
    final thumb = r['thumb']?.toString() ?? '';
    final cover = r['cover_image']?.toString() ?? '';
    final imageUrl = cover.isNotEmpty ? cover : thumb;
    final formats = r['formats'] as List<dynamic>? ?? const [];
    final formatNames = <String>[];
    for (final f in formats) {
      if (f is Map && f['name'] != null) formatNames.add(f['name'].toString());
    }
    final formatLabel = formatNames.join(', ');
    final mediaFormat = mediaFormatFromLabels(formatNames).dbValue;
    final labels = r['labels'] as List<dynamic>? ?? const [];
    final label = labels.isNotEmpty && labels.first is Map
        ? (labels.first as Map)['name']?.toString() ?? ''
        : '';
    return {
      'title': title,
      'artist': artist,
      'year': year,
      'image_url': imageUrl,
      'discogs_release_id': '$id',
      'format': mediaFormat,
      if (formatLabel.isNotEmpty) 'pressing_format': formatLabel,
      if (label.isNotEmpty) 'label': label,
      'source': 'discogs',
    };
  }

  /// Prix marché Discogs (min / médian / max) pour un release.
  static Future<DiscogsMarketStats?> fetchMarketStats(int releaseId) async {
    if (!isConfigured) return null;
    try {
      final url = Uri.https('api.discogs.com', '/marketplace/stats/$releaseId');
      final response = await _get(url);
      if (response.statusCode != 200) return null;

      final prices = _parseMarketStats(response.body);
      final community = await fetchCommunityHaveWant(releaseId);
      if (prices == null && community == null) return null;
      return (prices ?? DiscogsMarketStats.empty(resolvedReleaseId: releaseId))
          .copyWith(
            resolvedReleaseId: releaseId,
            have: community?.$1,
            want: community?.$2,
          );
    } catch (e) {
      if (kDebugMode) debugPrint('Discogs market stats: $e');
      return null;
    }
  }

  /// have / want Discogs (signal utile si pas d’annonces).
  static Future<(int, int)?> fetchCommunityHaveWant(int releaseId) async {
    if (!isConfigured) return null;
    try {
      final url = Uri.https('api.discogs.com', '/releases/$releaseId');
      final response = await _get(url);
      if (response.statusCode != 200) return null;
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final community = data['community'];
      if (community is! Map) return null;
      final have = (community['have'] as num?)?.toInt();
      final want = (community['want'] as num?)?.toInt();
      if (have == null && want == null) return null;
      return (have ?? 0, want ?? 0);
    } catch (e) {
      if (kDebugMode) debugPrint('Discogs community: $e');
      return null;
    }
  }

  static String marketplaceUrl(int releaseId) =>
      'https://www.discogs.com/sell/list?release_id=$releaseId';

  static String releaseUrl(int releaseId) =>
      'https://www.discogs.com/release/$releaseId';

  /// Nom du compte lié à [token], ou null si Discogs le refuse.
  /// Lève [CatalogUnavailableException] si la vérification est impossible.
  static Future<String?> verifyToken(String token) async {
    final http.Response response;
    try {
      response = await http.get(
        Uri.https('api.discogs.com', '/oauth/identity'),
        headers: {..._headers, 'Authorization': 'Discogs token=${token.trim()}'},
      );
    } catch (_) {
      throw const CatalogUnavailableException('Discogs');
    }
    if (response.statusCode == 401 || response.statusCode == 403) return null;
    if (response.statusCode != 200) {
      throw CatalogUnavailableException.fromStatus(
        'Discogs',
        response.statusCode,
      );
    }
    final data = jsonDecode(response.body) as Map<String, dynamic>;
    return data['username']?.toString() ?? '';
  }

  /// Recherche artiste Discogs.
  static Future<List<Map<String, String>>> searchArtists(
    String query, {
    int limit = 8,
  }) async {
    if (!isConfigured) return [];
    final q = query.trim();
    if (q.length < 2) return [];
    try {
      final url = Uri.https('api.discogs.com', '/database/search', {
        'q': q,
        'type': 'artist',
        'per_page': '${limit.clamp(1, 25)}',
      });
      final response = await _get(url);
      if (response.statusCode != 200) return [];
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final results = data['results'] as List<dynamic>? ?? [];
      final out = <Map<String, String>>[];
      for (final raw in results) {
        if (raw is! Map) continue;
        final id = raw['id']?.toString();
        final title = raw['title']?.toString() ?? '';
        if (id == null || title.isEmpty) continue;
        out.add({
          'discogs_artist_id': id,
          'name': cleanDiscogsArtistName(title),
          'image_url': (raw['cover_image'] ?? raw['thumb'])?.toString() ?? '',
          'source': 'discogs',
        });
      }
      return out;
    } catch (e) {
      if (kDebugMode) debugPrint('Discogs artists: $e');
      return [];
    }
  }

  /// Releases / masters d’un artiste Discogs.
  static Future<List<Map<String, String>>> fetchArtistReleases(
    String artistId, {
    int limit = 50,
  }) async {
    if (!isConfigured) return [];
    final id = artistId.trim();
    if (id.isEmpty) return [];
    try {
      final url = Uri.https('api.discogs.com', '/artists/$id/releases', {
        'sort': 'year',
        'sort_order': 'desc',
        'per_page': '${limit.clamp(1, 100)}',
      });
      final response = await _get(url);
      if (response.statusCode != 200) return [];
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final releases = data['releases'] as List<dynamic>? ?? [];
      final out = <Map<String, String>>[];
      final seenTitles = <String>{};
      for (final raw in releases) {
        if (raw is! Map) continue;
        final title = raw['title']?.toString() ?? '';
        if (title.isEmpty) continue;
        final role = raw['role']?.toString().toLowerCase() ?? '';
        if (role.isNotEmpty && role != 'main' && !role.contains('main')) {
          // Garde Main ; ignore Appearance trop bruités.
          if (role == 'appearance' || role == 'unofficial') continue;
        }
        final key = title.toLowerCase();
        if (seenTitles.contains(key)) continue;
        seenTitles.add(key);
        final type = raw['type']?.toString() ?? 'release';
        final rid = raw['id']?.toString() ?? '';
        out.add({
          'title': title,
          'year': raw['year']?.toString() ?? '',
          'image_url': raw['thumb']?.toString() ?? '',
          if (type == 'master') 'discogs_master_id': rid,
          if (type != 'master') 'discogs_release_id': rid,
          'artist': '',
          'source': 'discogs',
        });
      }
      return out;
    } catch (e) {
      if (kDebugMode) debugPrint('Discogs artist releases: $e');
      return [];
    }
  }

  /// Versions d’un master Discogs (pressages).
  static Future<List<Map<String, String>>> fetchMasterVersions(
    String masterId, {
    int limit = 40,
  }) async {
    if (!isConfigured) return [];
    final id = masterId.trim();
    if (id.isEmpty) return [];
    try {
      final url = Uri.https('api.discogs.com', '/masters/$id/versions', {
        'per_page': '${limit.clamp(1, 100)}',
      });
      final response = await _get(url);
      if (response.statusCode != 200) return [];
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final versions = data['versions'] as List<dynamic>? ?? [];
      final out = <Map<String, String>>[];
      for (final raw in versions) {
        if (raw is! Map) continue;
        final title = raw['title']?.toString() ?? '';
        final rid = raw['id']?.toString() ?? '';
        if (rid.isEmpty) continue;
        final formats = raw['format']?.toString() ?? '';
        final fmt = mediaFormatFromLabels([formats]);
        final rpm = vinylRpmFromLabels([formats]);
        out.add({
          'title': title,
          'year': raw['released']?.toString() ?? '',
          'country': raw['country']?.toString() ?? '',
          'label': raw['label']?.toString() ?? '',
          'catalog_number': raw['catno']?.toString() ?? '',
          'pressing_format': formats,
          'format': fmt.dbValue,
          'rpm': ?rpm,
          'image_url': raw['thumb']?.toString() ?? '',
          'discogs_release_id': rid,
          'discogs_master_id': id,
          'source': 'discogs',
        });
      }
      return out;
    } catch (e) {
      if (kDebugMode) debugPrint('Discogs master versions: $e');
      return [];
    }
  }

  /// Groupe les hits recherche par master / artiste+titre.
  static List<MediaAlbumGroup> groupSearchHits(List<Map<String, String>> rows) {
    final buckets = <String, List<Map<String, String>>>{};
    for (final r in rows) {
      final master = r['discogs_master_id'] ?? '';
      final artist = (r['artist'] ?? '').toLowerCase().trim();
      final title = (r['title'] ?? '').toLowerCase().trim();
      final key = master.isNotEmpty ? 'm:$master' : 't:$artist|$title';
      buckets.putIfAbsent(key, () => []).add(r);
    }
    final groups = <MediaAlbumGroup>[];
    for (final e in buckets.entries) {
      final variants = e.value;
      variants.sort((a, b) {
        final ya = int.tryParse(a['year'] ?? '') ?? 0;
        final yb = int.tryParse(b['year'] ?? '') ?? 0;
        return yb.compareTo(ya);
      });
      final head = Map<String, String>.from(variants.first);
      groups.add(MediaAlbumGroup(representative: head, variants: variants));
    }
    return groups;
  }

  /// ID exact puis recherche artiste + titre (plusieurs éditions).
  static Future<DiscogsMarketStats?> fetchMarketStatsWithFallback({
    int? releaseId,
    String? artist,
    String? title,
    MediaFormat? format,
  }) async {
    if (releaseId != null) {
      final direct = await fetchMarketStats(releaseId);
      if (direct != null) {
        return direct.copyWith(resolvedReleaseId: releaseId);
      }
    }

    final cleanArtist = cleanDiscogsArtistName(artist ?? '');
    final parts = <String>[
      if (cleanArtist.isNotEmpty) cleanArtist,
      if (title != null && title.trim().isNotEmpty) title.trim(),
    ];
    if (parts.isEmpty) {
      if (releaseId != null) {
        return DiscogsMarketStats.empty(resolvedReleaseId: releaseId);
      }
      return null;
    }

    // 1) même format si fourni, 2) tous formats.
    final queries = <MediaFormat?>[?format, null];
    for (final fmt in queries) {
      final results = await searchReleases(
        parts.join(' '),
        format: fmt,
        limit: 10,
      );
      for (final hit in results) {
        final id = int.tryParse(hit['discogs_release_id'] ?? '');
        if (id == null) continue;
        final stats = await fetchMarketStats(id);
        if (stats != null && (stats.hasPrices || stats.hasCommunity)) {
          return stats.copyWith(
            fromFallbackSearch: true,
            resolvedReleaseId: id,
          );
        }
      }
    }
    if (releaseId != null) {
      return DiscogsMarketStats.empty(resolvedReleaseId: releaseId);
    }
    return null;
  }

  static DiscogsMarketStats? _parseMarketStats(String body) {
    try {
      final data = jsonDecode(body) as Map<String, dynamic>;
      final lowest = parseDiscogsPrice(data['lowest_price']);
      final median = parseDiscogsPrice(data['median_price']);
      final highest = parseDiscogsPrice(data['highest_price']);
      if (lowest == null && median == null && highest == null) return null;

      return DiscogsMarketStats(
        lowest: lowest,
        median: median,
        highest: highest,
        currency:
            discogsPriceCurrency(data['lowest_price']) ??
            discogsPriceCurrency(data['median_price']) ??
            data['currency'] as String? ??
            'EUR',
      );
    } catch (_) {
      return null;
    }
  }
}

/// Prix Discogs : nombre, texte, ou objet `{value, currency}`.
double? parseDiscogsPrice(dynamic value) {
  if (value == null) return null;
  if (value is num) return value.toDouble();
  if (value is Map) return parseDiscogsPrice(value['value']);
  final raw = value.toString().trim().replaceAll(',', '.');
  if (raw.isEmpty) return null;
  return double.tryParse(raw);
}

String? discogsPriceCurrency(dynamic value) {
  if (value is Map) {
    final currency = value['currency']?.toString().trim();
    if (currency != null && currency.isNotEmpty) return currency;
  }
  return null;
}

class DiscogsMarketStats {
  final double? lowest;
  final double? median;
  final double? highest;
  final String currency;
  final bool fromFallbackSearch;
  final int? resolvedReleaseId;
  final int? have;
  final int? want;

  const DiscogsMarketStats({
    this.lowest,
    this.median,
    this.highest,
    this.currency = 'EUR',
    this.fromFallbackSearch = false,
    this.resolvedReleaseId,
    this.have,
    this.want,
  });

  factory DiscogsMarketStats.empty({int? resolvedReleaseId}) {
    return DiscogsMarketStats(resolvedReleaseId: resolvedReleaseId);
  }

  bool get hasPrices => lowest != null || median != null || highest != null;

  bool get hasCommunity =>
      (have != null && have! > 0) || (want != null && want! > 0);

  DiscogsMarketStats copyWith({
    bool? fromFallbackSearch,
    int? resolvedReleaseId,
    int? have,
    int? want,
  }) {
    return DiscogsMarketStats(
      lowest: lowest,
      median: median,
      highest: highest,
      currency: currency,
      fromFallbackSearch: fromFallbackSearch ?? this.fromFallbackSearch,
      resolvedReleaseId: resolvedReleaseId ?? this.resolvedReleaseId,
      have: have ?? this.have,
      want: want ?? this.want,
    );
  }

  String format(double? v) =>
      v == null ? '—' : '${v.toStringAsFixed(2)} $currency';
}

class DiscogsTrack {
  final String position;
  final String title;
  final String duration;
  final bool isHeading;

  const DiscogsTrack({
    required this.position,
    required this.title,
    this.duration = '',
    this.isHeading = false,
  });
}

/// Album distinct (master) + ses pressages / variants recherche.
class MediaAlbumGroup {
  final Map<String, String> representative;
  final List<Map<String, String>> variants;

  const MediaAlbumGroup({required this.representative, required this.variants});

  int get pressingCount => variants.length;
}
