import '../models/collection_category.dart';
import '../models/collection_item.dart';
import 'category_hub_order.dart';

/// Découpe les tuiles hub : collections peuplées vs catégories encore vides.
class HubHomeSections {
  final List<HubTileEntry> populated;
  final List<HubTileEntry> empty;

  const HubHomeSections({required this.populated, required this.empty});
}

/// Une tuile rejoint « Mes collections » dès qu’elle a au moins 1 objet
/// possédé ou en wishlist. Les collections perso restent toujours visibles.
bool hubTileIsPopulated({
  required HubTileEntry tile,
  required Map<CollectionCategory, int> ownedCounts,
  required Map<CollectionCategory, int> wishlistCounts,
}) {
  if (tile.customType != null) return true;
  final cat = tile.category;
  if (cat == null) return false;
  return (ownedCounts[cat] ?? 0) > 0 || (wishlistCounts[cat] ?? 0) > 0;
}

HubHomeSections splitHubHomeTiles({
  required List<HubTileEntry> tiles,
  required Map<CollectionCategory, int> ownedCounts,
  required Map<CollectionCategory, int> wishlistCounts,
}) {
  final populated = <HubTileEntry>[];
  final empty = <HubTileEntry>[];
  for (final tile in tiles) {
    if (hubTileIsPopulated(
      tile: tile,
      ownedCounts: ownedCounts,
      wishlistCounts: wishlistCounts,
    )) {
      populated.add(tile);
    } else {
      empty.add(tile);
    }
  }
  return HubHomeSections(populated: populated, empty: empty);
}

/// Libellés secondaires d’une tuile hub (doubles / extensions).
/// Sur largeur compacte : `2 doubles · 21 ext.` pour tenir sans ellipse.
List<String> hubCategoryExtraParts({
  required int duplicates,
  required int expansions,
  required bool compact,
}) {
  return [
    if (duplicates > 0)
      compact
          ? (duplicates == 1 ? '1 double' : '$duplicates doubles')
          : 'Double(s) : $duplicates',
    if (expansions > 0)
      compact
          ? (expansions == 1 ? '1 ext.' : '$expansions ext.')
          : (expansions == 1 ? '1 extension' : '$expansions extensions'),
  ];
}

/// Collections réellement peuplées (catégories actives + collections perso).
int countNonEmptyCollections({
  required Iterable<CollectionItem> items,
  required Set<CollectionCategory> active,
}) {
  final cats = <CollectionCategory>{};
  final custom = <String>{};
  for (final item in items) {
    if (item.isSold || item.isExpansion) continue;
    if (item.category == CollectionCategory.custom) {
      final sub = item.subcategory?.trim();
      if (sub != null && sub.isNotEmpty) custom.add(sub);
      continue;
    }
    if (active.contains(item.category)) cats.add(item.category);
  }
  return cats.length + custom.length;
}
