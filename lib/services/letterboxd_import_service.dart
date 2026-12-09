import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/collection_category.dart';
import '../models/movie_watch_status.dart';
import 'collection_refresh.dart';
import 'inventory_service.dart';
import 'movie_catalog_service.dart';

class LetterboxdImportRow {
  final String title;
  final int? year;
  final String? letterboxdUri;
  final double? rating5;
  final bool wishlist;

  const LetterboxdImportRow({
    required this.title,
    this.year,
    this.letterboxdUri,
    this.rating5,
    this.wishlist = false,
  });
}

class LetterboxdImportResult {
  final int imported;
  final int skipped;
  final int failed;
  final List<String> errors;
  final int? sourceTotal;
  final int? batchLimit;
  final int? remaining;

  const LetterboxdImportResult({
    required this.imported,
    required this.skipped,
    required this.failed,
    this.errors = const [],
    this.sourceTotal,
    this.batchLimit,
    this.remaining,
  });

  String get summary {
    var s =
        '$imported importés, $skipped déjà présents'
        '${failed > 0 ? ', $failed échecs' : ''}';
    final left = remaining;
    if (left != null && left > 0) {
      s += ' — encore ~$left à importer, relance pour continuer';
    } else if (sourceTotal != null && imported + skipped > 0) {
      s += ' — fichier couvert';
    }
    return s;
  }
}

/// Import one-shot depuis un export Letterboxd (CSV ou ZIP).
abstract final class LetterboxdImportService {
  /// Extrait le CSV pertinent d’un ZIP Letterboxd (export Settings → Data).
  static String? extractCsvFromZip(
    List<int> bytes, {
    required bool wishlist,
  }) {
    final archive = ZipDecoder().decodeBytes(bytes, verify: false);
    final wanted = wishlist
        ? const ['watchlist.csv']
        : const ['watched.csv', 'diary.csv', 'ratings.csv'];

    String? pick(String name) {
      final lower = name.toLowerCase();
      for (final f in archive.files) {
        if (!f.isFile) continue;
        final path = f.name.replaceAll('\\', '/');
        final base = path.split('/').last.toLowerCase();
        if (base == lower) {
          final data = f.content as List<int>;
          return utf8.decode(data, allowMalformed: true);
        }
      }
      return null;
    }

    for (final name in wanted) {
      final csv = pick(name);
      if (csv != null && csv.trim().isNotEmpty) return csv;
    }
    return null;
  }

  static List<LetterboxdImportRow> parseCsv(
    String raw, {
    bool asWishlist = false,
  }) {
    final lines = _splitCsvLines(raw);
    if (lines.isEmpty) return const [];
    final header = lines.first.map((c) => c.trim().toLowerCase()).toList();
    final nameIdx = _col(header, const ['name', 'title']);
    if (nameIdx < 0) return const [];
    final yearIdx = _col(header, const ['year']);
    final uriIdx = _col(header, const ['letterboxd uri', 'letterboxduri', 'url']);
    final ratingIdx = _col(header, const ['rating']);

    final out = <LetterboxdImportRow>[];
    final seen = <String>{};
    for (final row in lines.skip(1)) {
      if (row.isEmpty) continue;
      final title = nameIdx < row.length ? row[nameIdx].trim() : '';
      if (title.isEmpty) continue;
      final year = yearIdx >= 0 && yearIdx < row.length
          ? int.tryParse(row[yearIdx].trim())
          : null;
      final key = '${title.toLowerCase()}|${year ?? ''}';
      if (!seen.add(key)) continue;
      final rating = ratingIdx >= 0 && ratingIdx < row.length
          ? double.tryParse(row[ratingIdx].trim().replaceAll(',', '.'))
          : null;
      final uri = uriIdx >= 0 && uriIdx < row.length
          ? row[uriIdx].trim()
          : null;
      out.add(
        LetterboxdImportRow(
          title: title,
          year: year,
          letterboxdUri: (uri == null || uri.isEmpty) ? null : uri,
          rating5: rating,
          wishlist: asWishlist,
        ),
      );
    }
    return out;
  }

  /// Importe jusqu’à [limit] **nouveaux** films (les déjà présents ne consomment pas le quota).
  static Future<LetterboxdImportResult> importRows(
    List<LetterboxdImportRow> rows, {
    int limit = 80,
  }) async {
    final userId = Supabase.instance.client.auth.currentUser?.id;
    if (userId == null) {
      throw Exception('Non connecté');
    }
    final client = Supabase.instance.client;
    var imported = 0;
    var skipped = 0;
    var failed = 0;
    final errors = <String>[];

    final existing = await InventoryService().fetchRows(
      category: CollectionCategory.movie.dbValue,
    );
    final existingKeys = <String>{};
    for (final m in existing) {
      final title = (m['title']?.toString() ?? '').toLowerCase().trim();
      final year = m['metadata'] is Map
          ? (m['metadata']['year'] ?? m['metadata']['year_published'])
              ?.toString()
          : null;
      if (title.isNotEmpty) existingKeys.add('$title|${year ?? ''}');
      final lb = m['metadata'] is Map
          ? m['metadata']['letterboxd_uri']?.toString()
          : null;
      if (lb != null && lb.isNotEmpty) existingKeys.add('uri:$lb');
    }

    var remaining = 0;
    var attemptedNew = 0;
    for (final row in rows) {
      final key = '${row.title.toLowerCase()}|${row.year ?? ''}';
      final already = existingKeys.contains(key) ||
          (row.letterboxdUri != null &&
              existingKeys.contains('uri:${row.letterboxdUri}'));
      if (already) {
        skipped++;
        continue;
      }
      if (attemptedNew >= limit) {
        remaining++;
        continue;
      }
      attemptedNew++;
      try {
        final hits = await MovieCatalogService.search(row.title);
        Map<String, String>? hit;
        if (hits.isNotEmpty) {
          if (row.year != null) {
            for (final h in hits) {
              final y = h['year'] ?? '';
              final sub = h['subtitle'] ?? '';
              if (y == '${row.year}' || sub.contains('${row.year}')) {
                hit = h;
                break;
              }
            }
          }
          hit ??= hits.first;
        }

        final title = hit?['title'] ?? row.title;
        final image = hit?['image_url'] ?? hit?['image'];
        final meta = <String, dynamic>{
          if (hit != null) ...hit,
          if (row.year != null) 'year': row.year,
          if (row.letterboxdUri != null) 'letterboxd_uri': row.letterboxdUri,
          'import_source': 'letterboxd',
          'watch_status': row.wishlist
              ? MovieWatchStatus.toWatch.dbValue
              : MovieWatchStatus.watched.dbValue,
        };
        meta.remove('title');
        meta.remove('image_url');
        meta.remove('image');

        final rating = row.rating5;
        await client.from('collection_items').insert({
          'title': title,
          'category': CollectionCategory.movie.dbValue,
          'added_by': userId,
          'location_user_id': userId,
          'quantity': row.wishlist ? 0 : 1,
          'is_wishlist': row.wishlist,
          if (image != null && image.isNotEmpty) 'image_url': image,
          if (rating != null && rating > 0) 'personal_rating': rating,
          'metadata': meta,
        });
        existingKeys.add(key);
        if (row.letterboxdUri != null) {
          existingKeys.add('uri:${row.letterboxdUri}');
        }
        imported++;
        await Future<void>.delayed(const Duration(milliseconds: 120));
      } catch (e) {
        failed++;
        if (errors.length < 8) {
          errors.add('${row.title}: $e');
        }
      }
    }

    if (imported > 0) CollectionRefresh.instance.bump();
    return LetterboxdImportResult(
      imported: imported,
      skipped: skipped,
      failed: failed,
      errors: errors,
      sourceTotal: rows.length,
      batchLimit: limit,
      remaining: remaining,
    );
  }

  static int _col(List<String> header, List<String> names) {
    for (var i = 0; i < header.length; i++) {
      if (names.contains(header[i])) return i;
    }
    return -1;
  }

  static List<List<String>> _splitCsvLines(String raw) {
    final text = raw.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
    final rows = <List<String>>[];
    var row = <String>[];
    final cell = StringBuffer();
    var inQuotes = false;
    for (var i = 0; i < text.length; i++) {
      final ch = text[i];
      if (inQuotes) {
        if (ch == '"') {
          if (i + 1 < text.length && text[i + 1] == '"') {
            cell.write('"');
            i++;
          } else {
            inQuotes = false;
          }
        } else {
          cell.write(ch);
        }
      } else if (ch == '"') {
        inQuotes = true;
      } else if (ch == ',') {
        row.add(cell.toString());
        cell.clear();
      } else if (ch == '\n') {
        row.add(cell.toString());
        cell.clear();
        if (row.any((c) => c.trim().isNotEmpty)) rows.add(row);
        row = [];
      } else {
        cell.write(ch);
      }
    }
    row.add(cell.toString());
    if (row.any((c) => c.trim().isNotEmpty)) rows.add(row);
    return rows;
  }
}
