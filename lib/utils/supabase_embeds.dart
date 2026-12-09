/// Sélecteurs PostgREST qualifiés (évite PGRST201 après `collection_item_groups`).
abstract final class SupabaseEmbeds {
  static const groupsName = 'groups!collection_items_group_id_fkey(name)';

  static const locationsLabel = 'locations(label)';

  static const addedByProfile =
      'profiles!collection_items_added_by_fkey(username, avatar_url)';

  static const addedByProfileUsername =
      'profiles!collection_items_added_by_fkey(username)';

  static const locationHolderProfile =
      'profiles!collection_items_location_user_id_fkey(username)';

  static const loanedToProfile =
      'profiles!collection_items_loaned_to_id_fkey(username)';

  /// Colonnes hub (pas de `*`) — listes, inventaire, prêts, marketplace.
  static const collectionItemColumns =
      'id, title, quantity, category, subcategory, is_wishlist, is_sold, '
      'is_for_sale, is_read, is_expansion, parent_game_id, added_by, group_id, '
      'location_id, location_user_id, loaned_to_id, loaned_to_name, loaned_at, '
      'image_url, metadata, games_played, purchase_price, min_players, '
      'max_players, playing_time, rating, review, condition, personal_rules, '
      'series_id, volume_id, created_at';

  /// Objet + localisation + groupe principal + détenteur (listes / grilles).
  static const collectionItemList =
      '$collectionItemColumns, $locationsLabel, $groupsName, '
      'location_holder:$locationHolderProfile, '
      'added_by_profile:$addedByProfileUsername, '
      'loaned_to:$loanedToProfile';

  /// Objet + localisation + groupe principal.
  static const collectionItem =
      '$collectionItemColumns, $locationsLabel, $groupsName, '
      'added_by_profile:$addedByProfileUsername';

  /// Fiche détail complète (une ligne : `*` OK).
  static const collectionItemDetail =
      '*, $locationsLabel, $groupsName, '
      'location_holder:$locationHolderProfile, '
      'loaned_to:$loanedToProfile, '
      'added_by_profile:$addedByProfileUsername, '
      'collection_item_tags(item_tags(id, label, color))';

  /// Prêts actifs.
  static const collectionItemWithLoan =
      '$collectionItemColumns, $locationsLabel, $groupsName, '
      'loaned_to:$loanedToProfile';

  static const groupWantedAuthorProfile =
      'profiles!group_wanted_posts_author_id_fkey(username)';

  static const groupRuleAuthorProfile =
      'profiles!group_rule_entries_author_id_fkey(username)';

  static const groupMemberProfile =
      'profiles!group_members_profile_id_fkey(username, avatar_url, accent_color)';

  static const quickLogItem =
      'collection_items!user_quick_logs_item_id_fkey(title, image_url, category)';
}
