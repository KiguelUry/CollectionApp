import '../models/card_subcategory.dart';
import '../models/category_metadata.dart';
import '../models/collection_item.dart';
import '../models/pokemon_card_lang.dart';
import '../models/tcg_set_info.dart';
import 'card_item_metadata.dart';
import 'wishlist_market_metadata.dart';

/// Sous-titre compact sous le nom (bloc · série · n°/total).
String? tcgCatalogSubtitle(
  TcgCatalogCard card, {
  String? blockName,
  String? setName,
  int? setTotal,
}) {
  final block =
      blockName ?? card.raw['block_name'] ?? card.raw['series_name'];
  final set = setName ?? card.setName ?? card.raw['set_name'];
  final parts = <String>[];

  final blockTrim = block?.trim();
  final setTrim = set?.trim();
  if (blockTrim != null &&
      blockTrim.isNotEmpty &&
      blockTrim.toLowerCase() != (setTrim ?? '').toLowerCase()) {
    parts.add(blockTrim);
  }
  if (setTrim != null && setTrim.isNotEmpty) {
    parts.add(setTrim);
  }

  final num = card.number ?? card.raw['card_number'];
  final total = setTotal ?? int.tryParse(card.raw['set_total'] ?? '');
  if (num != null && num.trim().isNotEmpty) {
    parts.add(
      total != null && total > 0 ? '$num/$total' : num.trim(),
    );
  }

  return parts.isEmpty ? null : parts.join(' · ');
}

/// Sous-titre pour une carte en collection (bloc · série · n°/total).
String? tcgCollectionItemSubtitle(CollectionItem item) {
  final m = item.metadata;
  if (m == null) return null;

  final parts = <String>[];
  final lang = m['card_lang']?.toString();
  if (lang != null && lang.isNotEmpty) {
    parts.add(PokemonCardLang.shortLabel(lang));
  }
  final block = m['block_name'] ?? m['series_name'];
  final set = m['set_name'];
  final blockTrim = block?.toString().trim();
  final setTrim = set?.toString().trim();

  if (blockTrim != null &&
      blockTrim.isNotEmpty &&
      blockTrim.toLowerCase() != (setTrim ?? '').toLowerCase()) {
    parts.add(blockTrim);
  }
  if (setTrim != null && setTrim.isNotEmpty) {
    parts.add(setTrim);
  }

  final num = m['card_number'] ?? m['number'];
  final total = m['set_total'];
  if (num != null && num.toString().trim().isNotEmpty) {
    parts.add(
      total != null && total.toString().isNotEmpty
          ? '${num.toString().trim()}/${total.toString().trim()}'
          : num.toString().trim(),
    );
  }

  return parts.isEmpty ? null : parts.join(' · ');
}

/// Ligne secondaire de tuile : Set / n°, sinon univers TCG.
String? tcgCardTileSecondaryLine(CollectionItem item) {
  final m = item.metadata;
  final set = m?['set_name']?.toString().trim();
  final num = (m?['card_number'] ?? m?['number'])?.toString().trim();
  final total = m?['set_total']?.toString().trim();
  final parts = <String>[];
  if (set != null && set.isNotEmpty) parts.add(set);
  if (num != null && num.isNotEmpty) {
    parts.add(total != null && total.isNotEmpty ? '$num/$total' : 'n° $num');
  }
  if (parts.isNotEmpty) return parts.join(' · ');

  final sub = item.cardSubcategory;
  if (sub != null && sub != CardSubcategory.other) return sub.label;
  return tcgCollectionItemSubtitle(item);
}

String? tcgCardConditionLabel(CollectionItem item) {
  final raw = item.metadata?['condition']?.toString().trim();
  if (raw == null || raw.isEmpty) return null;
  return CardCondition.fromDbValue(raw).label;
}

String? tcgCardGradeLabel(CollectionItem item) {
  if (item.metadata?['is_graded'] != true) return null;
  final company =
      GradingCompany.fromDbValue(item.metadata?['grading_company']?.toString())
          .label;
  final grade = item.metadata?['grade']?.toString().trim();
  if (grade == null || grade.isEmpty) return company;
  return '$company $grade';
}

String? tcgCardFoilLabel(CollectionItem item) {
  final m = item.metadata;
  if (m == null) return null;
  if (m['is_foil'] == true || m['foil'] == true) return 'Foil';
  final finish = (m['finish'] ?? m['foil'] ?? m['holo'])?.toString().trim();
  if (finish != null && finish.isNotEmpty && finish != 'false') {
    final lower = finish.toLowerCase();
    if (lower.contains('reverse')) return 'Reverse';
    if (lower.contains('holo') || lower.contains('foil')) return 'Holo';
  }
  final rarity = cardRarityFromMetadata(m)?.toLowerCase() ?? '';
  if (rarity.contains('reverse')) return 'Reverse';
  if (rarity.contains('holo') ||
      rarity.contains('foil') ||
      rarity.contains('holograph')) {
    return 'Holo';
  }
  return null;
}

String? tcgCardValueLabel(CollectionItem item) {
  final paid = item.purchasePrice;
  if (paid != null && paid > 0) {
    return formatEuroChip(paid, compact: false);
  }
  final avg = marketPriceAvgFromMetadata(item.metadata);
  if (avg != null && avg > 0) {
    return '~${formatEuroChip(avg, compact: false)}';
  }
  final market = marketSecondhandPriceFromMetadata(item.metadata);
  if (market != null && market > 0) {
    return '~${formatEuroChip(market, compact: false)}';
  }
  return null;
}
