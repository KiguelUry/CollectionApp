import 'dart:async';
import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/collection_category.dart';
import '../models/collection_item.dart';
import '../utils/whereabouts_persistence.dart';

/// Entrée d'historique local (ajouts / suppressions / lieux / prêts).
class CollectionChangeEvent {
  final String id;
  /// added | deleted | location | loaned | returned
  final String action;
  final DateTime at;
  final CollectionCategory category;
  final String title;
  final String? imageUrl;
  final String? actorUsername;
  final String? detail;
  final Map<String, dynamic> snapshot;

  const CollectionChangeEvent({
    required this.id,
    required this.action,
    required this.at,
    required this.category,
    required this.title,
    required this.imageUrl,
    required this.snapshot,
    this.actorUsername,
    this.detail,
  });

  factory CollectionChangeEvent.fromJson(Map<String, dynamic> json) {
    return CollectionChangeEvent(
      id: json['id']?.toString() ?? '',
      action: json['action']?.toString() ?? 'deleted',
      at: DateTime.tryParse(json['at']?.toString() ?? '') ?? DateTime.now(),
      category: CollectionCategory.fromDbValue(
        json['category']?.toString() ?? 'boardgame',
      ),
      title: json['title']?.toString() ?? 'Sans titre',
      imageUrl: json['image_url']?.toString(),
      actorUsername: json['actor_username']?.toString(),
      detail: json['detail']?.toString(),
      snapshot: Map<String, dynamic>.from(json['snapshot'] as Map? ?? {}),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'action': action,
        'at': at.toIso8601String(),
        'category': category.dbValue,
        'title': title,
        'image_url': imageUrl,
        if (actorUsername != null) 'actor_username': actorUsername,
        if (detail != null) 'detail': detail,
        'snapshot': snapshot,
      };
}

/// Historique **50 dernières** (pas de TTL).
///
/// Local (SharedPreferences) + miroir cloud `profiles.modifs_cache` pour que
/// GSM et PC voient les mêmes entrées (après `schema_modifs_sync.sql`).
class CollectionChangeHistoryService {
  CollectionChangeHistoryService._();
  static final instance = CollectionChangeHistoryService._();

  static const _keyPrefix = 'collection_change_history_v1_';
  static const _seenPrefix = 'collection_modifs_seen_v1_';
  static const _maxEntries = 50;

  String _storageKey(String userId, CollectionCategory category) =>
      '$_keyPrefix${userId}_${category.dbValue}';

  String _seenKey(String userId, CollectionCategory category) =>
      '$_seenPrefix${userId}_${category.dbValue}';

  Future<List<CollectionChangeEvent>> load({
    required CollectionCategory category,
  }) async {
    final userId = Supabase.instance.client.auth.currentUser?.id;
    if (userId == null) return const [];
    final prefs = await SharedPreferences.getInstance();
    final local = _decodeList(prefs.getString(_storageKey(userId, category)));
    final cloud = await _loadCloud(userId, category);
    final personal = _mergeEvents(local, cloud).take(_maxEntries).toList();
    final encoded = jsonEncode(personal.map((e) => e.toJson()).toList());
    final localRaw = prefs.getString(_storageKey(userId, category));
    if (personal.isNotEmpty && localRaw != encoded) {
      await prefs.setString(_storageKey(userId, category), encoded);
    }
    if (personal.isNotEmpty &&
        (cloud.length < personal.length ||
            (cloud.isNotEmpty &&
                personal.first.at.isAfter(cloud.first.at)))) {
      unawaited(_pushCloud(userId, category, personal));
    }
    final shared = await _loadSharedGroupModifs(category);
    // Affichage = perso + modifs des membres du groupe (même catégorie).
    return _mergeEvents(personal, shared).take(_maxEntries).toList();
  }

  Future<List<CollectionChangeEvent>> _loadSharedGroupModifs(
    CollectionCategory category,
  ) async {
    try {
      final rows = await Supabase.instance.client
          .from('shared_collection_modifs')
          .select()
          .eq('category', category.dbValue)
          .order('created_at', ascending: false)
          .limit(_maxEntries);
      return [
        for (final row in rows as List)
          CollectionChangeEvent(
            id: (row as Map)['id']?.toString() ??
                'shared_${row['created_at']}',
            action: row['action']?.toString() ?? 'location',
            at: DateTime.tryParse(row['created_at']?.toString() ?? '') ??
                DateTime.now(),
            category: category,
            title: row['title']?.toString() ?? 'Objet',
            imageUrl: row['image_url']?.toString(),
            actorUsername: row['actor_username']?.toString(),
            detail: row['detail']?.toString(),
            snapshot: Map<String, dynamic>.from(
              row['snapshot'] as Map? ?? {},
            ),
          ),
      ];
    } catch (_) {
      return const [];
    }
  }

  List<CollectionChangeEvent> _decodeList(String? raw) {
    if (raw == null || raw.isEmpty) return const [];
    try {
      return (jsonDecode(raw) as List)
          .whereType<Map>()
          .map(
            (e) => CollectionChangeEvent.fromJson(
              Map<String, dynamic>.from(e),
            ),
          )
          .toList()
        ..sort((a, b) => b.at.compareTo(a.at));
    } catch (_) {
      return const [];
    }
  }

  List<CollectionChangeEvent> _mergeEvents(
    List<CollectionChangeEvent> a,
    List<CollectionChangeEvent> b,
  ) {
    final byId = <String, CollectionChangeEvent>{};
    for (final e in [...a, ...b]) {
      final prev = byId[e.id];
      if (prev == null || e.at.isAfter(prev.at)) {
        byId[e.id] = e;
      }
    }
    final out = byId.values.toList()..sort((x, y) => y.at.compareTo(x.at));
    return out;
  }

  Future<List<CollectionChangeEvent>> _loadCloud(
    String userId,
    CollectionCategory category,
  ) async {
    try {
      final row = await Supabase.instance.client
          .from('profiles')
          .select('modifs_cache')
          .eq('id', userId)
          .maybeSingle();
      final cache = row?['modifs_cache'];
      if (cache is! Map) return const [];
      final raw = cache[category.dbValue];
      if (raw is! List) return const [];
      return raw
          .whereType<Map>()
          .map(
            (e) => CollectionChangeEvent.fromJson(
              Map<String, dynamic>.from(e),
            ),
          )
          .toList()
        ..sort((a, b) => b.at.compareTo(a.at));
    } catch (_) {
      return const [];
    }
  }

  Future<void> _pushCloud(
    String userId,
    CollectionCategory category,
    List<CollectionChangeEvent> events,
  ) async {
    try {
      final row = await Supabase.instance.client
          .from('profiles')
          .select('modifs_cache')
          .eq('id', userId)
          .maybeSingle();
      final prev = row?['modifs_cache'];
      final map = prev is Map
          ? Map<String, dynamic>.from(prev)
          : <String, dynamic>{};
      map[category.dbValue] =
          events.map((e) => e.toJson()).toList(growable: false);
      await Supabase.instance.client
          .from('profiles')
          .update({'modifs_cache': map})
          .eq('id', userId);
    } catch (_) {
      // Colonne absente tant que schema_modifs_sync.sql n'est pas appliqué.
    }
  }

  Future<bool> hasUnseen({required CollectionCategory category}) async {
    final userId = Supabase.instance.client.auth.currentUser?.id;
    if (userId == null) return false;
    final events = await load(category: category);
    if (events.isEmpty) return false;
    final prefs = await SharedPreferences.getInstance();
    final seenRaw = prefs.getString(_seenKey(userId, category));
    final seenAt = DateTime.tryParse(seenRaw ?? '') ??
        DateTime.fromMillisecondsSinceEpoch(0);
    return events.any((e) => e.at.isAfter(seenAt));
  }

  Future<void> markSeen({required CollectionCategory category}) async {
    final userId = Supabase.instance.client.auth.currentUser?.id;
    if (userId == null) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _seenKey(userId, category),
      DateTime.now().toIso8601String(),
    );
  }

  Future<void> recordDeleted(CollectionItem item) async {
    await _record(
      action: 'deleted',
      item: item,
      snapshot: _snapshotFromItem(item),
    );
  }

  Future<void> recordAdded(CollectionItem item) async {
    await _record(
      action: 'added',
      item: item,
      snapshot: {
        'id': item.id,
        'title': item.title,
        'category': item.category.dbValue,
        'image_url': item.imageUrl,
        'is_wishlist': item.isWishlist,
        if (item.isExpansion) 'is_expansion': true,
      },
      detail: item.isExpansion ? '🧩 Extension ajoutée' : null,
    );
  }

  /// Wishlist → Collection (ex. « Je l'ai ! »).
  Future<void> recordWishlistToCollection(CollectionItem item) async {
    await _record(
      action: 'wishlist_to_collection',
      item: item,
      detail: '🎉 Passé en collection',
      snapshot: {
        'id': item.id,
        'title': item.title,
        'category': item.category.dbValue,
        'image_url': item.imageUrl,
        'is_wishlist': false,
        'from_wishlist': true,
      },
    );
  }

  Future<void> recordLocationChange({
    required CollectionItem item,
    required String fromLabel,
    required String toLabel,
  }) async {
    if (fromLabel.trim() == toLabel.trim()) return;
    await _record(
      action: 'location',
      item: item,
      detail: '📍 Lieu modifié : $fromLabel → $toLabel',
      snapshot: {
        'id': item.id,
        'from': fromLabel,
        'to': toLabel,
        'is_wishlist': item.isWishlist,
        'from_location': fromLabel,
        'to_location': toLabel,
      },
    );
  }

  Future<void> recordLoan({
    required CollectionItem item,
    required String borrower,
  }) async {
    await _record(
      action: 'loaned',
      item: item,
      detail: 'Prêté à $borrower',
      snapshot: {'id': item.id, 'borrower': borrower},
    );
  }

  Future<void> recordReturn({required CollectionItem item}) async {
    await _record(
      action: 'returned',
      item: item,
      detail: 'Objet rendu',
      snapshot: {'id': item.id},
    );
  }

  Future<void> recordPlay({
    required CollectionItem item,
    required String detail,
    DateTime? at,
  }) async {
    await _record(
      action: 'play',
      item: item,
      detail: detail,
      snapshot: {
        'id': item.id,
        'is_wishlist': false,
        'play': true,
      },
      at: at,
    );
  }

  /// Si l'historique local est vide : reconstituer ajouts récents + parties
  /// depuis la collection (évite l'écran « Aucune modification » trompeur).
  Future<List<CollectionChangeEvent>> loadWithBackfill({
    required CollectionCategory category,
  }) async {
    final existing = await load(category: category);
    if (existing.isNotEmpty) return existing;
    final userId = Supabase.instance.client.auth.currentUser?.id;
    if (userId == null) return const [];
    try {
      final rows = await Supabase.instance.client
          .from('collection_items')
          .select(
            'id, title, image_url, category, is_wishlist, created_at, metadata',
          )
          .eq('added_by', userId)
          .eq('category', category.dbValue)
          .order('created_at', ascending: false)
          .limit(40);
      final synthesized = <CollectionChangeEvent>[];
      for (final row in rows as List) {
        final map = Map<String, dynamic>.from(row as Map);
        final item = CollectionItem.fromJson(map);
        final created = DateTime.tryParse(map['created_at']?.toString() ?? '') ??
            DateTime.now();
        synthesized.add(
          CollectionChangeEvent(
            id: 'backfill_add_${item.id}',
            action: 'added',
            at: created,
            category: category,
            title: item.title,
            imageUrl: item.imageUrl,
            snapshot: {
              'id': item.id,
              'is_wishlist': item.isWishlist,
            },
          ),
        );
        final plays = item.metadata?['boardgame_plays'];
        if (plays is List) {
          for (final p in plays) {
            if (p is! Map) continue;
            final date = DateTime.tryParse(p['date']?.toString() ?? '') ??
                created;
            final players = (p['players'] as List? ?? const [])
                .map((e) => e.toString())
                .where((e) => e.trim().isNotEmpty)
                .join(', ');
            synthesized.add(
              CollectionChangeEvent(
                id: 'backfill_play_${item.id}_${p['share_id'] ?? date}',
                action: 'play',
                at: date,
                category: category,
                title: item.title,
                imageUrl: item.imageUrl,
                detail: players.isEmpty
                    ? 'Partie enregistrée'
                    : 'Partie · $players',
                snapshot: {
                  'id': item.id,
                  'is_wishlist': false,
                  'play': true,
                },
              ),
            );
          }
        }
      }
      synthesized.sort((a, b) => b.at.compareTo(a.at));
      final kept = synthesized.take(_maxEntries).toList();
      if (kept.isNotEmpty) {
        await _save(userId, category, kept);
      }
      return kept;
    } catch (_) {
      return existing;
    }
  }

  Future<void> _record({
    required String action,
    required CollectionItem item,
    required Map<String, dynamic> snapshot,
    String? detail,
    DateTime? at,
  }) async {
    final userId = Supabase.instance.client.auth.currentUser?.id;
    if (userId == null) return;
    final events = await load(category: item.category);
    String? actor;
    try {
      final row = await Supabase.instance.client
          .from('profiles')
          .select('username')
          .eq('id', userId)
          .maybeSingle();
      actor = row?['username']?.toString();
    } catch (_) {}
    final entry = CollectionChangeEvent(
      id: '${DateTime.now().microsecondsSinceEpoch}_${item.id}',
      action: action,
      at: at ?? DateTime.now(),
      category: item.category,
      title: item.title,
      imageUrl: item.imageUrl,
      actorUsername: actor,
      detail: detail,
      snapshot: snapshot,
    );
    final next = [entry, ...events].take(_maxEntries).toList();
    await _save(userId, item.category, next);
    // Objet de groupe : fan-out historique + notifs aux autres membres.
    final gid = item.groupId?.trim();
    if (gid != null && gid.isNotEmpty) {
      unawaited(_fanOutGroupModif(entry: entry, groupId: gid, actorId: userId));
    }
  }

  Future<void> _fanOutGroupModif({
    required CollectionChangeEvent entry,
    required String groupId,
    required String actorId,
  }) async {
    try {
      await Supabase.instance.client.from('shared_collection_modifs').upsert({
        'id': entry.id,
        'group_id': groupId,
        'actor_id': actorId,
        'category': entry.category.dbValue,
        'action': entry.action,
        'title': entry.title,
        'image_url': entry.imageUrl,
        'detail': entry.detail,
        'actor_username': entry.actorUsername,
        'snapshot': entry.snapshot,
        'created_at': entry.at.toUtc().toIso8601String(),
      });
    } catch (_) {
      // Table absente tant que le SQL n'est pas joué.
      return;
    }
    try {
      final members = await Supabase.instance.client
          .from('group_members')
          .select('profile_id')
          .eq('group_id', groupId);
      final detail = entry.detail ?? _actionLabel(entry.action);
      final actorName = entry.actorUsername ?? 'Quelqu\'un';
      String? groupName;
      try {
        final g = await Supabase.instance.client
            .from('groups')
            .select('name')
            .eq('id', groupId)
            .maybeSingle();
        groupName = g?['name']?.toString();
      } catch (_) {}
      for (final row in members as List) {
        final pid = (row as Map)['profile_id']?.toString();
        if (pid == null || pid.isEmpty || pid == actorId) continue;
        try {
          await Supabase.instance.client.rpc(
            'notify_group_item_changed',
            params: {
              'p_recipient_id': pid,
              'p_group_id': groupId,
              'p_actor_id': actorId,
              'p_actor_name': actorName,
              'p_action': entry.action,
              'p_item_title': entry.title,
              'p_item_id':
                  (entry.snapshot['id'] ?? entry.snapshot['_previous_id'])
                      ?.toString(),
              'p_category': entry.category.dbValue,
              'p_detail': detail,
              'p_group_name': groupName,
            },
          );
        } catch (_) {}
      }
    } catch (_) {}
  }

  String _actionLabel(String action) => switch (action) {
        'added' => 'ajout',
        'deleted' => 'suppression',
        'location' => 'changement de lieu',
        'loaned' => 'prêt',
        'returned' => 'retour de prêt',
        'play' => 'partie',
        _ => 'modification',
      };

  Future<void> _save(
    String userId,
    CollectionCategory category,
    List<CollectionChangeEvent> events,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _storageKey(userId, category),
      jsonEncode(events.map((e) => e.toJson()).toList()),
    );
    unawaited(_pushCloud(userId, category, events));
  }

  Map<String, dynamic> _snapshotFromItem(CollectionItem item) {
    final userId = Supabase.instance.client.auth.currentUser?.id;
    final payload = buildCollectionItemInsertPayload(
      item: item,
      addedBy: userId ?? item.addedBy ?? '',
      isWishlist: item.isWishlist,
      defaultUserId: userId ?? '',
    );
    payload['_previous_id'] = item.id;
    return payload;
  }

  Future<CollectionItem?> restoreDeleted(CollectionChangeEvent event) async {
    if (event.action != 'deleted') return null;
    final userId = Supabase.instance.client.auth.currentUser?.id;
    if (userId == null) return null;

    final payload = Map<String, dynamic>.from(event.snapshot)
      ..remove('_previous_id')
      ..remove('id');
    payload['added_by'] = userId;

    final inserted = await Supabase.instance.client
        .from('collection_items')
        .insert(payload)
        .select()
        .single();

    final restored = CollectionItem.fromJson(inserted);
    await recordAdded(restored);

    final events = await load(category: event.category);
    final kept = events.where((e) => e.id != event.id).toList();
    await _save(userId, event.category, kept);
    return restored;
  }
}
