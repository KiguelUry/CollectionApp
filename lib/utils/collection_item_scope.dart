import 'package:supabase_flutter/supabase_flutter.dart';

import '../services/supabase_read_cache.dart';

/// Filtres pour n'afficher que la collection personnelle de l'utilisateur connecté.
class CollectionItemScope {
  CollectionItemScope._();

  static String? get currentUserId {
    try {
      // Tests / splash avant Supabase.initialize → pas d'utilisateur.
      return Supabase.instance.client.auth.currentUser?.id;
    } catch (_) {
      return null;
    }
  }

  /// Filtre PostgREST : objets perso (hors groupes) du compte connecté.
  static String personalOrFilter(String userId) =>
      'added_by.eq.$userId,location_user_id.eq.$userId';

  /// Applique le périmètre perso sur une requête `collection_items`.
  static PostgrestFilterBuilder personal(
    PostgrestFilterBuilder query, {
    required String userId,
  }) {
    return query
        .filter('group_id', 'is', null)
        .or(personalOrFilter(userId));
  }

  /// Tous les objets du compte (perso + partagés en groupe), sans double filtre group_id.
  static PostgrestFilterBuilder ownedByUser(
    PostgrestFilterBuilder query, {
    required String userId,
  }) {
    return query.or(personalOrFilter(userId));
  }

  /// Identifiants des groupes dont l'utilisateur est membre (TTL 10 min).
  static Future<List<String>> myGroupIds(String userId) {
    return SupabaseReadCache.getOrFetch<List<String>>(
      key: 'group_members:$userId',
      loader: () async {
        final rows = await Supabase.instance.client
            .from('group_members')
            .select('group_id')
            .eq('profile_id', userId);
        return (rows as List).map((r) => r['group_id'] as String).toList();
      },
    );
  }
}
