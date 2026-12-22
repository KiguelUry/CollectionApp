import '../models/card_subcategory.dart';
import '../models/collection_item.dart';

class TcgUniverseCounts {
  final CardSubcategory subcategory;
  final int owned;
  final int wishlist;
  final List<String> featuredImageUrls;

  const TcgUniverseCounts({
    required this.subcategory,
    required this.owned,
    required this.wishlist,
    this.featuredImageUrls = const [],
  });

  int get total => owned + wishlist;
  bool get isActive => total > 0;
}

class TcgHubPartition {
  final List<TcgUniverseCounts> active;
  final List<TcgUniverseCounts> explore;

  const TcgHubPartition({required this.active, required this.explore});
}

/// Répartit les univers : classeurs actifs vs tiroir « Explorer ».
TcgHubPartition partitionTcgHub(Iterable<CollectionItem> items) {
  final owned = <CardSubcategory, int>{};
  final wish = <CardSubcategory, int>{};
  final images = <CardSubcategory, List<String>>{};

  for (final item in items) {
    final sub = item.cardSubcategory;
    if (sub == null) continue;
    if (item.isWishlist) {
      wish[sub] = (wish[sub] ?? 0) + 1;
    } else if (item.quantity > 0 && !item.isSold) {
      owned[sub] = (owned[sub] ?? 0) + 1;
    }
    final url = item.imageUrl?.trim() ?? '';
    if (url.isNotEmpty) {
      final list = images.putIfAbsent(sub, () => <String>[]);
      if (list.length < 3 && !list.contains(url)) list.add(url);
    }
  }

  final active = <TcgUniverseCounts>[];
  final explore = <TcgUniverseCounts>[];
  for (final sub in CardSubcategory.hubOrder) {
    final counts = TcgUniverseCounts(
      subcategory: sub,
      owned: owned[sub] ?? 0,
      wishlist: wish[sub] ?? 0,
      featuredImageUrls: images[sub] ?? const [],
    );
    if (counts.isActive) {
      active.add(counts);
    } else {
      explore.add(counts);
    }
  }
  return TcgHubPartition(active: active, explore: explore);
}

const tcgHubToolbarLabels = [
  'Toutes mes cartes',
  'Wishlist',
  'Extensions & Séries',
  'Complétion',
  'Desiderata',
  'Import CSV',
  'Modifs',
];
