import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:http/http.dart' as http;

import '../utils/catalog_http.dart';

/// Films — [TMDB](https://www.themoviedb.org/settings/api)
/// Clé : `TMDB_API_KEY` dans `.env`
class TmdbService {
  static String? get _apiKey {
    try {
      if (!dotenv.isInitialized) return null;
      final k = dotenv.env['TMDB_API_KEY']?.trim();
      return k != null && k.isNotEmpty ? k : null;
    } catch (_) {
      return null;
    }
  }

  static bool get isConfigured => _apiKey != null;

  /// Films cinéma uniquement (pas les séries TV).
  static Future<List<Map<String, String>>> searchMovies(String query) async {
    final q = query.trim();
    final key = _apiKey;
    if (key == null || q.length < 2) return [];

    try {
      final uri = Uri.https('api.themoviedb.org', '/3/search/movie', {
        'api_key': key,
        'query': q,
        'language': 'fr-FR',
        'page': '1',
      });
      final response = await http.get(uri, headers: catalogHttpHeaders);
      if (response.statusCode != 200) {
        if (kDebugMode) {
          debugPrint('TMDB movies ${response.statusCode}: ${response.body}');
        }
        return [];
      }

      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final list = data['results'] as List<dynamic>? ?? [];

      return list
          .map((raw) => _mapMovie(raw as Map<String, dynamic>))
          .whereType<Map<String, String>>()
          .toList();
    } catch (e) {
      if (kDebugMode) debugPrint('TMDB search: $e');
      return [];
    }
  }

  /// Compat — films seulement (les écrans utilisent [MovieCatalogService]).
  static Future<List<Map<String, String>>> search(String query) =>
      searchMovies(query);

  /// Films populaires (TMDB).
  static Future<List<Map<String, String>>> popularMovies({int page = 1}) =>
      _listMovies('/3/movie/popular', page: page);

  /// Tendances semaine (meilleure « découverte »).
  static Future<List<Map<String, String>>> trendingMovies({int page = 1}) =>
      _listMovies('/3/trending/movie/week', page: page);

  static Future<List<Map<String, String>>> _listMovies(
    String path, {
    int page = 1,
  }) async {
    final key = _apiKey;
    if (key == null) return [];
    try {
      final uri = Uri.https('api.themoviedb.org', path, {
        'api_key': key,
        'language': 'fr-FR',
        'page': '$page',
      });
      final response = await http.get(uri, headers: catalogHttpHeaders);
      if (response.statusCode != 200) {
        if (kDebugMode) {
          debugPrint('TMDB list ${response.statusCode}: ${response.body}');
        }
        return [];
      }
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final list = data['results'] as List<dynamic>? ?? [];
      return list
          .map((raw) => _mapMovie(raw as Map<String, dynamic>))
          .whereType<Map<String, String>>()
          .toList();
    } catch (e) {
      if (kDebugMode) debugPrint('TMDB list: $e');
      return [];
    }
  }

  static Map<String, String>? _mapMovie(Map<String, dynamic> m) {
    final title = m['title']?.toString();
    if (title == null || title.isEmpty) return null;
    final release = m['release_date']?.toString() ?? '';
    final year = release.length >= 4 ? release.substring(0, 4) : '';
    final poster = m['poster_path']?.toString();
    final vote = m['vote_average'];
    return {
      'title': title,
      'image_url': poster != null ? 'https://image.tmdb.org/t/p/w342$poster' : '',
      'year': year,
      'media_kind': 'movie',
      'physical_format': 'bluray',
      'tmdb_id': m['id']?.toString() ?? '',
      if (vote is num) 'tmdb_rating': vote.toStringAsFixed(1),
      'source': 'tmdb',
    };
  }

  /// Réalisateur principal (credits crew job=Director).
  static Future<String?> fetchDirector(String tmdbId) async {
    final key = _apiKey;
    final id = tmdbId.trim();
    if (key == null || id.isEmpty) return null;
    try {
      final uri = Uri.https('api.themoviedb.org', '/3/movie/$id/credits', {
        'api_key': key,
      });
      final response = await http.get(uri, headers: catalogHttpHeaders);
      if (response.statusCode != 200) return null;
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final crew = data['crew'] as List? ?? const [];
      for (final raw in crew) {
        if (raw is! Map) continue;
        if (raw['job']?.toString() == 'Director') {
          final name = raw['name']?.toString().trim() ?? '';
          if (name.isNotEmpty) return name;
        }
      }
    } catch (e) {
      if (kDebugMode) debugPrint('TMDB credits: $e');
    }
    return null;
  }
}
