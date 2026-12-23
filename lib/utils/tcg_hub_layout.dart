import '../models/card_subcategory.dart';
import '../models/collection_item.dart';
import 'tcg_hub_home.dart';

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
///
/// [TcgUniverseCounts.featuredImageUrls] est trié par priorité : la première
/// image est au premier plan. Avec des cartes épinglées, ce sont exactement
/// elles, dans l'ordre choisi ; sinon trois visuels, sans « SAMPLE » d'abord.
TcgHubPartition partitionTcgHub(
  Iterable<CollectionItem> items, {
  Map<CardSubcategory, List<String>> pinnedIds = const {},
}) {
  final owned = <CardSubcategory, int>{};
  final wish = <CardSubcategory, int>{};
  final images = <CardSubcategory, Map<String, int>>{};
  final byId = <String, CollectionItem>{};

  for (final item in items) {
    byId[item.id] = item;
    final sub = item.cardSubcategory;
    if (sub == null) continue;
    if (item.isWishlist) {
      wish[sub] = (wish[sub] ?? 0) + 1;
    } else if (item.quantity > 0 && !item.isSold) {
      owned[sub] = (owned[sub] ?? 0) + 1;
    }
    final url = item.imageUrl?.trim() ?? '';
    if (url.isNotEmpty) {
      // Rang : propre avant SAMPLE, possédée avant wishlist.
      final rank =
          (isSampleArtworkUrl(url) ? 2 : 0) + (item.isWishlist ? 1 : 0);
      final ranked = images.putIfAbsent(sub, () => <String, int>{});
      final previous = ranked[url];
      if (previous == null || rank < previous) ranked[url] = rank;
    }
  }

  List<String> featured(CardSubcategory sub) {
    final pinned = <String>{
      for (final id in pinnedIds[sub] ?? const <String>[])
        if (byId[id]?.cardSubcategory == sub)
          if (byId[id]?.imageUrl?.trim() case final url? when url.isNotEmpty)
            url,
    };
    if (pinned.isNotEmpty) return pinned.toList();
    final entries = (images[sub] ?? const <String, int>{}).entries.toList();
    // Tri stable : à rang égal, l'ordre de la collection est conservé.
    final indexed = entries.asMap().entries.toList()
      ..sort((a, b) {
        final byRank = a.value.value.compareTo(b.value.value);
        return byRank != 0 ? byRank : a.key.compareTo(b.key);
      });
    return [for (final e in indexed.take(3)) e.value.key];
  }

  final active = <TcgUniverseCounts>[];
  final explore = <TcgUniverseCounts>[];
  for (final sub in CardSubcategory.hubOrder) {
    final counts = TcgUniverseCounts(
      subcategory: sub,
      owned: owned[sub] ?? 0,
      wishlist: wish[sub] ?? 0,
      featuredImageUrls: featured(sub),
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
