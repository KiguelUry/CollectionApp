import '../models/collection_category.dart';
import '../models/collection_item.dart';
import 'inventory_service.dart';
import 'user_boardgame_collection_service.dart';

/// Index mémoire : jeux possédés (perso + groupes) pour badges Wishlist.
class OwnedElsewhereInfo {
  final int count;
  final bool personal;
  final List<String> groupLabels;

  const OwnedElsewhereInfo({
    required this.count,
    required this.personal,
    this.groupLabels = const [],
  });

  String get chipLabel {
    if (personal && groupLabels.isEmpty) return '📦 Possédé ($count)';
    if (!personal && groupLabels.isNotEmpty) {
      return '👥 Groupe ($count)';
    }
    return '👥 Possédé ($count)';
  }

  String get detailLabel {
    final parts = <String>[];
    if (personal) parts.add('Perso');
    for (final g in groupLabels) {
      parts.add(g);
    }
    if (parts.isEmpty) return 'Possédé : $count';
    return 'Possédé : $count (${parts.join(' · ')})';
  }
}

enum CatalogPresence { none, owned, wishlist }

abstract final class OwnedCatalogIndex {
  static final Map<String, OwnedElsewhereInfo> _byKey = {};
  static final Set<String> _wishKeys = {};
  static bool _hydratedFromInventory = false;

  static OwnedElsewhereInfo? lookup(CollectionItem item) {
    final key = UserBoardgameCollectionService.catalogKeyFromMetadata(
      item.metadata,
      item.title,
    );
    return _byKey[key];
  }

  static OwnedElsewhereInfo? lookupKey(String key) => _byKey[key];

  static CatalogPresence presenceFor({
    String? bggId,
    String? title,
  }) {
    final key = UserBoardgameCollectionService.catalogKeyForGame(
      bggId?.trim() ?? '',
      title?.trim() ?? '',
    );
    if (key.isEmpty || key == 'title:') return CatalogPresence.none;
    if (_byKey.containsKey(key)) return CatalogPresence.owned;
    if (_wishKeys.contains(key)) return CatalogPresence.wishlist;
    return CatalogPresence.none;
  }

  /// Reconstruit depuis la collection active (possédés + wishlist séparés).
  static void rebuild(Iterable<CollectionItem> items) {
    _byKey.clear();
    _wishKeys.clear();
    final acc = <String, _Acc>{};
    for (final item in items) {
      if (item.isSold) continue;
      final key = UserBoardgameCollectionService.catalogKeyFromMetadata(
        item.metadata,
        item.title,
      );
      if (item.isWishlist) {
        _wishKeys.add(key);
        continue;
      }
      final a = acc.putIfAbsent(key, _Acc.new);
      a.count++;
      if (item.groupId != null && item.groupId!.isNotEmpty) {
        final name = item.groupName?.trim();
        final loc = item.locationLabel?.trim();
        final label = [
          if (name != null && name.isNotEmpty) name,
          if (loc != null && loc.isNotEmpty) loc,
        ].join(' · ');
        if (label.isNotEmpty) a.groups.add(label);
      } else {
        a.personal = true;
      }
    }
    for (final e in acc.entries) {
      _byKey[e.key] = OwnedElsewhereInfo(
        count: e.value.count,
        personal: e.value.personal,
        groupLabels: e.value.groups.toList(),
      );
    }
    _hydratedFromInventory = true;
  }

  /// Garantit un index à jour depuis l’inventaire (recherche BGG froide).
  static Future<void> ensureLoaded() async {
    if (_hydratedFromInventory && (_byKey.isNotEmpty || _wishKeys.isNotEmpty)) {
      return;
    }
    try {
      final items = await InventoryService().fetchOwnedItems();
      rebuild(
        items.where((i) => i.category == CollectionCategory.boardgame),
      );
    } catch (_) {
      // Index vide : pas de pastille, pas bloquant.
    }
  }
}

class _Acc {
  int count = 0;
  bool personal = false;
  final Set<String> groups = {};
}
