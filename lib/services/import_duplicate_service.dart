import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/collection_category.dart';
import '../models/collection_item.dart';
import '../utils/collection_item_filters.dart';
import '../utils/collection_item_scope.dart';
import 'collection_refresh.dart';
import 'inventory_service.dart';

class DuplicateCandidateGroup {
  final List<CollectionItem> items;
  final String reason;

  const DuplicateCandidateGroup({
    required this.items,
    required this.reason,
  });

  CollectionItem get suggestedKeeper {
    final scored = [...items]..sort((a, b) {
        final sa = _score(a);
        final sb = _score(b);
        if (sa != sb) return sb.compareTo(sa);
        final ca = a.createdAt;
        final cb = b.createdAt;
        if (ca != null && cb != null) return ca.compareTo(cb);
        return a.title.compareTo(b.title);
      });
    return scored.first;
  }

  static int _score(CollectionItem i) {
    var s = 0;
    if (i.imageUrl != null && i.imageUrl!.isNotEmpty) s += 4;
    if (i.rating != null && i.rating! > 0) s += 3;
    if (i.review != null && i.review!.trim().isNotEmpty) s += 2;
    if (i.purchasePrice != null) s += 1;
    if ((i.metadata?.length ?? 0) > 3) s += 1;
    if (i.quantity > 1) s += 1;
    return s;
  }
}

/// Détecte les quasi-doublons créés surtout par les imports
/// (même id externe ou titre normalisé), hors simple quantité > 1.
abstract final class ImportDuplicateService {
  static const importCategories = <CollectionCategory>{
    CollectionCategory.movie,
    CollectionCategory.media,
    CollectionCategory.videogame,
    CollectionCategory.boardgame,
    CollectionCategory.book,
    CollectionCategory.lego,
    CollectionCategory.card,
  };

  static String normalizeTitle(String raw) {
    var s = raw.toLowerCase().trim();
    s = s.replaceAll(RegExp(r'\([^)]*\d{4}[^)]*\)'), ' ');
    s = s.replaceAll(RegExp(r"[^\w\s]+", unicode: true), ' ');
    s = s.replaceAll(RegExp(r'\s+'), ' ').trim();
    // Articles fréquents en tête.
    s = s.replaceFirst(
      RegExp(r'^(the|a|an|le|la|les|un|une|l|el|los|las)\s+'),
      '',
    );
    return s;
  }

  static String? _externalKey(CollectionItem item) {
    final m = item.metadata;
    if (m == null) return null;
    const keys = [
      'tmdb_id',
      'letterboxd_uri',
      'discogs_release_id',
      'steam_appid',
      'bgg_id',
      'rawg_id',
      'rebrickable_id',
      'itunes_id',
      'anilist_id',
      'openlibrary_id',
      'isbn',
      'isbn13',
      'scryfall_id',
      'tcgdex_id',
      'ygoprodeck_id',
      'lorcast_id',
      'riftscribe_id',
    ];
    for (final k in keys) {
      final v = m[k]?.toString().trim();
      if (v != null && v.isNotEmpty) return '$k:$v';
    }
    return null;
  }

  /// Vrai doublon d’import = **tes** fiches perso uniquement.
  /// Pas les copies groupe / foyer / objet d’un autre posé chez toi —
  /// sinon on propose de fusionner (supprimer) la fiche de quelqu’un d’autre.
  static bool isPersonalOwnedCopy(CollectionItem i, String userId) {
    if (!isActiveCollectionItem(i) || i.isSold) return false;
    if (i.addedBy != userId) return false;
    final gid = i.groupId;
    if (gid != null && gid.isNotEmpty) return false;
    return true;
  }

  static Future<List<DuplicateCandidateGroup>> findCandidates({
    CollectionCategory? category,
  }) async {
    final userId = CollectionItemScope.currentUserId;
    if (userId == null) return const [];

    final all = await InventoryService().fetchOwnedItems();
    final scoped = all.where((i) {
      if (!isPersonalOwnedCopy(i, userId)) return false;
      if (category != null) return i.category == category;
      return importCategories.contains(i.category);
    }).toList();
    return findInList(scoped);
  }

  static List<DuplicateCandidateGroup> findInList(List<CollectionItem> items) {
    final byExt = <String, List<CollectionItem>>{};
    final byTitle = <String, List<CollectionItem>>{};
    final claimed = <String>{};
    // Défense en profondeur : ignore qty 0 / wishlist même si l’appelant rate le filtre.
    items = [
      for (final i in items)
        if (isActiveCollectionItem(i) && !i.isSold) i,
    ];

    for (final item in items) {
      final ext = _externalKey(item);
      if (ext != null) {
        byExt.putIfAbsent(ext, () => []).add(item);
      }
      final titleKey = '${item.category.dbValue}|${normalizeTitle(item.title)}';
      if (normalizeTitle(item.title).isNotEmpty) {
        byTitle.putIfAbsent(titleKey, () => []).add(item);
      }
    }

    final out = <DuplicateCandidateGroup>[];

    for (final entry in byExt.entries) {
      final unique = _uniqueById(entry.value);
      if (unique.length < 2) continue;
      for (final i in unique) {
        claimed.add(i.id);
      }
      out.add(
        DuplicateCandidateGroup(
          items: unique,
          reason: 'Même identifiant catalogue (${entry.key.split(':').first})',
        ),
      );
    }

    for (final entry in byTitle.entries) {
      final unique = _uniqueById(entry.value)
          .where((i) => !claimed.contains(i.id))
          .toList();
      // Titre seul : seulement si au moins 2 lignes distinctes.
      if (unique.length < 2) continue;
      // Ignore si c’est juste 1 ligne avec qty>1 (géré dans Échanges).
      if (unique.length == 1) continue;
      for (final i in unique) {
        claimed.add(i.id);
      }
      out.add(
        DuplicateCandidateGroup(
          items: unique,
          reason: 'Titre très proche',
        ),
      );
    }

    out.sort((a, b) => a.suggestedKeeper.title.compareTo(b.suggestedKeeper.title));
    return out;
  }

  static List<CollectionItem> _uniqueById(List<CollectionItem> items) {
    final seen = <String>{};
    final out = <CollectionItem>[];
    for (final i in items) {
      if (seen.add(i.id)) out.add(i);
    }
    return out;
  }

  /// Conserve [keeper], additionne les quantités, supprime les autres.
  static Future<void> resolveKeep(
    CollectionItem keeper,
    List<CollectionItem> discard,
  ) async {
    if (discard.isEmpty) return;
    final client = Supabase.instance.client;
    var qty = keeper.quantity < 1 ? 1 : keeper.quantity;
    for (final d in discard) {
      qty += d.quantity < 1 ? 1 : d.quantity;
    }
    final meta = Map<String, dynamic>.from(keeper.metadata ?? {});
    for (final d in discard) {
      final dm = d.metadata;
      if (dm == null) continue;
      for (final e in dm.entries) {
        meta.putIfAbsent(e.key, () => e.value);
      }
    }
    final previousMerged = meta['merged_duplicate_ids'] is List
        ? (meta['merged_duplicate_ids'] as List).map((e) => e.toString())
        : const <String>[];
    meta['merged_duplicate_ids'] = [
      ...previousMerged,
      ...discard.map((d) => d.id),
    ];

    String? imageUrl = keeper.imageUrl;
    if (imageUrl == null || imageUrl.isEmpty) {
      for (final d in discard) {
        final u = d.imageUrl;
        if (u != null && u.isNotEmpty) {
          imageUrl = u;
          break;
        }
      }
    }
    double? rating = keeper.rating;
    if (rating == null) {
      for (final d in discard) {
        final r = d.rating;
        if (r != null && (rating == null || r > rating)) rating = r;
      }
    }

    final image = (imageUrl != null && imageUrl.isNotEmpty) ? imageUrl : null;
    await client.from('collection_items').update({
      'quantity': qty,
      'metadata': meta,
      'image_url': ?image,
      'rating': ?rating,
    }).eq('id', keeper.id);

    for (final d in discard) {
      await client.from('collection_items').delete().eq('id', d.id);
    }
    InventoryService.invalidateCache();
    CollectionRefresh.instance.bump();
  }

  static Future<void> resolveIgnorePair(List<CollectionItem> items) async {
    // Marque les ids pour ne plus les proposer ensemble (local metadata flag).
    final client = Supabase.instance.client;
    final ids = items.map((i) => i.id).toList()..sort();
    final stamp = ids.join('|');
    for (final item in items) {
      final meta = Map<String, dynamic>.from(item.metadata ?? {});
      final previousIgnored = meta['duplicate_ignore_keys'] is List
          ? (meta['duplicate_ignore_keys'] as List).map((e) => '$e')
          : const <String>[];
      final ignored = <String>{
        ...previousIgnored,
        stamp,
      };
      meta['duplicate_ignore_keys'] = ignored.toList();
      await client
          .from('collection_items')
          .update({'metadata': meta}).eq('id', item.id);
    }
    InventoryService.invalidateCache();
  }

  static bool isIgnored(DuplicateCandidateGroup group) {
    final ids = group.items.map((i) => i.id).toList()..sort();
    final stamp = ids.join('|');
    for (final item in group.items) {
      final raw = item.metadata?['duplicate_ignore_keys'];
      if (raw is List && raw.map((e) => '$e').contains(stamp)) return true;
    }
    return false;
  }
}
