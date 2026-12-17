import 'dart:typed_data';

import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/collection_group.dart';
import '../utils/collection_item_scope.dart';
import '../utils/supabase_embeds.dart';
import 'profile_service.dart';
import 'supabase_read_cache.dart';

class GroupService {
  final _client = Supabase.instance.client;
  final _picker = ImagePicker();

  String? get _userId => _client.auth.currentUser?.id;

  Future<List<CollectionGroup>> fetchMyGroups({bool force = false}) async {
    final userId = _userId;
    if (userId == null) return [];

    return SupabaseReadCache.getOrFetch<List<CollectionGroup>>(
      key: 'my_groups:$userId',
      force: force,
      loader: () async {
        final ids = await CollectionItemScope.myGroupIds(userId);
        if (ids.isEmpty) return <CollectionGroup>[];
        final groups = await _client
            .from('groups')
            .select()
            .inFilter('id', ids)
            .order('name');
        return (groups as List)
            .map((g) => CollectionGroup.fromJson(Map<String, dynamic>.from(g)))
            .toList();
      },
    );
  }

  /// Nombre de jeux de société uniques par groupe (table `collection_item_groups`).
  Future<Map<String, int>> fetchGroupActivityCounts() async {
    final userId = _userId;
    if (userId == null) return {};
    try {
      final ids = await CollectionItemScope.myGroupIds(userId);
      if (ids.isEmpty) return {};

      final rows = await _client
          .from('collection_item_groups')
          .select('group_id, item_id, collection_items(category, is_wishlist)')
          .inFilter('group_id', ids);

      final seen = <String, Set<String>>{};
      for (final row in rows as List) {
        final map = Map<String, dynamic>.from(row as Map);
        final gid = map['group_id'] as String?;
        final iid = map['item_id'] as String?;
        if (gid == null || iid == null) continue;
        final item = map['collection_items'];
        if (item is Map) {
          if (item['is_wishlist'] == true) continue;
          if (item['category'] != 'boardgame') continue;
        }
        seen.putIfAbsent(gid, () => {}).add(iid);
      }

      return {for (final e in seen.entries) e.key: e.value.length};
    } catch (_) {
      return {};
    }
  }

  Future<CollectionGroup> fetchGroup(String groupId) async {
    final row =
        await _client.from('groups').select().eq('id', groupId).single();
    return CollectionGroup.fromJson(Map<String, dynamic>.from(row));
  }

  bool canEdit(CollectionGroup group) => group.createdBy == _userId;

  Future<CollectionGroup> createGroup(String name) async {
    final userId = _userId!;
    await ProfileService().ensureCurrentUserProfile();

    final trimmed = name.trim();
    if (trimmed.isEmpty) throw ArgumentError('Nom de groupe requis');

    final row = await _client
        .from('groups')
        .insert({
          'name': trimmed,
          'created_by': userId,
          'icon_key': 'groups',
          'accent_color': '#455A64',
        })
        .select()
        .single();
    final group = CollectionGroup.fromJson(Map<String, dynamic>.from(row));

    try {
      await _client.from('group_members').insert({
        'group_id': group.id,
        'profile_id': userId,
      });
    } catch (e) {
      try {
        await _client.from('groups').delete().eq('id', group.id);
      } catch (_) {}
      rethrow;
    }

    return group;
  }

  Future<CollectionGroup> updateGroup(CollectionGroup group) async {
    if (!canEdit(group)) {
      throw Exception('Seul le créateur du groupe peut le modifier');
    }

    final row = await _client
        .from('groups')
        .update(group.toUpdateJson())
        .eq('id', group.id)
        .select()
        .single();

    return CollectionGroup.fromJson(Map<String, dynamic>.from(row));
  }

  Future<String> pickAndUploadGroupAvatar(String groupId) async {
    if (_userId == null) throw Exception('Non connecté');

    final group = await fetchGroup(groupId);
    if (!canEdit(group)) {
      throw Exception('Seul le créateur peut changer la photo');
    }

    final picked = await _picker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 512,
      maxHeight: 512,
      imageQuality: 85,
    );
    if (picked == null) throw Exception('Aucune image sélectionnée');

    return uploadGroupAvatarBytes(groupId, await picked.readAsBytes());
  }

  Future<String> uploadGroupAvatarBytes(String groupId, Uint8List bytes) async {
    final group = await fetchGroup(groupId);
    if (!canEdit(group)) {
      throw Exception('Seul le créateur peut changer la photo');
    }

    final path = '$groupId/avatar.jpg';
    await _client.storage.from('group-avatars').uploadBinary(
          path,
          bytes,
          fileOptions: const FileOptions(
            upsert: true,
            contentType: 'image/jpeg',
          ),
        );

    final publicUrl =
        _client.storage.from('group-avatars').getPublicUrl(path);
    return '$publicUrl?v=${DateTime.now().millisecondsSinceEpoch}';
  }

  Future<void> removeGroupAvatar(String groupId) async {
    final group = await fetchGroup(groupId);
    if (!canEdit(group)) {
      throw Exception('Seul le créateur peut supprimer la photo');
    }

    try {
      await _client.storage.from('group-avatars').remove(['$groupId/avatar.jpg']);
    } catch (_) {}

    await _client
        .from('groups')
        .update({'avatar_url': null})
        .eq('id', groupId);
  }

  Future<void> addMember(String groupId, String profileId) async {
    _membersCache.remove(groupId);
    await _client.from('group_members').insert({
      'group_id': groupId,
      'profile_id': profileId,
    });
  }

  static const _membersTtl = Duration(minutes: 10);
  static final Map<String, ({DateTime at, List<Map<String, dynamic>> rows})>
      _membersCache = {};

  Future<List<Map<String, dynamic>>> fetchMembers(String groupId) async {
    final hit = _membersCache[groupId];
    if (hit != null && DateTime.now().difference(hit.at) < _membersTtl) {
      return [
        for (final row in hit.rows) Map<String, dynamic>.from(row),
      ];
    }
    final parsed =
        await SupabaseReadCache.getOrFetch<List<Map<String, dynamic>>>(
      key: 'group_members:list:$groupId',
      ttl: _membersTtl,
      loader: () async {
        final rows = await _client
            .from('group_members')
            .select(
              'profile_id, ${SupabaseEmbeds.groupMemberProfile}',
            )
            .eq('group_id', groupId);
        return List<Map<String, dynamic>>.from(rows);
      },
    );
    _membersCache[groupId] = (at: DateTime.now(), rows: parsed);
    return [
      for (final row in parsed) Map<String, dynamic>.from(row),
    ];
  }

  Future<void> removeMember(String groupId, String profileId) async {
    final userId = _userId;
    if (userId == null) throw Exception('Non connecté');

    final group = await fetchGroup(groupId);
    final isSelf = profileId == userId;
    if (!isSelf && !canEdit(group)) {
      throw Exception('Seul le créateur peut retirer un membre');
    }

    await _client
        .from('group_members')
        .delete()
        .eq('group_id', groupId)
        .eq('profile_id', profileId);
  }

  /// Retire un objet du groupe (RPC) — offres aux autres membres.
  Future<Map<String, dynamic>> removeItemFromGroup({
    required String itemId,
    required bool keepForCaller,
  }) async {
    final raw = await _client.rpc(
      'remove_item_from_group',
      params: {
        'p_item_id': itemId,
        'p_keep_for_caller': keepForCaller,
      },
    );
    return Map<String, dynamic>.from(raw as Map? ?? const {});
  }

  /// Quitte le groupe : `keep_mine` | `copy_all` | `leave_none`.
  Future<Map<String, dynamic>> leaveGroup({
    required String groupId,
    required String mode,
  }) async {
    final raw = await _client.rpc(
      'leave_group',
      params: {
        'p_group_id': groupId,
        'p_mode': mode,
      },
    );
    _membersCache.remove(groupId);
    SupabaseReadCache.invalidate('group_members:');
    return Map<String, dynamic>.from(raw as Map? ?? const {});
  }

  /// Supprime le groupe (cascade membres ; objets : group_id → null en base).
  Future<void> deleteGroup(String groupId) async {
    final group = await fetchGroup(groupId);
    if (!canEdit(group)) {
      throw Exception('Seul le créateur peut supprimer ce groupe');
    }
    await _client.from('groups').delete().eq('id', groupId);
  }
}
