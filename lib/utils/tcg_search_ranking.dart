/// Helpers purs pour la recherche catalogue TCG (tests + UI).
bool tcgHitHasImage(Map<String, String> hit) {
  final url = hit['image_url']?.trim() ?? '';
  return url.isNotEmpty && hit['image_guessed'] == null;
}

/// Pousse les hits sans image en fin de liste, ordre stable sinon.
List<Map<String, String>> sortCatalogHitsPreferImage(
  List<Map<String, String>> hits,
) {
  final indexed = hits.asMap().entries.toList();
  indexed.sort((a, b) {
    final ai = tcgHitHasImage(a.value);
    final bi = tcgHitHasImage(b.value);
    if (ai != bi) return ai ? -1 : 1;
    return a.key.compareTo(b.key);
  });
  return [for (final e in indexed) e.value];
}

String tcgSearchHitSubtitle(Map<String, String> hit) {
  final parts = <String>[];
  final set = hit['set_name']?.trim() ?? '';
  if (set.isNotEmpty) parts.add(set);
  final number = hit['card_number']?.trim() ?? '';
  if (number.isNotEmpty) parts.add('#$number');
  final year = _yearOf(hit);
  if (year != null) parts.add(year);
  return parts.join(' · ');
}

String? _yearOf(Map<String, String> hit) {
  for (final key in ['release_year', 'year', 'released_at', 'release_date']) {
    final raw = hit[key]?.trim() ?? '';
    if (raw.length >= 4) {
      final y = raw.substring(0, 4);
      if (int.tryParse(y) != null) return y;
    }
  }
  return null;
}

/// FR d’abord, repli EN si aucun hit (recherche catalogue).
Future<List<T>> searchWithFrEnFallback<T>({
  required String lang,
  required Future<List<T>> Function(String lang) searchLang,
}) async {
  final primary = await searchLang(lang);
  if (primary.isNotEmpty) return primary;
  if (lang == 'fr') return searchLang('en');
  return primary;
}
