import 'package:supabase_flutter/supabase_flutter.dart';

/// Forum en ligne (`supabase/schema_community_forum.sql`). Chaque appel échoue
/// sans bruit (hors ligne, hors compte, tables absentes) : l'appelant garde
/// alors sa copie locale.
class CommunityRemote {
  CommunityRemote._();

  static const _columns =
      'id, kind, game_key, game_title, title, language, '
      'payload, author_id, author_name, created_at, '
      'community_post_likes(user_id)';

  static final _uuid = RegExp(
    r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
    caseSensitive: false,
  );

  /// Une publication en ligne ; les autres identifiants sont locaux.
  static bool isShared(String id) => _uuid.hasMatch(id);

  static SupabaseClient? get _client {
    try {
      final client = Supabase.instance.client;
      return client.auth.currentUser == null ? null : client;
    } catch (_) {
      return null;
    }
  }

  static Future<T?> _try<T>(
    Future<T> Function(SupabaseClient client, String uid) run,
  ) async {
    final client = _client;
    if (client == null) return null;
    try {
      return await run(
        client,
        client.auth.currentUser!.id,
      ).timeout(const Duration(seconds: 8));
    } catch (_) {
      return null;
    }
  }

  static Future<List<Map<String, dynamic>>?> fetch(
    String kind, {
    String? gameKey,
  }) => _try((client, _) async {
    var query = client
        .from('community_posts')
        .select(_columns)
        .eq('kind', kind);
    if (gameKey != null) query = query.eq('game_key', gameKey);
    return query.order('created_at', ascending: false).limit(200);
  });

  static Future<Map<String, dynamic>?> publish({
    required String kind,
    required String gameKey,
    required String gameTitle,
    required String title,
    required Map<String, dynamic> payload,
    String language = 'fr',
  }) => _try(
    (client, _) => client
        .from('community_posts')
        .insert({
          'kind': kind,
          'game_key': gameKey,
          'game_title': gameTitle,
          'title': title,
          'language': language,
          'payload': payload,
        })
        .select(_columns)
        .single(),
  );

  static Future<bool> delete(String id) async =>
      await _try((client, _) async {
        final rows = await client
            .from('community_posts')
            .delete()
            .eq('id', id)
            .select('id');
        return rows.isNotEmpty;
      }) ??
      false;

  static Future<void> toggleLike(String postId) =>
      _try<bool>((client, uid) async {
        final removed = await client
            .from('community_post_likes')
            .delete()
            .eq('post_id', postId)
            .eq('user_id', uid)
            .select('post_id');
        if (removed.isEmpty) {
          await client.from('community_post_likes').insert({'post_id': postId});
        }
        return true;
      });

  static Future<void> setPin(String itemId, String postId, bool pinned) =>
      _try<bool>((client, uid) async {
        if (pinned) {
          await client.from('community_pins').upsert({
            'user_id': uid,
            'item_id': itemId,
            'post_id': postId,
          }, ignoreDuplicates: true);
        } else {
          await client
              .from('community_pins')
              .delete()
              .eq('item_id', itemId)
              .eq('post_id', postId);
        }
        return true;
      });

  /// Publications épinglées sur la fiche d'un jeu.
  static Future<List<Map<String, dynamic>>?> pinned(String itemId) =>
      _try((client, _) async {
        final rows = await client
            .from('community_pins')
            .select('community_posts($_columns)')
            .eq('item_id', itemId);
        return [
          for (final row in rows)
            if (row['community_posts'] is Map)
              Map<String, dynamic>.from(row['community_posts'] as Map),
        ];
      });

  static Set<String> likers(Map<String, dynamic> row) => {
    for (final like in row['community_post_likes'] as List? ?? [])
      '${(like as Map)['user_id']}',
  };
}
