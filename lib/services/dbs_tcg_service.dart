import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../models/tcg_set_info.dart';
import '../utils/http_user_agent.dart';

/// Dragon Ball Super Fusion World — API publique DeckPlanet (CORS OK).
class DbsTcgService {
  static String? lastError;
  static List<Map<String, dynamic>>? _cards;

  static String imageUrlFor(String imgLink) {
    final id = imgLink.trim();
    if (id.isEmpty) return '';
    return 'https://www.dbs-cardgame.com/fw/images/cards/card/en/$id.webp';
  }

  static Future<List<Map<String, dynamic>>> _loadCards() async {
    if (_cards != null) return _cards!;
    final res = await http
        .get(
          Uri.parse(
            'https://api.deckplanet.net/items/fusion_world_cards'
            '?limit=-1&fields=id,card_name,card_number,card_series,card_rarity,img_link',
          ),
          headers: tcgHttpHeaders,
        )
        .timeout(const Duration(seconds: 30));
    if (res.statusCode != 200) {
      throw Exception('DeckPlanet ${res.statusCode}');
    }
    final body = jsonDecode(res.body) as Map<String, dynamic>;
    final list = body['data'] as List<dynamic>? ?? [];
    _cards = [
      for (final raw in list)
        if (raw is Map) Map<String, dynamic>.from(raw),
    ];
    return _cards!;
  }

  static Future<List<TcgSeriesBlock>> fetchBlocks() async {
    lastError = null;
    try {
      final cards = await _loadCards();
      final counts = <String, int>{};
      for (final c in cards) {
        final series = c['card_series']?.toString().trim() ?? '';
        if (series.isEmpty) continue;
        counts[series] = (counts[series] ?? 0) + 1;
      }
      final sets = counts.entries
          .map(
            (e) => TcgSetInfo(
              id: e.key,
              name: e.key,
              code: e.key,
              seriesName: _blockFor(e.key),
              totalCards: e.value,
            ),
          )
          .toList()
        ..sort((a, b) => b.id.compareTo(a.id));
      final byBlock = <String, List<TcgSetInfo>>{};
      for (final s in sets) {
        byBlock.putIfAbsent(s.seriesName, () => []).add(s);
      }
      const order = [
        'Boosters',
        'Starter Decks',
        'Story Boosters',
        'Promos',
        'Autres',
      ];
      return [
        for (final name in order)
          if ((byBlock[name] ?? []).isNotEmpty)
            TcgSeriesBlock(
              id: name,
              name: name,
              nameFr: name,
              sets: byBlock[name]!,
            ),
      ];
    } catch (e) {
      if (kDebugMode) debugPrint('DBS sets: $e');
      lastError =
          'Catalogue Dragon Ball Super indisponible. Saisie manuelle possible.';
      return [];
    }
  }

  static String _blockFor(String series) {
    final s = series.toUpperCase();
    if (s.startsWith('FB')) return 'Boosters';
    if (s.startsWith('FS') || s.startsWith('ST')) return 'Starter Decks';
    if (s.startsWith('SB')) return 'Story Boosters';
    if (s.startsWith('PR') || s.contains('PROMO')) return 'Promos';
    return 'Autres';
  }

  static Future<List<TcgCatalogCard>> fetchCardsInSet(String series) async {
    lastError = null;
    if (series.isEmpty) return [];
    try {
      final cards = await _loadCards();
      final out = [
        for (final raw in cards)
          if ((raw['card_series']?.toString() ?? '') == series)
            ?_mapCard(raw),
      ];
      if (out.isEmpty) {
        lastError = 'Aucune carte Fusion World pour $series.';
      }
      return out;
    } catch (e) {
      if (kDebugMode) debugPrint('DBS set $series: $e');
      lastError =
          'Catalogue Dragon Ball Super injoignable. Saisie manuelle possible.';
      return [];
    }
  }

  static Future<List<Map<String, String>>> search(String query) async {
    lastError = null;
    final q = query.trim();
    if (q.length < 2) return [];
    try {
      final url = Uri.parse(
        'https://api.deckplanet.net/items/fusion_world_cards'
        '?search=${Uri.encodeQueryComponent(q)}&limit=40'
        '&fields=id,card_name,card_number,card_series,card_rarity,img_link',
      );
      final res = await http
          .get(url, headers: tcgHttpHeaders)
          .timeout(const Duration(seconds: 20));
      if (res.statusCode != 200) {
        lastError = 'Recherche Dragon Ball indisponible (${res.statusCode}).';
        return [];
      }
      final body = jsonDecode(res.body) as Map<String, dynamic>;
      final list = body['data'] as List<dynamic>? ?? [];
      return [
        for (final raw in list)
          if (raw is Map)
            if (_mapCard(Map<String, dynamic>.from(raw)) case final card?)
              {
                'title': card.name,
                'image_url': card.imageUrl ?? '',
                ...card.raw,
              },
      ];
    } catch (e) {
      if (kDebugMode) debugPrint('DBS search: $e');
      lastError =
          'Recherche Dragon Ball Super injoignable. Saisie manuelle possible.';
      return [];
    }
  }

  static TcgCatalogCard? _mapCard(Map<String, dynamic> raw) {
    final name = raw['card_name']?.toString() ?? '';
    if (name.isEmpty) return null;
    final number = raw['card_number']?.toString() ?? '';
    final series = raw['card_series']?.toString() ?? '';
    final id = raw['id']?.toString() ?? number;
    final img = raw['img_link']?.toString() ?? number;
    return TcgCatalogCard(
      id: id,
      name: name,
      imageUrl: imageUrlFor(img),
      setName: series,
      number: number,
      rarity: raw['card_rarity']?.toString(),
      raw: {
        'dbs_id': id,
        'catalog_id': id,
        if (series.isNotEmpty) 'set_id': series,
        if (series.isNotEmpty) 'set_code': series,
        if (series.isNotEmpty) 'set_name': series,
        if (number.isNotEmpty) 'card_number': number,
        if ((raw['card_rarity']?.toString() ?? '').isNotEmpty)
          'rarity': raw['card_rarity'].toString(),
        'card_lang': 'en',
        'source': 'deckplanet',
      },
    );
  }
}
