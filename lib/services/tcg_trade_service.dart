import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/card_subcategory.dart';
import '../models/collection_category.dart';
import '../models/collection_item.dart';
import '../utils/friend_item_overlap.dart';
import 'friend_service.dart';
import 'inventory_service.dart';

enum TcgTradeKind {
  /// Un ami possède une carte de ta wishlist.
  theyHaveIWish,
  /// Tu possèdes une carte de la wishlist d’un ami.
  iHaveTheyWish,
}

class TcgTradeOpportunity {
  final TcgTradeKind kind;
  final CollectionItem card;
  final String friendId;
  final String friendUsername;
  final String? friendAvatar;
  final String? friendAccent;
  /// Ta copie (wishlist ou possession) quand on matche côté « moi ».
  final CollectionItem? myMatch;

  const TcgTradeOpportunity({
    required this.kind,
    required this.card,
    required this.friendId,
    required this.friendUsername,
    this.friendAvatar,
    this.friendAccent,
    this.myMatch,
  });

  CardSubcategory get subcategory =>
      CardSubcategory.fromDbValue(card.subcategory);

  String get setLabel {
    final meta = card.metadata ?? const {};
    final name = meta['set_name']?.toString().trim();
    if (name != null && name.isNotEmpty) return name;
    final code = meta['set_code']?.toString().trim();
    if (code != null && code.isNotEmpty) return code;
    return subcategory.label;
  }
}

/// Desiderata TCG : croisements wishlist ↔ collection entre amis.
class TcgTradeService {
  final _client = Supabase.instance.client;
  final _friends = FriendService();

  Future<({List<TcgTradeOpportunity> chase, List<TcgTradeOpportunity> lend})>
      fetchOpportunities({int limitPerSide = 40}) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) {
      return (chase: <TcgTradeOpportunity>[], lend: <TcgTradeOpportunity>[]);
    }

    final friends = await _friends.fetchFriends();
    if (friends.isEmpty) {
      return (chase: <TcgTradeOpportunity>[], lend: <TcgTradeOpportunity>[]);
    }

    final friendById = <String, Map<String, dynamic>>{
      for (final f in friends)
        if (f['profile_id'] is String)
          f['profile_id'] as String: Map<String, dynamic>.from(f),
    };
    final friendIds = friendById.keys.toList();
    if (friendIds.isEmpty) {
      return (chase: <TcgTradeOpportunity>[], lend: <TcgTradeOpportunity>[]);
    }

    final mine = await InventoryService().fetchOwnedItems();
    final myCards = [
      for (final i in mine)
        if (i.category == CollectionCategory.card &&
            !i.isSold &&
            (i.addedBy == userId || i.locationUserId == userId))
          i,
    ];
    final myWishKeys = <String>{};
    final myOwnedKeys = <String>{};
    final myWishByKey = <String, CollectionItem>{};
    final myOwnedByKey = <String, CollectionItem>{};

    for (final item in myCards) {
      final keys = overlapKeysForItem(item);
      if (item.isWishlist) {
        myWishKeys.addAll(keys);
        for (final k in keys) {
          myWishByKey.putIfAbsent(k, () => item);
        }
      } else {
        myOwnedKeys.addAll(keys);
        for (final k in keys) {
          myOwnedByKey.putIfAbsent(k, () => item);
        }
      }
    }

    final viewable = <String>[];
    final wishlistOk = <String>{};
    for (final id in friendIds) {
      try {
        if (await _friends.canViewFriendCollection(id)) {
          viewable.add(id);
          if (await _friends.canViewFriendWishlist(id)) {
            wishlistOk.add(id);
          }
        }
      } catch (_) {}
    }
    if (viewable.isEmpty) {
      return (chase: <TcgTradeOpportunity>[], lend: <TcgTradeOpportunity>[]);
    }

    List rows;
    try {
      rows = await _client
          .from('collection_items')
          .select(InventoryService.hubSelect)
          .eq('category', CollectionCategory.card.dbValue)
          .inFilter('added_by', viewable)
          .eq('is_sold', false)
          .order('title')
          .limit(2500) as List;
    } catch (_) {
      return (chase: <TcgTradeOpportunity>[], lend: <TcgTradeOpportunity>[]);
    }

    final chase = <TcgTradeOpportunity>[];
    final lend = <TcgTradeOpportunity>[];
    final seenChase = <String>{};
    final seenLend = <String>{};

    for (final raw in rows) {
      final map = Map<String, dynamic>.from(raw as Map);
      final item = CollectionItem.fromJson(map);
      final friendId = item.addedBy;
      if (friendId == null || friendId.isEmpty) continue;
      final profile = friendById[friendId];
      if (profile == null) continue;

      final keys = overlapKeysForItem(item);
      if (keys.isEmpty) continue;

      final username = profile['username']?.toString() ?? 'Ami';
      final avatar = profile['avatar_url']?.toString();
      final accent = profile['accent_color']?.toString();

      if (item.isWishlist || myWishKeys.isEmpty) continue;
      final hitKey = _firstSharedKey(keys, myWishKeys);
      if (hitKey == null) continue;
      final dedupe = '$friendId|$hitKey';
      if (!seenChase.add(dedupe)) continue;
      chase.add(
        TcgTradeOpportunity(
          kind: TcgTradeKind.theyHaveIWish,
          card: item,
          friendId: friendId,
          friendUsername: username,
          friendAvatar: avatar,
          friendAccent: accent,
          myMatch: myWishByKey[hitKey],
        ),
      );
      if (chase.length >= limitPerSide) break;
    }

    if (myOwnedKeys.isNotEmpty) {
      for (final raw in rows) {
        final map = Map<String, dynamic>.from(raw as Map);
        final item = CollectionItem.fromJson(map);
        if (!item.isWishlist) continue;
        final friendId = item.addedBy;
        if (friendId == null || !wishlistOk.contains(friendId)) continue;
        final profile = friendById[friendId];
        if (profile == null) continue;

        final keys = overlapKeysForItem(item);
        final hitKey = _firstSharedKey(keys, myOwnedKeys);
        if (hitKey == null) continue;
        final dedupe = '$friendId|$hitKey';
        if (!seenLend.add(dedupe)) continue;

        lend.add(
          TcgTradeOpportunity(
            kind: TcgTradeKind.iHaveTheyWish,
            card: item,
            friendId: friendId,
            friendUsername: profile['username']?.toString() ?? 'Ami',
            friendAvatar: profile['avatar_url']?.toString(),
            friendAccent: profile['accent_color']?.toString(),
            myMatch: myOwnedByKey[hitKey],
          ),
        );
        if (lend.length >= limitPerSide) break;
      }
    }

    chase.sort((a, b) => a.card.title.compareTo(b.card.title));
    lend.sort((a, b) => a.card.title.compareTo(b.card.title));
    return (chase: chase, lend: lend);
  }

  static String? _firstSharedKey(Set<String> a, Set<String> b) {
    for (final k in a) {
      if (b.contains(k)) return k;
    }
    return null;
  }
}
