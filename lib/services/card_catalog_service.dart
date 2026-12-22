import 'package:flutter/foundation.dart';

import '../models/card_subcategory.dart';
import '../models/tcg_set_info.dart';
import '../utils/tcg_search_ranking.dart';
import 'altered_tcg_service.dart';
import 'dbs_tcg_service.dart';
import 'digimon_tcg_service.dart';
import 'lorcast_service.dart';
import 'onepiece_tcg_service.dart';
import 'pokemon_tcg_service.dart';
import 'riftscribe_service.dart';
import 'scryfall_service.dart';
import 'swu_db_service.dart';
import 'ygoprodeck_service.dart';

/// Recherche cartes selon l'univers — ne lève jamais d'exception.
class CardCatalogService {
  static String? lastSearchError;

  static bool supportsSearch(CardSubcategory sub) => sub.supportsCatalogSearch;

  static String catalogLabel(CardSubcategory sub) => switch (sub) {
        CardSubcategory.pokemon => 'TCGdex (FR, repli EN)',
        CardSubcategory.magic => 'Scryfall (EN)',
        CardSubcategory.yugioh => 'YGOProDeck (EN)',
        CardSubcategory.onepiece => 'OPTCG API (EN)',
        CardSubcategory.lorcana => 'Lorcast (EN)',
        CardSubcategory.riftbound => 'RiftScribe (EN)',
        CardSubcategory.altered => 'Altered Core (FR, repli EN)',
        CardSubcategory.swu => 'SWU-DB (EN)',
        CardSubcategory.dragonball => 'Fusion World · DeckPlanet (EN)',
        CardSubcategory.digimon => 'DigimonCard.io (EN)',
        _ => 'saisie manuelle',
      };

  static Future<List<Map<String, String>>> search(
    String query, {
    required CardSubcategory subcategory,
    String pokemonLang = 'fr',
  }) async {
    lastSearchError = null;
    try {
      final raw = await switch (subcategory) {
        CardSubcategory.pokemon => searchWithFrEnFallback(
            lang: pokemonLang,
            searchLang: (lang) => PokemonTcgService.search(query, lang: lang),
          ),
        CardSubcategory.magic => ScryfallService.search(query),
        CardSubcategory.yugioh => YgoprodeckService.search(query),
        CardSubcategory.onepiece => OnepieceTcgService.search(query),
        CardSubcategory.lorcana => LorcastService.search(query),
        CardSubcategory.riftbound => RiftscribeService.search(query),
        CardSubcategory.altered =>
          AlteredTcgService.search(query, lang: pokemonLang),
        CardSubcategory.swu => SwuDbService.search(query),
        CardSubcategory.dragonball => DbsTcgService.search(query),
        CardSubcategory.digimon => DigimonTcgService.search(query),
        _ => Future.value(<Map<String, String>>[]),
      };
      lastSearchError = switch (subcategory) {
        CardSubcategory.altered => AlteredTcgService.lastError,
        CardSubcategory.swu => SwuDbService.lastError,
        CardSubcategory.dragonball => DbsTcgService.lastError,
        CardSubcategory.digimon => DigimonTcgService.lastError,
        _ => null,
      };
      return sortCatalogHitsPreferImage(raw);
    } catch (e, st) {
      if (kDebugMode) {
        debugPrint('CardCatalogService.search($subcategory): $e\n$st');
      }
      lastSearchError =
          'Catalogue ${subcategory.label} indisponible. Saisie manuelle possible.';
      return [];
    }
  }

  static Map<String, dynamic> metadataFromResult(
    Map<String, String> card,
    CardSubcategory subcategory,
  ) {
    return {
      'catalog_source': card['source'] ?? '',
      if ((card['set_name'] ?? '').isNotEmpty) 'set_name': card['set_name']!,
      if ((card['block_name'] ?? '').isNotEmpty) 'block_name': card['block_name']!,
      if ((card['series_name'] ?? '').isNotEmpty)
        'series_name': card['series_name']!,
      if ((card['set_total'] ?? '').isNotEmpty) 'set_total': card['set_total']!,
      if ((card['set_id'] ?? '').isNotEmpty) 'set_id': card['set_id']!,
      if ((card['set_code'] ?? '').isNotEmpty) 'set_code': card['set_code']!,
      if ((card['card_number'] ?? '').isNotEmpty)
        'card_number': card['card_number']!,
      if ((card['rarity'] ?? '').isNotEmpty) 'rarity': card['rarity']!,
      if ((card['card_lang'] ?? '').isNotEmpty) 'card_lang': card['card_lang']!,
      if ((card['release_year'] ?? '').isNotEmpty)
        'release_year': card['release_year']!,
      if ((card['types'] ?? '').isNotEmpty)
        'types': card['types']!
            .split(',')
            .map((e) => e.trim())
            .where((e) => e.isNotEmpty)
            .toList(),
      if ((card['scryfall_id'] ?? '').isNotEmpty)
        'scryfall_id': card['scryfall_id']!,
      if ((card['tcgdex_id'] ?? '').isNotEmpty) 'tcgdex_id': card['tcgdex_id']!,
      if ((card['pokemon_tcg_id'] ?? '').isNotEmpty)
        'pokemon_tcg_id': card['pokemon_tcg_id']!,
      if ((card['ygoprodeck_id'] ?? '').isNotEmpty)
        'ygoprodeck_id': card['ygoprodeck_id']!,
      if ((card['lorcast_id'] ?? '').isNotEmpty) 'lorcast_id': card['lorcast_id']!,
      if ((card['riftscribe_id'] ?? '').isNotEmpty)
        'riftscribe_id': card['riftscribe_id']!,
      if ((card['onepiece_card_id'] ?? '').isNotEmpty)
        'onepiece_card_id': card['onepiece_card_id']!,
      if ((card['altered_id'] ?? '').isNotEmpty) 'altered_id': card['altered_id']!,
      if ((card['swu_id'] ?? '').isNotEmpty) 'swu_id': card['swu_id']!,
      if ((card['dbs_id'] ?? '').isNotEmpty) 'dbs_id': card['dbs_id']!,
      if ((card['digimon_id'] ?? '').isNotEmpty) 'digimon_id': card['digimon_id']!,
      if ((card['catalog_id'] ?? '').isNotEmpty) 'catalog_id': card['catalog_id']!,
      'card_universe': subcategory.dbValue,
    };
  }

  static Map<String, dynamic> metadataFromTcgCard(
    TcgCatalogCard card,
    CardSubcategory subcategory,
  ) {
    return {
      ...metadataFromResult(card.raw, subcategory),
      if (card.setName != null) 'set_name': card.setName!,
      if (card.number != null) 'card_number': card.number!,
      if (card.rarity != null) 'rarity': card.rarity!,
      if (card.raw['card_lang'] != null) 'card_lang': card.raw['card_lang']!,
    };
  }

  static TcgCatalogCard catalogCardFromSearchHit(
    Map<String, String> hit,
    CardSubcategory subcategory,
  ) {
    final idKeys = switch (subcategory) {
      CardSubcategory.pokemon => ['tcgdex_id', 'pokemon_tcg_id'],
      CardSubcategory.magic => ['scryfall_id'],
      CardSubcategory.yugioh => ['ygoprodeck_id'],
      CardSubcategory.lorcana => ['lorcast_id'],
      CardSubcategory.riftbound => ['riftscribe_id'],
      CardSubcategory.onepiece => ['onepiece_card_id'],
      CardSubcategory.altered => ['altered_id', 'catalog_id'],
      CardSubcategory.swu => ['swu_id', 'catalog_id'],
      CardSubcategory.dragonball => ['dbs_id', 'catalog_id'],
      CardSubcategory.digimon => ['digimon_id', 'catalog_id'],
      _ => ['catalog_id'],
    };

    var id = '';
    for (final key in idKeys) {
      final v = hit[key];
      if (v != null && v.isNotEmpty) {
        id = v;
        break;
      }
    }
    if (id.isEmpty) id = hit['title'] ?? '';

    return TcgCatalogCard(
      id: id,
      name: hit['title'] ?? '',
      imageUrl: (hit['image_url'] ?? '').isNotEmpty ? hit['image_url'] : null,
      setName: (hit['set_name'] ?? '').isNotEmpty ? hit['set_name'] : null,
      number: (hit['card_number'] ?? '').isNotEmpty ? hit['card_number'] : null,
      rarity: (hit['rarity'] ?? '').isNotEmpty ? hit['rarity'] : null,
      raw: hit,
    );
  }

  static List<TcgCatalogCard> catalogCardsFromSearchHits(
    List<Map<String, String>> hits,
    CardSubcategory subcategory,
  ) =>
      hits.map((h) => catalogCardFromSearchHit(h, subcategory)).toList();
}
