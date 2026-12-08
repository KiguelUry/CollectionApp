import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/collection_category.dart';
import 'collection_refresh.dart';
import 'discogs_service.dart';
import 'external_import_result.dart';

/// Import collection Discogs via username (API).
abstract final class DiscogsImportService {
  static Future<ExternalImportResult> importUsername(
    String username, {
    int limit = 120,
  }) async {
    if (!DiscogsService.isConfigured) {
      throw Exception(
        'Import Discogs indisponible (service non configuré).',
      );
    }
    final userId = Supabase.instance.client.auth.currentUser?.id;
    if (userId == null) throw Exception('Non connecté');

    final rows = await DiscogsService.fetchUserCollection(username);
    if (rows.isEmpty) {
      return const ExternalImportResult(
        imported: 0,
        skipped: 0,
        failed: 0,
        errors: ['Aucune release trouvée (pseudo incorrect ou collection privée).'],
      );
    }

    final client = Supabase.instance.client;
    final existing = await client
        .from('collection_items')
        .select('id,title,metadata')
        .eq('category', CollectionCategory.media.dbValue)
        .or('added_by.eq.$userId,location_user_id.eq.$userId');
    final keys = <String>{};
    for (final raw in (existing as List)) {
      final m = Map<String, dynamic>.from(raw as Map);
      final meta = m['metadata'];
      final rid = meta is Map ? meta['discogs_release_id']?.toString() : null;
      if (rid != null && rid.isNotEmpty) keys.add('id:$rid');
      final title = (m['title']?.toString() ?? '').toLowerCase().trim();
      final artist = meta is Map ? meta['artist']?.toString().toLowerCase() : '';
      if (title.isNotEmpty) keys.add('$artist|$title');
    }

    var imported = 0;
    var skipped = 0;
    var failed = 0;
    var remaining = 0;
    var attemptedNew = 0;
    final errors = <String>[];

    for (final row in rows) {
      final rid = row['discogs_release_id'] ?? '';
      final title = row['title'] ?? '';
      final artist = row['artist'] ?? '';
      final keyTitle = '${artist.toLowerCase()}|${title.toLowerCase()}';
      final already = (rid.isNotEmpty && keys.contains('id:$rid')) ||
          keys.contains(keyTitle);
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
        final display = artist.isEmpty ? title : '$artist — $title';
        final meta = Map<String, dynamic>.from(row)
          ..remove('title')
          ..remove('image_url')
          ..['import_source'] = 'discogs';
        await client.from('collection_items').insert({
          'title': display,
          'category': CollectionCategory.media.dbValue,
          'added_by': userId,
          'location_user_id': userId,
          'quantity': 1,
          'is_wishlist': false,
          if ((row['image_url'] ?? '').isNotEmpty) 'image_url': row['image_url'],
          'metadata': meta,
        });
        if (rid.isNotEmpty) keys.add('id:$rid');
        keys.add(keyTitle);
        imported++;
        await Future<void>.delayed(const Duration(milliseconds: 80));
      } catch (e) {
        failed++;
        if (errors.length < 8) errors.add('$title: $e');
      }
    }

    if (imported > 0) CollectionRefresh.instance.bump();
    return ExternalImportResult(
      imported: imported,
      skipped: skipped,
      failed: failed,
      errors: errors,
      sourceTotal: rows.length,
      batchLimit: limit,
      remaining: remaining,
    );
  }
}
