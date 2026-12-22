import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../models/tcg_set_info.dart';
import '../utils/http_user_agent.dart';

/// Digimon Card Game — API publique DigimonCard.io (CORS OK).
/// Les visuels viennent du site officiel Bandai (pas de hotlink DigimonCard.io).
class DigimonTcgService {
  static String? lastError;
  static List<Map<String, dynamic>>? _allCards;

  static String imageUrlFor(String cardId) {
    final id = cardId.trim();
    if (id.isEmpty) return '';
    return 'https://world.digimoncard.com/images/cardlist/card/$id.png';
  }

  static String setKeyForCardNumber(String cardNumber) {
    final id = cardNumber.trim().toUpperCase();
    final dash = id.indexOf('-');
    if (dash <= 0) return id.isEmpty ? 'AUTRE' : id;
    return id.substring(0, dash);
  }

  static Future<List<Map<String, dynamic>>> _loadAllCards() async {
    if (_allCards != null) return _allCards!;
    final res = await http
        .get(
          Uri.parse(
            'https://digimoncard.io/api-public/getAllCards?series=${Uri.encodeQueryComponent('Digimon Card Game')}',
          ),
          headers: tcgHttpHeaders,
        )
        .timeout(const Duration(seconds: 25));
    if (res.statusCode != 200) {
      throw Exception('DigimonCard.io ${res.statusCode}');
    }
    final body = jsonDecode(res.body);
    if (body is! List) return [];
    _allCards = [
      for (final raw in body)
        if (raw is Map) Map<String, dynamic>.from(raw),
    ];
    return _allCards!;
  }

  static Future<List<TcgSeriesBlock>> fetchBlocks() async {
    lastError = null;
    try {
      final cards = await _loadAllCards();
      final bySet = <String, int>{};
      for (final c in cards) {
        final num = c['cardnumber']?.toString() ?? '';
        if (num.isEmpty) continue;
        final key = setKeyForCardNumber(num);
        bySet[key] = (bySet[key] ?? 0) + 1;
      }
      final sets = bySet.entries
          .map(
            (e) => TcgSetInfo(
              id: e.key,
              name: e.key,
              code: e.key,
              seriesName: _seriesFor(e.key),
              totalCards: e.value,
            ),
          )
          .toList()
        ..sort((a, b) => b.id.compareTo(a.id));

      final bySeries = <String, List<TcgSetInfo>>{};
      for (final s in sets) {
        bySeries.putIfAbsent(s.seriesName, () => []).add(s);
      }
      const order = [
        'Boosters',
        'Extra Boosters',
        'Starter Decks',
        'Promos',
        'Autres',
      ];
      return [
        for (final name in order)
          if ((bySeries[name] ?? []).isNotEmpty)
            TcgSeriesBlock(
              id: name,
              name: name,
              nameFr: name,
              sets: bySeries[name]!,
            ),
      ];
    } catch (e) {
      if (kDebugMode) debugPrint('Digimon sets: $e');
      lastError =
          'Catalogue Digimon indisponible. Saisie manuelle possible.';
      return [];
    }
  }

  static String _seriesFor(String key) {
    final k = key.toUpperCase();
    if (k.startsWith('BT') || k.startsWith('RB')) return 'Boosters';
    if (k.startsWith('EX') || k.startsWith('AD') || k.startsWith('LM')) {
      return 'Extra Boosters';
    }
    if (k.startsWith('ST')) return 'Starter Decks';
    if (k.startsWith('P') || k == 'P') return 'Promos';
    return 'Autres';
  }

  static Future<List<TcgCatalogCard>> fetchCardsInSet(String setKey) async {
    lastError = null;
    if (setKey.isEmpty) return [];
    try {
      final all = await _loadAllCards();
      final ids = [
        for (final c in all)
          if (setKeyForCardNumber(c['cardnumber']?.toString() ?? '') ==
              setKey.toUpperCase())
            c['cardnumber']?.toString() ?? '',
      ].where((id) => id.isNotEmpty).toList();
      if (ids.isEmpty) {
        lastError = 'Aucune carte Digimon pour le set $setKey.';
        return [];
      }
      final out = <TcgCatalogCard>[];
      for (var i = 0; i < ids.length; i += 40) {
        final chunk = ids.sublist(i, i + 40 > ids.length ? ids.length : i + 40);
        final url = Uri.parse(
          'https://digimoncard.io/api-public/search'
          '?series=${Uri.encodeQueryComponent('Digimon Card Game')}'
          '&card=${Uri.encodeQueryComponent(chunk.join(','))}'
          '&limit=100',
        );
        final res = await http
            .get(url, headers: tcgHttpHeaders)
            .timeout(const Duration(seconds: 20));
        if (res.statusCode != 200) continue;
        final body = jsonDecode(res.body);
        if (body is! List) continue;
        for (final raw in body) {
          if (raw is! Map) continue;
          final card = _mapCard(Map<String, dynamic>.from(raw));
          if (card != null) out.add(card);
        }
        if (i + 40 < ids.length) {
          await Future<void>.delayed(const Duration(milliseconds: 120));
        }
      }
      if (out.isEmpty) {
        lastError =
            'Le catalogue Digimon n’a pas renvoyé les cartes de $setKey. Saisie manuelle possible.';
      }
      return out;
    } catch (e) {
      if (kDebugMode) debugPrint('Digimon set $setKey: $e');
      lastError =
          'Catalogue Digimon injoignable pour ce set. Saisie manuelle possible.';
      return [];
    }
  }

  static Future<List<Map<String, String>>> search(String query) async {
    lastError = null;
    final q = query.trim();
    if (q.length < 2) return [];
    try {
      final url = Uri.parse(
        'https://digimoncard.io/api-public/search'
        '?n=${Uri.encodeQueryComponent(q)}'
        '&series=${Uri.encodeQueryComponent('Digimon Card Game')}'
        '&limit=40',
      );
      final res = await http
          .get(url, headers: tcgHttpHeaders)
          .timeout(const Duration(seconds: 20));
      if (res.statusCode != 200) {
        lastError = 'Recherche Digimon indisponible (${res.statusCode}).';
        return [];
      }
      final body = jsonDecode(res.body);
      if (body is! List) return [];
      return [
        for (final raw in body)
          if (raw is Map)
            if (_mapCard(Map<String, dynamic>.from(raw)) case final card?)
              {
                'title': card.name,
                'image_url': card.imageUrl ?? '',
                ...card.raw,
              },
      ];
    } catch (e) {
      if (kDebugMode) debugPrint('Digimon search: $e');
      lastError =
          'Recherche Digimon injoignable. Saisie manuelle possible.';
      return [];
    }
  }

  static TcgCatalogCard? _mapCard(Map<String, dynamic> raw) {
    final name = raw['name']?.toString() ?? '';
    final id = raw['id']?.toString() ?? '';
    if (name.isEmpty || id.isEmpty) return null;
    final sets = raw['set_name'];
    String setName = '';
    if (sets is List && sets.isNotEmpty) {
      setName = sets.first.toString();
    } else if (sets is String) {
      setName = sets;
    }
    final setKey = setKeyForCardNumber(id);
    return TcgCatalogCard(
      id: id,
      name: name,
      imageUrl: imageUrlFor(id),
      setName: setName.isEmpty ? setKey : setName,
      number: id,
      rarity: raw['rarity']?.toString(),
      raw: {
        'digimon_id': id,
        'catalog_id': id,
        'set_id': setKey,
        'set_code': setKey,
        'set_name': setName.isEmpty ? setKey : setName,
        'card_number': id,
        if ((raw['rarity']?.toString() ?? '').isNotEmpty)
          'rarity': raw['rarity'].toString(),
        'card_lang': 'en',
        'source': 'digimoncard',
      },
    );
  }
}
