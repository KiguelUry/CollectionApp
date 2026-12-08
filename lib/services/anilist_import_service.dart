import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../models/book_subcategory.dart';
import 'anilist_manga_service.dart';
import 'book_series_service.dart';
import 'collection_refresh.dart';
import 'external_import_result.dart';

class AnilistImportEntry {
  final int mediaId;
  final String title;
  final String? coverUrl;
  final String? author;
  final int? volumes;
  final double? score10;
  final String status;
  final bool wishlist;

  const AnilistImportEntry({
    required this.mediaId,
    required this.title,
    this.coverUrl,
    this.author,
    this.volumes,
    this.score10,
    required this.status,
    required this.wishlist,
  });
}

/// Import liste manga AniList (pseudo public, GraphQL sans clé).
abstract final class AnilistImportService {
  static const _endpoint = 'https://graphql.anilist.co';

  static Future<List<AnilistImportEntry>> fetchUserMangaList(
    String username,
  ) async {
    final user = username.trim();
    if (user.isEmpty) return const [];
    const gql = r'''
query ($userName: String) {
  MediaListCollection(userName: $userName, type: MANGA) {
    lists {
      isCustomList
      entries {
        status
        score
        media {
          id
          format
          volumes
          title { romaji english native }
          coverImage { large }
          staff(sort: RELEVANCE, perPage: 6) {
            edges {
              role
              node { name { full } }
            }
          }
        }
      }
    }
  }
}
''';
    final res = await http
        .post(
          Uri.parse(_endpoint),
          headers: const {
            'Content-Type': 'application/json',
            'Accept': 'application/json',
          },
          body: jsonEncode({
            'query': gql,
            'variables': {'userName': user},
          }),
        )
        .timeout(const Duration(seconds: 20));
    if (res.statusCode != 200) {
      throw Exception('AniList a répondu ${res.statusCode}');
    }
    final data = jsonDecode(res.body) as Map<String, dynamic>;
    if (data['errors'] is List && (data['errors'] as List).isNotEmpty) {
      final msg = (data['errors'] as List).first;
      throw Exception(
        msg is Map ? (msg['message']?.toString() ?? 'Erreur AniList') : '$msg',
      );
    }
    final collection =
        data['data']?['MediaListCollection'] as Map<String, dynamic>?;
    final lists = collection?['lists'] as List<dynamic>? ?? const [];
    final out = <AnilistImportEntry>[];
    final seen = <int>{};
    for (final list in lists) {
      if (list is! Map) continue;
      if (list['isCustomList'] == true) continue;
      final entries = list['entries'] as List<dynamic>? ?? const [];
      for (final raw in entries) {
        if (raw is! Map) continue;
        final media = raw['media'];
        if (media is! Map) continue;
        final id = media['id'];
        if (id is! int || !seen.add(id)) continue;
        final titles = media['title'];
        String title = '';
        if (titles is Map) {
          title = (titles['english'] ??
                  titles['romaji'] ??
                  titles['native'] ??
                  '')
              .toString()
              .trim();
        }
        if (title.isEmpty) continue;
        if (AnilistMangaService.looksLikeParasiteTitle(title)) continue;
        final status = raw['status']?.toString() ?? 'PLANNING';
        final score = raw['score'];
        double? score10;
        if (score is num && score > 0) score10 = score.toDouble();
        String? author;
        final staff = media['staff'];
        if (staff is Map) {
          final edges = staff['edges'] as List<dynamic>? ?? const [];
          for (final e in edges) {
            if (e is! Map) continue;
            final role = e['role']?.toString().toLowerCase() ?? '';
            if (role.contains('story') || role.contains('art')) {
              author = e['node']?['name']?['full']?.toString();
              if (author != null && author.isNotEmpty) break;
            }
          }
        }
        final vols = media['volumes'];
        out.add(
          AnilistImportEntry(
            mediaId: id,
            title: title,
            coverUrl: media['coverImage']?['large']?.toString(),
            author: author,
            volumes: vols is int ? vols : int.tryParse('$vols'),
            score10: score10,
            status: status,
            wishlist: status == 'PLANNING' || status == 'CURRENT',
          ),
        );
      }
    }
    return out;
  }

  static Future<ExternalImportResult> importEntries(
    List<AnilistImportEntry> entries, {
    int limit = 60,
  }) async {
    final service = BookSeriesService();
    var imported = 0;
    var skipped = 0;
    var failed = 0;
    var remaining = 0;
    var attemptedNew = 0;
    final errors = <String>[];

    for (final e in entries) {
      try {
        if (attemptedNew >= limit) {
          // Ne pas spammer le réseau : on compte seulement le reste.
          remaining++;
          continue;
        }
        final existing = await service.findSeriesByName(
          e.title,
          BookSubcategory.manga,
        );
        if (existing != null) {
          skipped++;
          continue;
        }
        attemptedNew++;
        final series = await service.findOrCreateSeries(
          name: e.title,
          subcategory: BookSubcategory.manga,
          expectedVolumeCount: e.volumes,
          coverUrl: e.coverUrl,
          author: e.author,
        );
        if (e.volumes != null && e.volumes! > 0) {
          await service.ensureVolumeSlots(series.id, e.volumes!);
        }
        // Marque AniList dans metadata série.
        final meta = Map<String, dynamic>.from(series.metadata);
        meta['anilist_id'] = e.mediaId;
        meta['import_source'] = 'anilist';
        meta['anilist_status'] = e.status;
        await service.updateSeries(series.copyWith(metadata: meta));
        imported++;
        await Future<void>.delayed(const Duration(milliseconds: 100));
      } catch (err) {
        failed++;
        if (errors.length < 8) errors.add('${e.title}: $err');
        if (kDebugMode) debugPrint('AniList import: $err');
      }
    }

    if (imported > 0) CollectionRefresh.instance.bump();
    return ExternalImportResult(
      imported: imported,
      skipped: skipped,
      failed: failed,
      errors: errors,
      sourceTotal: entries.length,
      batchLimit: limit,
      remaining: remaining,
    );
  }
}
