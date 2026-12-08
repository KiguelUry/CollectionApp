import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:xml/xml.dart';

import '../config/catalog_proxy_config.dart';
import '../models/collection_category.dart';
import '../utils/catalog_http.dart';
import 'collection_refresh.dart';
import 'external_import_result.dart';
import 'steam_store_service.dart';

class SteamImportGame {
  final String name;
  final String? appId;
  final String? imageUrl;

  const SteamImportGame({
    required this.name,
    this.appId,
    this.imageUrl,
  });
}

/// Import bibliothèque Steam (profil public XML) ou CSV Name/AppID.
abstract final class SteamImportService {
  static Future<List<SteamImportGame>> fetchPublicLibrary(String input) async {
    final raw = input.trim();
    if (raw.isEmpty) return const [];

    String path;
    if (RegExp(r'^\d{15,20}$').hasMatch(raw)) {
      path = '/profiles/$raw/games';
    } else {
      final vanity = raw
          .replaceAll(RegExp(r'^https?://steamcommunity\.com/', caseSensitive: false), '')
          .replaceAll(RegExp(r'^id/'), '')
          .replaceAll(RegExp(r'^profiles/'), '')
          .split('/')
          .first
          .trim();
      if (RegExp(r'^\d{15,20}$').hasMatch(vanity)) {
        path = '/profiles/$vanity/games';
      } else {
        path = '/id/$vanity/games';
      }
    }

    var uri = Uri.https('steamcommunity.com', path, {
      'tab': 'all',
      'xml': '1',
    });
    if (kIsWeb) {
      uri = buildCatalogProxyUri(uri.toString());
    }

    final res = await http.get(uri, headers: {
      ...catalogHttpHeaders,
      'Accept': 'application/xml,text/xml,*/*',
    });
    if (res.statusCode != 200 || res.body.trim().isEmpty) {
      throw Exception(
        'Profil inaccessible (privé ou introuvable). Passe la bibliothèque en public.',
      );
    }
    if (res.body.contains('This profile is private') ||
        res.body.contains('could not be found')) {
      throw Exception('Profil privé ou introuvable.');
    }

    final doc = XmlDocument.parse(res.body);
    final games = <SteamImportGame>[];
    for (final node in doc.findAllElements('game')) {
      final name = node.getElement('name')?.innerText.trim() ?? '';
      if (name.isEmpty) continue;
      final appId = node.getElement('appID')?.innerText.trim();
      final logo = node.getElement('logo')?.innerText.trim();
      games.add(SteamImportGame(name: name, appId: appId, imageUrl: logo));
    }
    return games;
  }

  static List<SteamImportGame> parseCsv(String raw) {
    final lines = raw.replaceAll('\r\n', '\n').split('\n');
    if (lines.isEmpty) return const [];
    final header = lines.first.split(',').map((e) => e.trim().toLowerCase()).toList();
    final nameIdx = header.indexWhere((h) => h == 'name' || h == 'title' || h == 'game');
    final appIdx = header.indexWhere(
      (h) => h == 'appid' || h == 'app_id' || h == 'id',
    );
    final out = <SteamImportGame>[];
    final start = nameIdx >= 0 || appIdx >= 0 ? 1 : 0;
    for (final line in lines.skip(start)) {
      if (line.trim().isEmpty) continue;
      final cols = line.split(',');
      final name = nameIdx >= 0 && nameIdx < cols.length
          ? cols[nameIdx].trim().replaceAll('"', '')
          : (cols.isNotEmpty ? cols.first.trim().replaceAll('"', '') : '');
      final appId = appIdx >= 0 && appIdx < cols.length
          ? cols[appIdx].trim().replaceAll('"', '')
          : null;
      if (name.isEmpty && (appId == null || appId.isEmpty)) continue;
      out.add(SteamImportGame(
        name: name.isEmpty ? 'Steam $appId' : name,
        appId: appId,
      ));
    }
    return out;
  }

  static Future<ExternalImportResult> importGames(
    List<SteamImportGame> games, {
    int limit = 100,
  }) async {
    final userId = Supabase.instance.client.auth.currentUser?.id;
    if (userId == null) throw Exception('Non connecté');
    final client = Supabase.instance.client;

    final existing = await client
        .from('collection_items')
        .select('id,title,metadata')
        .eq('category', CollectionCategory.videogame.dbValue)
        .or('added_by.eq.$userId,location_user_id.eq.$userId');
    final keys = <String>{};
    for (final raw in (existing as List)) {
      final m = Map<String, dynamic>.from(raw as Map);
      final meta = m['metadata'];
      final sid = meta is Map ? meta['steam_appid']?.toString() : null;
      if (sid != null && sid.isNotEmpty) keys.add('steam:$sid');
      final title = (m['title']?.toString() ?? '').toLowerCase().trim();
      if (title.isNotEmpty) keys.add('t:$title');
    }

    var imported = 0;
    var skipped = 0;
    var failed = 0;
    var remaining = 0;
    var attemptedNew = 0;
    final errors = <String>[];

    for (final g in games) {
      final steamKey =
          g.appId != null && g.appId!.isNotEmpty ? 'steam:${g.appId}' : null;
      final titleKey = 't:${g.name.toLowerCase()}';
      final already = (steamKey != null && keys.contains(steamKey)) ||
          keys.contains(titleKey);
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
        var image = g.imageUrl;
        var title = g.name;
        var appId = g.appId;
        if ((image == null || image.isEmpty) &&
            (appId == null || appId.isEmpty)) {
          final hits = await SteamStoreService.search(g.name);
          if (hits.isNotEmpty) {
            title = hits.first['title'] ?? title;
            image = hits.first['image_url'];
            appId = hits.first['steam_appid'] ?? appId;
          }
        }
        final meta = <String, dynamic>{
          'platform': 'PC (Steam)',
          'source': 'steam',
          'import_source': 'steam',
          if (appId != null && appId.isNotEmpty) 'steam_appid': appId,
        };
        await client.from('collection_items').insert({
          'title': title,
          'category': CollectionCategory.videogame.dbValue,
          'added_by': userId,
          'location_user_id': userId,
          'quantity': 1,
          'is_wishlist': false,
          if (image != null && image.isNotEmpty) 'image_url': image,
          'metadata': meta,
        });
        if (steamKey != null) keys.add(steamKey);
        if (appId != null && appId.isNotEmpty) keys.add('steam:$appId');
        keys.add(titleKey);
        imported++;
        await Future<void>.delayed(const Duration(milliseconds: 90));
      } catch (e) {
        failed++;
        if (errors.length < 8) errors.add('${g.name}: $e');
      }
    }

    if (imported > 0) CollectionRefresh.instance.bump();
    return ExternalImportResult(
      imported: imported,
      skipped: skipped,
      failed: failed,
      errors: errors,
      sourceTotal: games.length,
      batchLimit: limit,
      remaining: remaining,
    );
  }
}
