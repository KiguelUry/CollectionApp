import '../models/book_subcategory.dart';

/// Libellé de carte : « 1 tome », « 4 tomes ».
String bookSeriesVolumeCountLabel(int totalSlots) =>
    totalSlots == 1 ? '1 tome' : '$totalSlots tomes';

/// Une série (ou un livre isolé) reste dans « Collection » dès qu’au moins
/// un tome est possédé. Les séries suivies à 0 tome vivent uniquement
/// dans l’onglet Wishlist.
bool bookSeriesIsOwned({required int ownedCount}) => ownedCount > 0;

bool bookSeriesIsDiscoverOnly({required int ownedCount}) => ownedCount < 1;

/// Filtre Collection vs À découvrir, puis sous-catégorie.
bool bookSeriesMatchesCollectionFilter({
  required int ownedCount,
  required BookSubcategory subcategory,
  required bool discoverOnly,
  BookSubcategory? subcategoryFilter,
}) {
  if (discoverOnly) {
    if (!bookSeriesIsDiscoverOnly(ownedCount: ownedCount)) return false;
  } else if (!bookSeriesIsOwned(ownedCount: ownedCount)) {
    return false;
  }
  if (subcategoryFilter != null && subcategory != subcategoryFilter) {
    return false;
  }
  return true;
}

int countDiscoverSeries(Iterable<int> ownedCounts) => ownedCounts
    .where((ownedCount) => bookSeriesIsDiscoverOnly(ownedCount: ownedCount))
    .length;

/// Compteurs des puces Tous / Manga / BD… selon le mode possédé vs à découvrir.
Map<BookSubcategory?, int> bookSubcategoryCounts({
  required Iterable<({int ownedCount, BookSubcategory subcategory})> entries,
  required bool discoverOnly,
}) {
  final counts = <BookSubcategory?, int>{null: 0};
  for (final sub in BookSubcategory.filterChips) {
    counts[sub] = 0;
  }
  for (final e in entries) {
    if (!bookSeriesMatchesCollectionFilter(
      ownedCount: e.ownedCount,
      subcategory: e.subcategory,
      discoverOnly: discoverOnly,
    )) {
      continue;
    }
    counts[null] = (counts[null] ?? 0) + 1;
    counts[e.subcategory] = (counts[e.subcategory] ?? 0) + 1;
  }
  return counts;
}
