import '../models/card_subcategory.dart';
import '../models/collection_item.dart';
import '../models/tcg_completion_summary.dart';
import 'collection_grid_grouper.dart';
import 'wishlist_market_metadata.dart';

/// Données de l'accueil Cartes (bandeau, vitrine, sets en cours) — logique pure.

/// Visuels officiels barrés « SAMPLE » (OPTCG / Bandai).
bool isSampleArtworkUrl(String? url) {
  final u = url?.trim().toLowerCase() ?? '';
  if (u.isEmpty) return false;
  return u.contains('sample') ||
      u.contains('optcgapi.com') ||
      u.contains('onepiece-cardgame.com');
}

bool _isOwned(CollectionItem i) => !i.isWishlist && !i.isSold && i.quantity > 0;

/// Valeur unitaire : prix payé, sinon cote moyenne, sinon occasion.
double? tcgItemValue(CollectionItem item) {
  for (final v in [
    item.purchasePrice,
    marketPriceAvgFromMetadata(item.metadata),
    marketSecondhandPriceFromMetadata(item.metadata),
  ]) {
    if (v != null && v > 0) return v;
  }
  return null;
}

class TcgHubStats {
  final int cards;
  final int binders;
  final int sets;
  final int wishlist;

  /// `null` quand aucun prix n'est renseigné.
  final double? estimatedValue;

  const TcgHubStats({
    required this.cards,
    required this.binders,
    required this.sets,
    this.wishlist = 0,
    this.estimatedValue,
  });

  String get summary =>
      '$cards carte${cards > 1 ? 's' : ''} · '
      '$binders classeur${binders > 1 ? 's' : ''} · '
      '$sets set${sets > 1 ? 's' : ''} touché${sets > 1 ? 's' : ''}';
}

TcgHubStats computeTcgHubStats({
  required Iterable<CollectionItem> items,
  required int binders,
  required Iterable<TcgSubcategoryStats> completion,
}) {
  var cards = 0;
  var wishlist = 0;
  var value = 0.0;
  for (final item in items) {
    if (item.isWishlist && !item.isSold) wishlist++;
    if (!_isOwned(item)) continue;
    cards++;
    value += (tcgItemValue(item) ?? 0) * item.quantity;
  }
  return TcgHubStats(
    cards: cards,
    binders: binders,
    sets: completion.fold(0, (sum, s) => sum + s.setsTouched),
    wishlist: wishlist,
    estimatedValue: value > 0 ? value : null,
  );
}

String _fold(String value) {
  const from = 'àáâäãçèéêëìíîïñòóôöõùúûüÿ';
  const to = 'aaaaaceeeeiiiinooooouuuuy';
  final out = StringBuffer();
  for (final char in value.toLowerCase().split('')) {
    final i = from.indexOf(char);
    out.write(i < 0 ? char : to[i]);
  }
  return out.toString();
}

/// Recherche dans la collection : nom, set, code ou numéro, sans accents.
bool tcgCardMatches(CollectionItem item, String query) {
  final words = _fold(query).split(RegExp(r'\s+')).where((w) => w.isNotEmpty);
  if (words.isEmpty) return true;
  final meta = item.metadata ?? const {};
  final haystack = _fold(
    [
      item.title,
      meta['set_name'],
      meta['set_code'],
      meta['card_number'],
    ].whereType<Object>().join(' '),
  );
  return words.every(haystack.contains);
}

/// Cartes « vedettes » pouvant être exposées.
bool _isShowcaseable(CollectionItem i) =>
    _isOwned(i) && (i.imageUrl?.trim().isNotEmpty ?? false);

/// Vitrine : la sélection [chosenIds] si elle existe, sinon favoris, puis
/// cartes les mieux cotées, puis les plus récentes.
List<CollectionItem> pickShowcaseCards(
  Iterable<CollectionItem> items, {
  int max = 6,
  List<String> chosenIds = const [],
}) {
  final owned = [
    for (final i in items)
      if (_isShowcaseable(i)) i,
  ];
  if (chosenIds.isNotEmpty) {
    final byId = {for (final i in owned) i.id: i};
    final chosen = [for (final id in chosenIds) ?byId[id]];
    if (chosen.isNotEmpty) return chosen;
  }
  final unique = [
    for (final group in CollectionGridGrouper.group(owned))
      // Un favori parmi les doublons représente le groupe.
      owned.firstWhere(
        (i) => i.isFavorite && group.itemIds.contains(i.id),
        orElse: () => group.item,
      ),
  ];
  unique.sort((a, b) {
    if (a.isFavorite != b.isFavorite) return a.isFavorite ? -1 : 1;
    final byValue = (tcgItemValue(b) ?? 0).compareTo(tcgItemValue(a) ?? 0);
    if (byValue != 0) return byValue;
    final sampleA = isSampleArtworkUrl(a.imageUrl);
    if (sampleA != isSampleArtworkUrl(b.imageUrl)) return sampleA ? 1 : -1;
    final da = a.createdAt?.millisecondsSinceEpoch ?? 0;
    final db = b.createdAt?.millisecondsSinceEpoch ?? 0;
    return db.compareTo(da);
  });
  return unique.take(max).toList();
}

class TcgHubSetProgress {
  final CardSubcategory subcategory;
  final TcgSetProgressRow row;

  const TcgHubSetProgress({required this.subcategory, required this.row});
}

/// Extensions les plus avancées (non terminées), tous TCG confondus.
List<TcgHubSetProgress> pickSetsInProgress(
  Iterable<TcgSubcategoryStats> stats, {
  int max = 4,
}) {
  final all = [
    for (final stat in stats)
      for (final row in stat.topSets)
        if ((row.ratio ?? 0) < 1)
          TcgHubSetProgress(subcategory: stat.subcategory, row: row),
  ];
  all.sort((a, b) {
    // Sans total connu, la progression est inconnue : après les autres.
    final byRatio = (b.row.ratio ?? -1).compareTo(a.row.ratio ?? -1);
    if (byRatio != 0) return byRatio;
    final byOwned = b.row.owned.compareTo(a.row.owned);
    if (byOwned != 0) return byOwned;
    return a.row.displayName.compareTo(b.row.displayName);
  });
  return all.take(max).toList();
}
