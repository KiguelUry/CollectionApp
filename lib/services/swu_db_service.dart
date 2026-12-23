import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../models/tcg_set_info.dart';
import '../utils/http_user_agent.dart';
import '../utils/keyed_catalog_proxy.dart';

/// Star Wars: Unlimited — [SWU-DB](https://swu-db.com) (JSON public).
/// Sur le web, l’API n’envoie pas d’en-tête CORS : les appels passent par le proxy.
class SwuDbService {
  static String? lastError;

  static Future<http.Response> _get(Uri url) => http
      .get(catalogApiUri(url), headers: tcgHttpHeaders)
      .timeout(const Duration(seconds: 20));

  static Future<List<TcgSeriesBlock>> fetchBlocks() async {
    lastError = null;
    final sets = await _fetchSets();
    if (sets.isEmpty) {
      lastError ??=
          'Catalogue Star Wars: Unlimited indisponible. Utilise la recherche ou la saisie manuelle.';
      return [];
    }
    final main = sets.where((s) => s.seriesName == 'Extensions').toList();
    final extra = sets.where((s) => s.seriesName != 'Extensions').toList();
    sortSafe(main);
    sortSafe(extra);
    return [
      if (main.isNotEmpty)
        TcgSeriesBlock(
          id: 'main',
          name: 'Extensions',
          nameFr: 'Extensions',
          sets: main,
        ),
      if (extra.isNotEmpty)
        TcgSeriesBlock(
          id: 'extra',
          name: 'Promos & spéciaux',
          nameFr: 'Promos & spéciaux',
          sets: extra,
        ),
    ];
  }

  /// Parse la liste `/sets` de SWU-DB.
  static List<TcgSetInfo> parseSets(dynamic decoded) {
    if (decoded is! List) return [];
    return [
      for (final raw in decoded)
        if (raw is Map)
          TcgSetInfo(
            id: raw['setId']?.toString() ?? '',
            name: raw['fullName']?.toString() ?? raw['setId']?.toString() ?? '',
            code: raw['setId']?.toString(),
            seriesName: raw['isBaseSet'] == true
                ? 'Extensions'
                : 'Promos & spéciaux',
            releaseDate: _isoDate(raw['releaseDate']?.toString()),
            totalCards: raw['numberCards'] is int
                ? raw['numberCards'] as int
                : int.tryParse('${raw['numberCards'] ?? ''}'),
          ),
    ].where((s) => s.id.isNotEmpty).toList();
  }

  static void sortSafe(List<TcgSetInfo> sets) {
    sets.sort((a, b) => (b.releaseDate ?? '').compareTo(a.releaseDate ?? ''));
  }

  static Future<List<TcgSetInfo>> _fetchSets() async {
    try {
      final res = await _get(Uri.parse('https://api.swu-db.com/sets'));
      if (res.statusCode != 200) {
        lastError =
            'SWU-DB a répondu ${res.statusCode}. Catalogue indisponible — saisie manuelle possible.';
        return [];
      }
      return parseSets(jsonDecode(res.body));
    } catch (e) {
      if (kDebugMode) debugPrint('SWU sets: $e');
      lastError =
          'Catalogue Star Wars: Unlimited injoignable (réseau ou CORS). Saisie manuelle possible.';
      return [];
    }
  }

  static String? _isoDate(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    final p = raw.split('/');
    if (p.length != 3) return raw;
    final m = p[0].padLeft(2, '0');
    final d = p[1].padLeft(2, '0');
    var y = p[2];
    if (y.length == 2) y = '20$y';
    return '$y-$m-$d';
  }

  static Future<List<TcgCatalogCard>> fetchCardsInSet(String setId) async {
    lastError = null;
    if (setId.isEmpty) return [];
    try {
      final res = await http
          .get(
            catalogApiUri(
              Uri.parse(
                'https://api.swu-db.com/cards/${Uri.encodeComponent(setId.toLowerCase())}',
              ),
            ),
            headers: tcgHttpHeaders,
          )
          .timeout(const Duration(seconds: 25));
      if (res.statusCode != 200) {
        lastError = 'Impossible de charger le set $setId (SWU-DB).';
        return [];
      }
      final body = jsonDecode(res.body);
      final list = body is Map ? body['data'] : body;
      if (list is! List) return [];
      return [
        for (final raw in list)
          if (raw is Map<String, dynamic>) _mapCard(raw),
      ].whereType<TcgCatalogCard>().toList();
    } catch (e) {
      if (kDebugMode) debugPrint('SWU set $setId: $e');
      lastError =
          'Catalogue SWU-DB injoignable pour ce set. Saisie manuelle possible.';
      return [];
    }
  }

  static Future<List<Map<String, String>>> search(String query) async {
    lastError = null;
    final q = query.trim();
    if (q.length < 2) return [];
    try {
      final url = Uri.https('api.swu-db.com', '/cards/search', {
        'q': 'name:$q',
      });
      final res = await _get(url);
      if (res.statusCode != 200) {
        lastError = 'Recherche SWU-DB indisponible (${res.statusCode}).';
        return [];
      }
      final body = jsonDecode(res.body) as Map<String, dynamic>;
      final list = body['data'] as List<dynamic>? ?? [];
      return [
        for (final raw in list)
          if (raw is Map<String, dynamic>)
            if (_mapCard(raw) case final card?)
              {
                'title': card.name,
                'image_url': card.imageUrl ?? '',
                ...card.raw,
              },
      ].take(40).toList();
    } catch (e) {
      if (kDebugMode) debugPrint('SWU search: $e');
      lastError =
          'Recherche Star Wars: Unlimited injoignable. Saisie manuelle possible.';
      return [];
    }
  }

  static TcgCatalogCard? _mapCard(Map<String, dynamic> c) {
    final name = c['Name']?.toString() ?? '';
    if (name.isEmpty) return null;
    final set = c['Set']?.toString() ?? '';
    final number = c['Number']?.toString() ?? '';
    final id = c['cid']?.toString() ?? '$set-$number';
    final subtitle = c['Subtitle']?.toString();
    final title = (subtitle != null && subtitle.isNotEmpty)
        ? '$name — $subtitle'
        : name;
    return TcgCatalogCard(
      id: id,
      name: title,
      imageUrl: c['FrontArt']?.toString(),
      setName: set,
      number: number,
      rarity: c['Rarity']?.toString(),
      raw: {
        'swu_id': id,
        'catalog_id': id,
        'set_id': set,
        'set_code': set,
        'set_name': set,
        if (number.isNotEmpty) 'card_number': number,
        if ((c['Rarity']?.toString() ?? '').isNotEmpty)
          'rarity': c['Rarity'].toString(),
        'card_lang': 'en',
        'source': 'swu-db',
      },
    );
  }
}
