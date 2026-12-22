import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../models/tcg_set_info.dart';
import '../utils/http_user_agent.dart';

/// Altered — catalogue communautaire Altered Core (CORS OK).
class AlteredTcgService {
  static String? lastError;

  static Future<List<TcgSeriesBlock>> fetchBlocks() async {
    lastError = null;
    try {
      final res = await http
          .get(
            Uri.parse('https://cards.alteredcore.org/api/sets'),
            headers: tcgHttpHeaders,
          )
          .timeout(const Duration(seconds: 20));
      if (res.statusCode != 200) {
        lastError =
            'Catalogue Altered indisponible (${res.statusCode}). Saisie manuelle possible.';
        return [];
      }
      final body = jsonDecode(res.body) as Map<String, dynamic>;
      final list = body['member'] as List<dynamic>? ?? [];
      final main = <TcgSetInfo>[];
      final extra = <TcgSetInfo>[];
      for (final raw in list) {
        if (raw is! Map<String, dynamic>) continue;
        final reference = raw['reference']?.toString() ?? '';
        if (reference.isEmpty) continue;
        final code = raw['code']?.toString();
        final name = raw['name']?.toString() ??
            raw['name_en']?.toString() ??
            reference;
        final info = TcgSetInfo(
          id: reference,
          name: name,
          nameFr: raw['name']?.toString(),
          code: code ?? reference,
          seriesName: (code != null && code.isNotEmpty)
              ? 'Extensions'
              : 'Promos & spéciaux',
          releaseDate: raw['date']?.toString(),
        );
        if (info.seriesName == 'Extensions') {
          main.add(info);
        } else {
          extra.add(info);
        }
      }
      int byDate(TcgSetInfo a, TcgSetInfo b) =>
          (b.releaseDate ?? '').compareTo(a.releaseDate ?? '');
      main.sort(byDate);
      extra.sort(byDate);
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
    } catch (e) {
      if (kDebugMode) debugPrint('Altered sets: $e');
      lastError =
          'Catalogue Altered injoignable. Saisie manuelle possible.';
      return [];
    }
  }

  static Future<List<TcgCatalogCard>> fetchCardsInSet(String setReference) async {
    lastError = null;
    if (setReference.isEmpty) return [];
    try {
      final out = <String, TcgCatalogCard>{};
      for (var page = 1; page <= 12; page++) {
        final url = Uri.parse(
          'https://cards.alteredcore.org/api/cards'
          '?set.reference[]=${Uri.encodeQueryComponent(setReference)}'
          '&variation[]=standard'
          '&itemsPerPage=100&page=$page',
        );
        final res = await http
            .get(url, headers: tcgHttpHeaders)
            .timeout(const Duration(seconds: 25));
        if (res.statusCode != 200) {
          lastError = 'Impossible de charger le set Altered $setReference.';
          break;
        }
        final body = jsonDecode(res.body) as Map<String, dynamic>;
        final list = body['member'] as List<dynamic>? ?? [];
        if (list.isEmpty) break;
        var matched = 0;
        for (final raw in list) {
          if (raw is! Map<String, dynamic>) continue;
          final set = raw['set'];
          final ref = set is Map ? set['reference']?.toString() : null;
          if (ref != setReference) continue;
          matched++;
          final card = _mapCard(raw, lang: 'fr');
          if (card == null) continue;
          out.putIfAbsent(card.id, () => card);
        }
        if (matched == 0) break;
        if (list.length < 100) break;
      }
      if (out.isEmpty) {
        lastError =
            'Aucune carte Altered listée pour ce set. Utilise la recherche ou la saisie manuelle.';
      }
      return out.values.toList();
    } catch (e) {
      if (kDebugMode) debugPrint('Altered set $setReference: $e');
      lastError =
          'Catalogue Altered injoignable pour ce set. Saisie manuelle possible.';
      return [];
    }
  }

  static Future<List<Map<String, String>>> search(
    String query, {
    String lang = 'fr',
  }) async {
    lastError = null;
    final q = query.trim();
    if (q.length < 2) return [];
    final primary = await _searchLang(q, lang: lang);
    if (primary.isNotEmpty) return primary;
    if (lang == 'fr') return _searchLang(q, lang: 'en');
    return primary;
  }

  static Future<List<Map<String, String>>> _searchLang(
    String q, {
    required String lang,
  }) async {
    try {
      final key = lang == 'en' ? 'name[en]' : 'name[fr]';
      final url = Uri.parse(
        'https://cards.alteredcore.org/api/cards'
        '?$key=${Uri.encodeQueryComponent(q)}'
        '&variation[]=standard&itemsPerPage=30&page=1',
      );
      final res = await http
          .get(url, headers: tcgHttpHeaders)
          .timeout(const Duration(seconds: 20));
      if (res.statusCode != 200) {
        lastError = 'Recherche Altered indisponible (${res.statusCode}).';
        return [];
      }
      final body = jsonDecode(res.body) as Map<String, dynamic>;
      final list = body['member'] as List<dynamic>? ?? [];
      final seen = <String>{};
      final out = <Map<String, String>>[];
      for (final raw in list) {
        if (raw is! Map<String, dynamic>) continue;
        final card = _mapCard(raw, lang: lang);
        if (card == null || !seen.add(card.id)) continue;
        out.add({
          'title': card.name,
          'image_url': card.imageUrl ?? '',
          ...card.raw,
        });
      }
      return out;
    } catch (e) {
      if (kDebugMode) debugPrint('Altered search: $e');
      lastError =
          'Recherche Altered injoignable. Saisie manuelle possible.';
      return [];
    }
  }

  static TcgCatalogCard? _mapCard(
    Map<String, dynamic> raw, {
    required String lang,
  }) {
    final names = raw['name'];
    String name = '';
    if (names is Map) {
      name = names[lang]?.toString() ??
          names['fr']?.toString() ??
          names['en']?.toString() ??
          '';
    }
    if (name.isEmpty) return null;
    final id = raw['reference']?.toString() ??
        raw['collectorNumberFormatedId']?.toString() ??
        '';
    if (id.isEmpty) return null;
    final set = raw['set'];
    final setName = set is Map ? set['name']?.toString() ?? '' : '';
    final setRef = set is Map ? set['reference']?.toString() ?? '' : '';
    final setCode = set is Map ? set['code']?.toString() ?? '' : '';
    final images = raw['imagePath'];
    String? image;
    if (images is Map) {
      final candidate = images[lang]?.toString() ??
          images['fr']?.toString() ??
          images['en']?.toString();
      if (candidate != null && candidate.startsWith('http')) image = candidate;
    }
    final number = raw['collectorNumberFormatedId']?.toString();
    final rarity = raw['rarity'];
    final rarityLabel =
        rarity is Map ? rarity['reference']?.toString() : rarity?.toString();
    return TcgCatalogCard(
      id: id,
      name: name,
      imageUrl: image,
      setName: setName.isEmpty ? null : setName,
      number: number,
      rarity: rarityLabel,
      raw: {
        'altered_id': id,
        'catalog_id': id,
        if (setRef.isNotEmpty) 'set_id': setRef,
        if (setCode.isNotEmpty) 'set_code': setCode,
        if (setName.isNotEmpty) 'set_name': setName,
        if (number != null && number.isNotEmpty) 'card_number': number,
        if (rarityLabel != null && rarityLabel.isNotEmpty) 'rarity': rarityLabel,
        'card_lang': lang,
        'source': 'alteredcore',
      },
    );
  }
}
