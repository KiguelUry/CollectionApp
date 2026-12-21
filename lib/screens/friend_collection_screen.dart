import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/boardgame_play_session.dart';
import '../models/boardgame_shelf_config.dart';
import '../models/collection_category.dart';
import '../models/collection_item.dart';
import '../models/user_profile.dart';
import '../services/boardgame_shelf_sync_service.dart';
import '../services/friend_service.dart';
import '../services/global_play_history_service.dart';
import '../services/player_alias_service.dart';
import '../services/profile_cache_service.dart';
import '../services/profile_service.dart';
import 'global_play_history_screen.dart';
import '../utils/collection_grid_grouper.dart';
import '../utils/collection_grid_layout.dart';
import '../navigation/app_navigation.dart';
import '../navigation/app_route_observer.dart';
import '../services/pantheon_memory.dart';
import '../utils/copy_friend_item.dart';
import '../utils/friend_item_overlap.dart';
import '../utils/active_categories.dart';
import '../utils/hub_home_sections.dart';
import '../utils/hub_owned_count.dart';
import '../utils/item_search.dart';
import '../utils/pantheon_ranking.dart';
import '../widgets/boardgame_shelf_showcase.dart';
import '../widgets/collection_cover_image.dart';
import '../widgets/collection_item_tile.dart';
import '../widgets/centered_content_container.dart';
import '../widgets/profile/own_profile_panel.dart';
import '../widgets/profile/own_profile_showcase_card.dart';
import '../widgets/profile/pantheon_bento.dart';
import '../widgets/profile_avatar.dart';
import 'boardgame/boardgame_collection_screen.dart';
import 'item_detail_screen.dart';

/// Filtre rapide de la collection / wishlist d'un ami.
enum FriendQuickFilter {
  all,
  /// Collection : tu le possèdes aussi. Wishlist : vous l’avez tous les deux en wish.
  common,
  /// Il l’a (ou le wish) et toi non.
  discover,
  /// Wishlist ami : tu le possèdes déjà (prêt / cadeau possible).
  youOwn,
  /// Collection ami : tu l’as en wishlist (candidat prêt / cadeau).
  onYourWishlist,
  groups,
}

/// Profil et collection d'un ami (lecture seule), ou mon propre profil.
class FriendCollectionScreen extends StatefulWidget {
  final String profileId;
  final String username;
  final String? avatarUrl;
  final String? accentColor;
  final bool shareCollections;
  final bool collectionView;
  /// Ouvre directement l'onglet Wishlist (vue collection).
  final bool initialWishlist;
  /// Filtre rapide initial (ex. « Il a · toi pas »).
  final FriendQuickFilter initialQuickFilter;
  /// Ouvre la collection déjà filtrée sur une catégorie (ex. Livres).
  final CollectionCategory? initialCategory;

  const FriendCollectionScreen({
    super.key,
    required this.profileId,
    required this.username,
    this.avatarUrl,
    this.accentColor,
    this.collectionView = false,
    this.initialWishlist = false,
    this.initialQuickFilter = FriendQuickFilter.all,
    this.initialCategory,
    required this.shareCollections,
  });

  @override
  State<FriendCollectionScreen> createState() => _FriendCollectionScreenState();
}

class _FriendCollectionScreenState extends State<FriendCollectionScreen>
    with RouteAware {
  static const _darkBg = Color(0xFF14161B);

  final _friendService = FriendService();
  final _search = TextEditingController();
  List<CollectionItem> _collectionItems = [];
  List<CollectionItem> _groupItems = [];
  List<CollectionItem> _wishlistItems = [];
  Set<String> _commonGroupIds = {};
  bool? _wishlistShared;
  bool _loading = true;
  String? _error;
  /// null = toutes les catégories (vue d’arrivée).
  CollectionCategory? _selectedCategory;
  FriendOverlapIndex _overlap = FriendOverlapIndex.empty;
  late FriendQuickFilter _quick = widget.initialQuickFilter;
  late bool _showWishlist = widget.initialWishlist;
  List<String> _pantheonIds = [];
  int _pantheonCap = 10;
  bool _pantheonConfigured = false;
  BoardgameShelfConfig? _shelfConfig;
  bool _mine = false;
  String? _bio;
  int? _playsTogether;
  int? _playsTotal;
  bool _friendSharePlays = true;
  Set<CollectionCategory> _activeCategories = CollectionCategory.defaultActive;

  @override
  void initState() {
    super.initState();
    _mine = Supabase.instance.client.auth.currentUser?.id == widget.profileId;
    _selectedCategory = widget.initialCategory;
    final cached = _ProfileSessionCache.of(widget.profileId);
    if (cached != null) {
      _collectionItems = cached.collection;
      _groupItems = cached.groups;
      _wishlistItems = cached.wishlist;
      _wishlistShared = cached.wishlistShared;
      _commonGroupIds = cached.commonGroupIds;
      _pantheonIds = List<String>.from(cached.pantheonIds);
      _pantheonConfigured = cached.pantheonIds.isNotEmpty;
      _activeCategories = cached.active;
      _bio = cached.bio;
      _loading = false;
    }
    final memory = PantheonMemory.instance.idsFor(widget.profileId);
    if (memory != null) {
      _pantheonIds = memory;
      _pantheonConfigured = memory.isNotEmpty;
      if (cached == null) {
        _loading = _collectionItems.isEmpty && _pantheonIds.isEmpty;
      }
    }
    PantheonMemory.instance.addListener(_onPantheonMemory);
    _search.addListener(() => setState(() {}));
    _load();
  }

  PageRoute<dynamic>? _subscribedRoute;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (route is PageRoute && !identical(route, _subscribedRoute)) {
      if (_subscribedRoute != null) {
        appRouteObserver.unsubscribe(this);
      }
      _subscribedRoute = route;
      appRouteObserver.subscribe(this, route);
    }
  }

  @override
  void dispose() {
    appRouteObserver.unsubscribe(this);
    _subscribedRoute = null;
    PantheonMemory.instance.removeListener(_onPantheonMemory);
    _search.dispose();
    super.dispose();
  }

  @override
  void didPopNext() {
    final memory = PantheonMemory.instance.idsFor(widget.profileId);
    if (memory != null && mounted) {
      setState(() {
        _pantheonIds = memory;
        _pantheonConfigured = memory.isNotEmpty;
      });
    }
    _load(silent: true);
  }

  void _onPantheonMemory() {
    final memory = PantheonMemory.instance.idsFor(widget.profileId);
    if (memory == null || !mounted) return;
    setState(() {
      _pantheonIds = memory;
      _pantheonConfigured = memory.isNotEmpty;
    });
  }

  Future<void> _load({bool silent = false}) async {
    final keepShown =
        silent || _collectionItems.isNotEmpty || _pantheonIds.isNotEmpty;
    if (!keepShown) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }

    if (!widget.shareCollections && !_mine) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error =
              'Collections non partagées. Active « Collections partagées » '
              'dans le menu de cet ami.';
        });
      }
      return;
    }

    try {
      final results = await Future.wait([
        _friendService.fetchFriendCollectionItems(widget.profileId),
        _friendService.fetchItemsInCommonGroups(widget.profileId),
        _friendService.commonGroupIds(widget.profileId),
        _friendService.canViewFriendWishlist(widget.profileId),
        ActiveCategories.load(),
        if (!_mine)
          ProfileService().fetchProfile(widget.profileId)
        else
          Future<UserProfile?>.value(null),
      ]);
      // Filet de sécurité : jamais mes objets dans la vue d'un autre profil.
      final friendId = widget.profileId;
      _collectionItems = (results[0] as List<CollectionItem>)
          .where((i) => _mine || i.addedBy == friendId)
          .toList();
      _groupItems = results[1] as List<CollectionItem>;
      _commonGroupIds = results[2] as Set<String>;
      _wishlistShared = results[3] as bool;
      _activeCategories = results[4] as Set<CollectionCategory>;
      if (!_mine) {
        final profile = results[5] as UserProfile?;
        _bio = profile?.bio;
        _friendSharePlays = profile?.sharePlays ?? true;
      }
      _wishlistItems = _wishlistShared == true
          ? (await _friendService.fetchFriendWishlistItems(friendId))
              .where((i) => _mine || i.addedBy == friendId)
              .toList()
          : [];
      final overlapFuture = _mine
          ? Future.value(FriendOverlapIndex.empty)
          : buildFriendOverlapIndex([
              ..._collectionItems,
              ..._groupItems,
              ..._wishlistItems,
            ]);
      await Future.wait([
        overlapFuture.then((v) => _overlap = v),
        _loadPantheon(),
        _loadShelfConfig(),
        if (!_mine)
          _countPlaysTogether().then((v) {
            _playsTogether = v;
            _playsTotal =
                _friendSharePlays ? _countFriendPlaysTotal() : null;
          }),
      ]);
      _error = null;
    } catch (e) {
      if (!keepShown) {
        _collectionItems = [];
        _wishlistItems = [];
        _overlap = FriendOverlapIndex.empty;
        _error = e.toString();
      }
    }

    if (mounted) {
      if (_error == null) {
        _ProfileSessionCache.save(
          widget.profileId,
          _ProfileSessionCache(
            collection: List.of(_collectionItems),
            groups: List.of(_groupItems),
            wishlist: List.of(_wishlistItems),
            wishlistShared: _wishlistShared,
            commonGroupIds: Set.of(_commonGroupIds),
            pantheonIds: List.of(_pantheonIds),
            active: Set.of(_activeCategories),
            bio: _bio,
          ),
        );
      }
      setState(() => _loading = false);
    }
  }

  /// Pseudos « moi » (identité isMe + username) — jamais confondus avec un ami.
  Future<Set<String>> _myPlayNames() async {
    await PlayerAliasService.instance.ensureLoaded();
    final names = <String>{};
    final me = PlayerAliasService.instance.meIdentity;
    if (me != null) {
      for (final n in me.names) {
        final t = n.trim().toLowerCase();
        if (t.isNotEmpty) names.add(t);
      }
      final d = me.displayName.trim().toLowerCase();
      if (d.isNotEmpty) names.add(d);
    }
    final user =
        ProfileCacheService.instance.profile?.username.trim().toLowerCase();
    if (user != null && user.isNotEmpty) names.add(user);
    return names;
  }

  /// Pseudos de cet ami : lien identité → profileId, sinon username
  /// (sauf si ce username est déjà « moi » — cas Kiki).
  Future<Set<String>> _friendPlayNames(Set<String> meNames) async {
    await PlayerAliasService.instance.ensureLoaded();
    final names = <String>{};
    for (final id in PlayerAliasService.instance.identities) {
      if (id.isMe) continue;
      if (id.friendProfileId != widget.profileId) continue;
      for (final n in id.names) {
        final t = n.trim().toLowerCase();
        if (t.isNotEmpty) names.add(t);
      }
      final d = id.displayName.trim().toLowerCase();
      if (d.isNotEmpty) names.add(d);
      final fu = id.friendUsername?.trim().toLowerCase();
      if (fu != null && fu.isNotEmpty) names.add(fu);
    }
    final friendUser = widget.username.trim().toLowerCase();
    if (friendUser.isNotEmpty && !meNames.contains(friendUser)) {
      names.add(friendUser);
    }
    names.removeAll(meNames);
    return names;
  }

  /// Parties où vous apparaissez tous les deux (mon historique + le sien).
  Future<int> _countPlaysTogether() async {
    final meNames = await _myPlayNames();
    final friendNames = await _friendPlayNames(meNames);
    if (friendNames.isEmpty && meNames.isEmpty) return 0;
    final keys = <String>{};
    void scan(Iterable<CollectionItem> items, Set<String> lookingFor) {
      if (lookingFor.isEmpty) return;
      for (final item in items) {
        final plays = item.metadata?['boardgame_plays'];
        if (plays is! List) continue;
        for (final p in plays) {
          if (p is! Map) continue;
          final players = {
            for (final n in (p['players'] as List? ?? const []))
              n.toString().trim().toLowerCase(),
          }..removeWhere((e) => e.isEmpty);
          if (!players.any(lookingFor.contains)) continue;
          final game = item.metadata?['bgg_id']?.toString() ??
              item.title.trim().toLowerCase();
          final date = p['date']?.toString() ?? '';
          final day = date.length >= 10 ? date.substring(0, 10) : date;
          keys.add(p['share_id']?.toString() ?? '$game|$day');
        }
      }
    }

    // Mes parties où l'ami apparaît (via identité liée, pas mon pseudo).
    scan(await myOverlapItems(), friendNames);
    // Parties de l'ami où j'apparais.
    scan([..._collectionItems, ..._groupItems], meNames);
    return keys.length;
  }

  int _countFriendPlaysTotal() {
    var n = 0;
    for (final item in [..._collectionItems, ..._groupItems]) {
      final plays = item.metadata?['boardgame_plays'];
      if (plays is List) n += plays.length;
    }
    return n;
  }

  Future<void> _openPlaysTogether({bool commonOnly = true}) async {
    if (!commonOnly && !_friendSharePlays) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${widget.username} ne partage que les parties en commun',
          ),
        ),
      );
      return;
    }
    if (!commonOnly) {
      // Parties de l'ami (pas les miennes) depuis ses boardgame_plays.
      final entries = <GlobalPlayHistoryEntry>[];
      for (final item in [..._collectionItems, ..._groupItems]) {
        if (item.category != CollectionCategory.boardgame) continue;
        final sessions = parseBoardgamePlays(item.metadata);
        for (var i = 0; i < sessions.length; i++) {
          entries.add(
            GlobalPlayHistoryEntry(
              itemId: item.id,
              title: item.title,
              imageUrl: item.imageUrl,
              bggId: item.metadata?['bgg_id']?.toString(),
              session: sessions[i],
              sessionIndex: i,
            ),
          );
        }
      }
      entries.sort(
        (a, b) => compareBoardgamePlaySessions(
          a.session,
          a.sessionIndex,
          b.session,
          b.sessionIndex,
        ),
      );
      if (!mounted) return;
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => GlobalPlayHistoryScreen(
            filterTitle: 'Parties · ${widget.username}',
            initialEntries: entries,
            readOnly: true,
          ),
        ),
      );
      return;
    }
    final meNames = await _myPlayNames();
    final friendNames = await _friendPlayNames(meNames);
    if (!mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => GlobalPlayHistoryScreen(
          playerNameFilter: friendNames.toList(),
          filterTitle: 'Avec ${widget.username}',
          startShowAllPlays: false,
        ),
      ),
    );
  }

  /// Collection de l'ami + groupes communs (dédoublonnés par id).
  /// Réservé à la vue "moi" / filtre Groupes — jamais pour stats/Panthéon ami.
  List<CollectionItem> _sharedItems() {
    final byId = <String, CollectionItem>{};
    for (final item in [..._collectionItems, ..._groupItems]) {
      byId[item.id] = item;
    }
    return byId.values.toList();
  }

  /// Objets qui représentent l'identité collection du profil affiché.
  /// Chez un ami : uniquement ses `added_by` (pas les copies du foyer).
  List<CollectionItem> _identityItems() =>
      _mine ? _sharedItems() : _collectionItems;

  List<CollectionItem> _baseItems() {
    if (_showWishlist) return _wishlistItems;
    if (_quick == FriendQuickFilter.groups) return _groupItems;
    return _collectionItems;
  }

  bool _passesQuick(CollectionItem item, FriendQuickFilter f) {
    final kind = _overlap.kindFor(item);
    switch (f) {
      case FriendQuickFilter.all:
      case FriendQuickFilter.groups:
        return true;
      case FriendQuickFilter.common:
        if (_showWishlist) return kind == FriendOverlapKind.inWishlist;
        return kind == FriendOverlapKind.inCollection;
      case FriendQuickFilter.discover:
        return kind == FriendOverlapKind.none;
      case FriendQuickFilter.youOwn:
        return kind == FriendOverlapKind.inCollection;
      case FriendQuickFilter.onYourWishlist:
        return kind == FriendOverlapKind.inWishlist;
    }
  }

  List<CollectionItem> _visibleFor(
    CollectionCategory? category, {
    FriendQuickFilter? quick,
  }) {
    final f = quick ?? _quick;
    final base = (!_showWishlist && f == FriendQuickFilter.groups)
        ? _groupItems
        : _baseItems();
    final q = _search.text;
    return base
        .where(
          (i) =>
              (category == null || i.category == category) &&
              _passesQuick(i, f) &&
              itemMatchesSearch(i, q),
        )
        .toList();
  }

  int _countFor(CollectionCategory? category) => _visibleFor(category)
      .where((i) => !i.isExpansion)
      .length;

  int _quickCount(FriendQuickFilter f) => _visibleFor(
        _selectedCategory,
        quick: f,
      ).where((i) => !i.isExpansion).length;

  List<CollectionItem> _pantheonItems() {
    if (!_pantheonConfigured) return const [];
    final games = _identityItems()
        .where(
          (i) =>
              !i.isWishlist &&
              _activeCategories.contains(i.category) &&
              i.category != CollectionCategory.custom,
        )
        .toList();
    final byId = {for (final g in games) g.id: g};
    final picked = <CollectionItem>[];
    final seen = <String>{};
    for (final id in _pantheonIds) {
      final item = byId[id];
      if (item == null || item.isExpansion) continue;
      final bgg = item.metadata?['bgg_id']?.toString().trim();
      final key = (bgg != null && bgg.isNotEmpty)
          ? 'bgg:$bgg'
          : 'title:${item.title.trim().toLowerCase()}';
      if (!seen.add(key)) continue;
      picked.add(item);
    }
    return picked.take(20).toList();
  }

  int get _visiblePantheonSlots {
    final filled = _pantheonIds.where((id) => id.isNotEmpty).length;
    if (filled < 10) return 10;
    if (filled >= 20) return 20;
    return filled + 1;
  }

  int get _ownedVisibleCount => hubOwnedItems(
        _identityItems(),
        active: _activeCategories,
      ).length;

  int get _wishlistVisibleCount => _wishlistItems
      .where(
        (item) => _activeCategories.contains(item.category) && !item.isExpansion,
      )
      .length;

  int get _commonCount => _overlap.countIn(
        hubOwnedItems(_collectionItems, active: _activeCategories),
        FriendOverlapKind.inCollection,
      );

  int get _discoverCount => _overlap.countIn(
        hubOwnedItems(_collectionItems, active: _activeCategories),
        FriendOverlapKind.none,
      );

  int get _sharedWishlistCount {
    if (_wishlistShared != true) return 0;
    return _overlap.countIn(
      _wishlistItems.where((i) => !i.isExpansion).toList(),
      FriendOverlapKind.inWishlist,
    );
  }

  /// Il possède · toi en wishlist → bon candidat prêt.
  int get _onYourWishlistCount => _overlap.countIn(
        hubOwnedItems(_collectionItems, active: _activeCategories),
        FriendOverlapKind.inWishlist,
      );

  /// Sa wishlist · toi possèdes → tu peux prêter / offrir.
  int get _youCanLendCount {
    if (_wishlistShared != true) return 0;
    return _overlap.countIn(
      _wishlistItems.where((i) => !i.isExpansion).toList(),
      FriendOverlapKind.inCollection,
    );
  }

  List<PantheonCandidate> _pantheonCandidates() {
    return [
      for (final item in _identityItems())
        if (_activeCategories.contains(item.category) &&
            item.category != CollectionCategory.custom)
          PantheonCandidate(
            id: item.id,
            title: item.title,
            bggId: item.metadata?['bgg_id']?.toString(),
            isExpansion: item.isExpansion,
            isWishlist: item.isWishlist,
            rating: item.rating ?? 0,
            plays: item.gamesPlayed ?? 0,
            bggRating: double.tryParse(
                  '${item.metadata?['bgg_avg_rating'] ?? ''}',
                ) ??
                0,
          ),
    ];
  }

  Future<void> _loadPantheon() async {
    final memory = PantheonMemory.instance.idsFor(widget.profileId);
    if (memory != null) {
      _pantheonIds = memory;
      _pantheonConfigured = memory.isNotEmpty;
      return;
    }
    final prefs = await SharedPreferences.getInstance();
    final cap = prefs.getInt('pantheon_cap:${widget.profileId}');
    if (cap != null && mounted) _pantheonCap = cap.clamp(10, 20);
    final remote = await ProfileService().fetchPantheonIds(widget.profileId);
    if (remote != null) {
      _pantheonIds = remote;
      _pantheonConfigured = remote.isNotEmpty;
      return;
    }
    final raw = prefs.getString('pantheon:${widget.profileId}');
    if (raw == null) return;
    final decoded = jsonDecode(raw);
    if (decoded is List) {
      _pantheonIds = decoded
          .map((e) => e.toString())
          .where((id) => id.isNotEmpty)
          .toList();
      _pantheonConfigured = _pantheonIds.isNotEmpty;
    }
  }

  Future<void> _loadShelfConfig() async {
    try {
      if (_mine) {
        _shelfConfig = await BoardgameShelfSyncService.instance.loadMerged();
      } else {
        _shelfConfig = await BoardgameShelfSyncService.instance
            .fetchRemote(userId: widget.profileId);
      }
    } catch (_) {
      _shelfConfig = null;
    }
  }

  Map<String, CollectionItem> _shelfItemsById() {
    final map = <String, CollectionItem>{};
    for (final item in [..._collectionItems, ..._groupItems]) {
      if (item.category != CollectionCategory.boardgame) continue;
      map[item.id] = item;
    }
    return map;
  }

  Widget _shelfBlock() {
    final cfg = _shelfConfig;
    if (cfg == null) return const SizedBox.shrink();
    final filled = cfg.cubbyItemIds.whereType<String>().isNotEmpty;
    final hasPreviews =
        cfg.cubbyPreviews.whereType<BoardgameShelfCubbyPreview>().isNotEmpty;
    if (!filled && !hasPreviews) return const SizedBox.shrink();
    final byId = _shelfItemsById();
    final anyVisible = cfg.cubbyItemIds
            .any((id) => id != null && byId.containsKey(id)) ||
        hasPreviews;
    if (!anyVisible) return const SizedBox.shrink();

    // Pas de carte encadrée : même présence visuelle que l’accueil ludothèque.
    return BoardgameShelfShowcase(
        config: cfg,
        itemsById: byId,
        readOnly: true,
        title: _mine ? 'Ludothèque' : 'Ludothèque de ${widget.username}',
        onCustomize: _mine
            ? () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const BoardgameCollectionScreen(
                      initialShelfView: true,
                    ),
                  ),
                );
              }
            : null,
        onOpenItem: (item) => _openItem(item),
        onOpenPreview: (preview) {
          final item = byId[preview.id];
          if (item != null) {
            _openItem(item);
            return;
          }
          // Aperçu minimal si collection non résolue (ami).
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(preview.title)),
          );
        },
    );
  }

  Future<void> _savePantheon(List<String> ids) async {
    if (!_mine) return;
    final unique = <String>[];
    for (final id in ids) {
      if (id.isEmpty || unique.contains(id)) continue;
      unique.add(id);
      if (unique.length == 20) break;
    }
    try {
      await ProfileService().savePantheonIds(unique);
    } catch (_) {}
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('pantheon_cap:${widget.profileId}', _pantheonCap);
    await prefs.setString('pantheon:${widget.profileId}', jsonEncode(unique));
    PantheonMemory.instance.publish(widget.profileId, unique);
    if (mounted) {
      setState(() {
        _pantheonIds = unique;
        _pantheonConfigured = unique.isNotEmpty;
      });
    }
  }

  Future<void> _editPantheonSlot(int index) async {
    final seen = <String>{};
    final games = <CollectionItem>[];
    for (final item in _identityItems()) {
      if (item.isWishlist ||
          item.isExpansion ||
          item.category == CollectionCategory.custom ||
          !_activeCategories.contains(item.category)) {
        continue;
      }
      final bgg = item.metadata?['bgg_id']?.toString().trim();
      final key = (bgg != null && bgg.isNotEmpty)
          ? 'bgg:$bgg'
          : 'title:${item.title.trim().toLowerCase()}';
      if (!seen.add(key)) continue;
      games.add(item);
    }
    games.sort(
      (a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()),
    );
    final picked = await showPantheonGamePicker(
      context,
      rank: index + 1,
      games: games,
    );
    if (picked == null) return;
    await _savePantheon(
      placeInPantheon(_pantheonIds, picked, targetIndex: index),
    );
  }

  @override
  Widget build(BuildContext context) {
    final friendProfile = !_mine && !widget.collectionView;
    return Scaffold(
      backgroundColor: friendProfile ? _darkBg : null,
      appBar: AppBar(
        backgroundColor: _darkBg,
        foregroundColor: Colors.white,
        iconTheme: const IconThemeData(color: Colors.white),
        elevation: 0,
        scrolledUnderElevation: 0,
        title: widget.collectionView && !_mine
            ? Row(
                children: [
                  ProfileAvatar(
                    avatarUrl: widget.avatarUrl,
                    accentColorHex: widget.accentColor,
                    fallbackInitial: widget.username,
                    radius: 14,
                  ),
                  const SizedBox(width: 10),
                  Flexible(
                    child: Text(
                      'Chez ${widget.username}',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              )
            : Text(
                widget.collectionView
                    ? (_mine ? 'Ma collection' : 'Chez ${widget.username}')
                    : (_mine ? 'Profil' : widget.username),
              ),
        actions: [
          IconButton(
            icon: const Icon(Icons.home_rounded),
            tooltip: 'Accueil',
            onPressed: () => AppNavigation.openCollections(context),
          ),
        ],
      ),
      body: ColoredBox(
        color: (friendProfile || (!_mine && widget.collectionView))
            ? _darkBg
            : Colors.transparent,
        child: _loading &&
                _collectionItems.isEmpty &&
                _pantheonIds.isEmpty &&
                !(_mine && OwnProfilePanel.memory != null)
            ? _FriendProfileSkeleton(
                dark: friendProfile || (!_mine && widget.collectionView),
              )
            : _error != null &&
                    _collectionItems.isEmpty &&
                    _pantheonIds.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        _error!,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: friendProfile || !_mine
                              ? Colors.white70
                              : null,
                        ),
                      ),
                    ),
                  )
                : widget.collectionView
                    ? _buildCollection()
                    : _buildProfile(),
      ),
    );
  }

  void _swapPantheon(int from, int to) {
    if (from == to || from < 0) return;
    final next = [..._pantheonIds];
    if (from >= next.length) return;
    if (to >= next.length) {
      next.add(next.removeAt(from));
    } else {
      final tmp = next[from];
      next[from] = next[to];
      next[to] = tmp;
    }
    _savePantheon(next);
  }

  void _openFriendCollection({
    bool wishlist = false,
    FriendQuickFilter quick = FriendQuickFilter.all,
  }) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => FriendCollectionScreen(
          profileId: widget.profileId,
          username: widget.username,
          avatarUrl: widget.avatarUrl,
          accentColor: widget.accentColor,
          shareCollections: widget.shareCollections,
          collectionView: true,
          initialWishlist: wishlist,
          initialQuickFilter: quick,
        ),
      ),
    );
  }

  void _openItem(CollectionItem item, {int? quantity}) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ItemDetailScreen(
          item: quantity == null ? item : item.copyWith(quantity: quantity),
          readOnly: !_mine,
          friendUsername: _mine ? null : widget.username,
          friendOverlap: _mine ? null : _overlap.kindFor(item),
        ),
      ),
    );
  }

  Widget _profileStats() {
    final owned = _ownedVisibleCount;
    final plays = _identityItems().fold<int>(
      0,
      (sum, item) => sum + (item.gamesPlayed ?? 0),
    );
    final tiles = [
      ('Objets possédés', '$owned', Icons.inventory_2_outlined),
      (
        'Collections actives',
        '${countNonEmptyCollections(
          items: [..._identityItems(), ..._wishlistItems],
          active: _activeCategories,
        )}',
        Icons.category_outlined,
      ),
      ('Wishlist', '$_wishlistVisibleCount', Icons.favorite_border),
      ('Parties jouées', '$plays', Icons.sports_esports_outlined),
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 720;
        final children = [
          for (final (label, value, icon) in tiles)
            _statCard(label, value, icon),
        ];
        if (!wide) {
          return Wrap(spacing: 8, runSpacing: 8, children: children);
        }
        return Row(
          children: [
            for (var i = 0; i < children.length; i++) ...[
              if (i > 0) const SizedBox(width: 8),
              Expanded(child: children[i]),
            ],
          ],
        );
      },
    );
  }

  Widget _statCard(String label, String value, IconData icon) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: 160,
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 16, color: scheme.primary),
          const SizedBox(height: 6),
          Text(
            value,
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18),
          ),
          Text(
            label,
            style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }

  Widget _pantheonBlock() {
    // Toujours afficher le bloc chez un ami (même vide) — sinon profil « triste ».
    if (!_mine && !_pantheonConfigured) {
      return Container(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.05),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.white12),
        ),
        child: Row(
          children: [
            Icon(Icons.emoji_events_outlined,
                color: Colors.amber.shade300, size: 22),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Panthéon de ${widget.username} pas encore configuré',
                style: const TextStyle(
                  color: Colors.white70,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      );
    }
    return PantheonBento(
      ranked: _pantheonItems(),
      editable: _mine,
      slotCount: _visiblePantheonSlots,
      onOpenItem: _openItem,
      onAutoFill: _mine && _pantheonIds.every((id) => id.isEmpty)
          ? () {
              _savePantheon(
                pickAutoPantheonIds(_pantheonCandidates(), limit: 10),
              );
            }
          : null,
      onEditSlot: _mine ? _editPantheonSlot : null,
      onRemove: _mine
          ? (index) {
              final next = [..._pantheonIds];
              if (index < next.length) next.removeAt(index);
              _savePantheon(next);
            }
          : null,
      onReorder: _mine ? _swapPantheon : null,
    );
  }

  Widget _profileScroll({
    required double maxWidth,
    required EdgeInsets padding,
    required List<Widget> children,
  }) {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      children: [
        CenteredContentContainer(
          maxWidth: maxWidth,
          child: Padding(
            padding: padding,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: children,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildProfile() {
    if (_mine) {
      return _profileScroll(
        maxWidth: 1200,
        padding: EdgeInsets.fromLTRB(
          16,
          12,
          16,
          48 + MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          const OwnProfileShowcaseCard(),
          const SizedBox(height: 12),
          _profileStats(),
          const SizedBox(height: 16),
          _pantheonBlock(),
          const SizedBox(height: 16),
          _shelfBlock(),
        ],
      );
    }
    return _profileScroll(
      maxWidth: 1040,
      padding: EdgeInsets.fromLTRB(
        16,
        4,
        16,
        48 + MediaQuery.paddingOf(context).bottom,
      ),
      children: [
            _FriendHeader(
              username: widget.username,
              avatarUrl: widget.avatarUrl,
              accentColor: widget.accentColor,
              bio: _bio,
              owned: _ownedVisibleCount,
              common: _commonCount,
              playsTogether: _playsTogether,
              playsTotal: _playsTotal,
              onPlaysTogetherTap: (_playsTogether ?? 0) > 0
                  ? () => _openPlaysTogether(commonOnly: true)
                  : null,
              onPlaysTotalTap: _friendSharePlays && (_playsTotal ?? 0) > 0
                  ? () => _openPlaysTogether(commonOnly: false)
                  : null,
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: _DarkActionButton(
                    icon: Icons.grid_view_rounded,
                    label: 'Collection',
                    count: _ownedVisibleCount,
                    onTap: () => _openFriendCollection(),
                  ),
                ),
                if (_wishlistShared == true) ...[
                  const SizedBox(width: 10),
                  Expanded(
                    child: _DarkActionButton(
                      icon: Icons.favorite_border_rounded,
                      label: 'Wishlist',
                      count: _wishlistVisibleCount,
                      onTap: () => _openFriendCollection(wishlist: true),
                    ),
                  ),
                ],
              ],
            ),
            if (!_mine) ...[
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (_commonCount > 0)
                    _InsightChip(
                      icon: Icons.people_alt_outlined,
                      label: '$_commonCount en commun',
                      onTap: () => _openFriendCollection(
                        quick: FriendQuickFilter.common,
                      ),
                    ),
                  if (_discoverCount > 0)
                    _InsightChip(
                      icon: Icons.travel_explore_rounded,
                      label: '$_discoverCount qu’il a · toi pas',
                      onTap: () => _openFriendCollection(
                        quick: FriendQuickFilter.discover,
                      ),
                    ),
                  if (_wishlistShared == true && _sharedWishlistCount > 0)
                    _InsightChip(
                      icon: Icons.favorite_rounded,
                      label: '$_sharedWishlistCount wishlist commune',
                      onTap: () => _openFriendCollection(
                        wishlist: true,
                        quick: FriendQuickFilter.common,
                      ),
                    ),
                  if (_onYourWishlistCount > 0)
                    _InsightChip(
                      icon: Icons.handshake_outlined,
                      label: '$_onYourWishlistCount sur ta wishlist',
                      onTap: () => _openFriendCollection(
                        quick: FriendQuickFilter.onYourWishlist,
                      ),
                    ),
                  if (_youCanLendCount > 0)
                    _InsightChip(
                      icon: Icons.card_giftcard_rounded,
                      label: '$_youCanLendCount à lui prêter',
                      onTap: () => _openFriendCollection(
                        wishlist: true,
                        quick: FriendQuickFilter.youOwn,
                      ),
                    ),
                ],
              ),
            ],
            const SizedBox(height: 18),
            Theme(
              data: ThemeData.dark(useMaterial3: true),
              child: _pantheonBlock(),
            ),
            const SizedBox(height: 16),
            Theme(
              data: ThemeData.dark(useMaterial3: true),
              child: _shelfBlock(),
            ),
            const SizedBox(height: 16),
            _recentAddsRibbon(),
            const SizedBox(height: 18),
            if ((_playsTogether ?? 0) > 0)
              _playsTogetherBlock()
            else
              _playsTogetherHint(),
      ],
    );
  }

  Widget _playsTogetherHint() {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white10),
      ),
      child: Row(
        children: [
          const Icon(Icons.link_outlined, color: Colors.white38, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Aucune partie ensemble pour l’instant. '
              'Lie « ${widget.username} » dans Identités joueurs '
              '(Parties → Identités) pour compter les parties.',
              style: const TextStyle(color: Colors.white54, fontSize: 12.5),
            ),
          ),
        ],
      ),
    );
  }

  Widget _playsTogetherBlock() {
    final together = _playsTogether ?? 0;
    final total = _playsTotal ?? 0;
    return Material(
      color: Colors.white.withValues(alpha: 0.06),
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => _openPlaysTogether(commonOnly: true),
        child: Container(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.white12),
          ),
          child: Row(
            children: [
              const Icon(Icons.sports_esports_rounded,
                  color: Colors.orangeAccent),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  '$together partie${together > 1 ? 's' : ''} ensemble'
                  '${_friendSharePlays && total > 0 ? ' · $total au total' : ''}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                    fontSize: 14.5,
                  ),
                ),
              ),
              Text(
                'avec ${widget.username}',
                style: const TextStyle(color: Colors.white54, fontSize: 12),
              ),
              const SizedBox(width: 6),
              const Icon(Icons.chevron_right_rounded, color: Colors.white38),
            ],
          ),
        ),
      ),
    );
  }

  Widget _recentAddsRibbon() {
    final recent = [..._collectionItems]
      ..sort((a, b) {
        final ac = a.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0);
        final bc = b.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0);
        return bc.compareTo(ac);
      });
    final top = recent.where((i) => !i.isExpansion).take(5).toList();
    if (top.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Ajouts récents',
          style: TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w800,
            fontSize: 15,
          ),
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 118,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: top.length,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (context, i) {
              final item = top[i];
              return InkWell(
                onTap: () => _openItem(item),
                borderRadius: BorderRadius.circular(12),
                child: SizedBox(
                  width: 84,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: item.imageUrl != null &&
                                  item.imageUrl!.isNotEmpty
                              ? CollectionCoverImage(
                                  url: item.imageUrl!,
                                  fit: BoxFit.cover,
                                  bookCover:
                                      item.category == CollectionCategory.book,
                                )
                              : ColoredBox(
                                  color: Colors.white12,
                                  child: Icon(
                                    item.category.icon,
                                    color: Colors.white54,
                                  ),
                                ),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        item.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildCollection() {
    final scheme = Theme.of(context).colorScheme;
    final hasGroups = _commonGroupIds.isNotEmpty && _groupItems.isNotEmpty;
    if (!hasGroups && _quick == FriendQuickFilter.groups) {
      _quick = FriendQuickFilter.all;
    }
    final quickFilters = <(FriendQuickFilter, String)>[
      (FriendQuickFilter.all, 'Tous'),
      if (!_mine && !_showWishlist) ...[
        (FriendQuickFilter.common, 'En commun'),
        (FriendQuickFilter.discover, 'Il a · toi pas'),
        (FriendQuickFilter.onYourWishlist, 'Sur ta wishlist'),
      ],
      if (!_mine && _showWishlist) ...[
        (FriendQuickFilter.common, 'Wishlist commune'),
        (FriendQuickFilter.youOwn, 'Tu l’as déjà'),
        (FriendQuickFilter.discover, 'Ni l’un ni l’autre'),
      ],
      if (hasGroups && !_showWishlist)
        (FriendQuickFilter.groups, 'Groupes communs'),
    ];
    if (!_mine &&
        _showWishlist &&
        (_quick == FriendQuickFilter.groups ||
            _quick == FriendQuickFilter.onYourWishlist ||
            !quickFilters.any((e) => e.$1 == _quick))) {
      _quick = FriendQuickFilter.all;
    }
    if (!_mine &&
        !_showWishlist &&
        _quick == FriendQuickFilter.youOwn) {
      _quick = FriendQuickFilter.all;
    }
    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
          sliver: SliverList(
            delegate: SliverChildListDelegate([
              if (_wishlistShared == true)
                Align(
                  alignment: Alignment.centerLeft,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(4),
                      child: IntrinsicWidth(
                        child: SegmentedButton<bool>(
                          showSelectedIcon: false,
                          style: ButtonStyle(
                            visualDensity: VisualDensity.compact,
                            backgroundColor:
                                WidgetStateProperty.resolveWith((states) {
                              if (states.contains(WidgetState.selected)) {
                                return Colors.white.withValues(alpha: 0.14);
                              }
                              return Colors.transparent;
                            }),
                            foregroundColor: WidgetStateProperty.all(
                              Colors.white,
                            ),
                            side: WidgetStateProperty.all(BorderSide.none),
                          ),
                          segments: [
                            ButtonSegment(
                              value: false,
                              icon: const Icon(
                                Icons.grid_view_rounded,
                                size: 16,
                              ),
                              label: Text('Collection · $_ownedVisibleCount'),
                            ),
                            ButtonSegment(
                              value: true,
                              icon: const Icon(
                                Icons.favorite_border_rounded,
                                size: 16,
                              ),
                              label: Text('Wishlist · $_wishlistVisibleCount'),
                            ),
                          ],
                          selected: {_showWishlist},
                          onSelectionChanged: (s) => setState(() {
                            _showWishlist = s.first;
                            if (_showWishlist &&
                                _quick == FriendQuickFilter.groups) {
                              _quick = FriendQuickFilter.all;
                            }
                          }),
                        ),
                      ),
                    ),
                  ),
                ),
              const SizedBox(height: 10),
              TextField(
                controller: _search,
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  hintText: 'Rechercher chez ${widget.username}…',
                  prefixIcon: const Icon(Icons.search_rounded, size: 20),
                  suffixIcon: _search.text.isEmpty
                      ? null
                      : IconButton(
                          icon: const Icon(Icons.close_rounded, size: 18),
                          onPressed: _search.clear,
                        ),
                  isDense: true,
                  filled: true,
                  fillColor: scheme.surfaceContainerHighest.withValues(
                    alpha: 0.6,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                height: 36,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: [
                    for (final (f, label) in quickFilters) ...[
                      _QuickPill(
                        label: label,
                        count: _quickCount(f),
                        selected: _quick == f,
                        onTap: () => setState(() => _quick = f),
                      ),
                      const SizedBox(width: 6),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                child: PopupMenuButton<CollectionCategory?>(
                  tooltip: 'Changer de collection',
                  onSelected: (c) => setState(() => _selectedCategory = c),
                  itemBuilder: (_) => [
                    PopupMenuItem(
                      value: null,
                      child: Row(
                        children: [
                          const Icon(Icons.apps_rounded, size: 18),
                          const SizedBox(width: 10),
                          const Expanded(child: Text('Toutes')),
                          Text(
                            '${_countFor(null)}',
                            style: TextStyle(
                              color: scheme.onSurfaceVariant,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                    for (final cat in _visibleCategories)
                      PopupMenuItem(
                        value: cat,
                        child: Row(
                          children: [
                            Icon(cat.icon, size: 18),
                            const SizedBox(width: 10),
                            Expanded(child: Text(cat.label)),
                            Text(
                              '${_countFor(cat)}',
                              style: TextStyle(
                                color: scheme.onSurfaceVariant,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.white24),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          _selectedCategory?.icon ?? Icons.apps_rounded,
                          size: 18,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          _selectedCategory == null
                              ? 'Toutes (${_countFor(null)})'
                              : '${_selectedCategory!.label} (${_countFor(_selectedCategory)})',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(width: 4),
                        const Icon(Icons.expand_more_rounded, size: 18),
                      ],
                    ),
                  ),
                ),
              ),
            ]),
          ),
        ),
        _buildCategoryGridSliver(_selectedCategory),
      ],
    );
  }

  List<CollectionCategory> get _visibleCategories {
    final cats = CollectionCategory.values
        .where((c) => _activeCategories.contains(c))
        .where((c) => _countFor(c) > 0 || c == _selectedCategory)
        .toList();
    if (cats.isEmpty) {
      return CollectionCategory.values
          .where((c) => _activeCategories.contains(c))
          .toList();
    }
    return cats;
  }

  Widget _buildCategoryGridSliver(CollectionCategory? category) {
    final items = _visibleFor(category)
      ..sort(
        (a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()),
      );
    if (items.isEmpty) {
      final msg = switch (_quick) {
        _ when _search.text.trim().isNotEmpty => 'Aucun résultat.',
        FriendQuickFilter.common when _showWishlist =>
          'Pas de wishlist en commun ici.',
        FriendQuickFilter.common => 'Aucun objet en commun ici.',
        FriendQuickFilter.youOwn =>
          'Rien de sa wishlist que tu possèdes déjà.',
        FriendQuickFilter.onYourWishlist =>
          'Rien chez lui qui soit déjà sur ta wishlist.',
        FriendQuickFilter.discover when _showWishlist =>
          'Tout ce qu’il wish, tu l’as déjà ou tu le wish aussi.',
        FriendQuickFilter.discover => 'Tu as déjà tout ce qu’il a ici !',
        _ => 'Rien dans cette catégorie.',
      };
      return SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 32),
          child: Text(msg, textAlign: TextAlign.center),
        ),
      );
    }

    final grouped = CollectionGridGrouper.group(items);

    final layoutCategory = category ?? CollectionCategory.boardgame;
    return SliverPadding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 24),
      sliver: SliverGrid(
        gridDelegate: CollectionGridLayout.collectionDelegate(
          context,
          layoutCategory,
        ),
        delegate: SliverChildBuilderDelegate(
          (context, index) {
            final entry = grouped[index];
            final item = entry.item;
            final overlap = _mine ? null : _overlap.kindFor(item);

            return CollectionItemTile(
              item: item,
              category: item.category,
              totalQuantity: entry.totalQuantity,
              showDuplicateBadge: entry.hasDuplicates,
              overlapKind: overlap == FriendOverlapKind.none ? null : overlap,
              friendView: !_mine,
              favoriteReadOnly: !_mine,
              onTap: () => _openItem(item, quantity: entry.totalQuantity),
              onLongPress: _mine
                  ? null
                  : () => showCopyFriendItemSheet(
                        context,
                        source: item,
                        friendUsername: widget.username,
                      ),
            );
          },
          childCount: grouped.length,
        ),
      ),
    );
  }
}

/// En-tête sombre : avatar, pseudo, bio et mini-stats.
class _FriendHeader extends StatelessWidget {
  final String username;
  final String? avatarUrl;
  final String? accentColor;
  final String? bio;
  final int owned;
  final int common;
  final int? playsTogether;
  final int? playsTotal;
  final VoidCallback? onPlaysTogetherTap;
  final VoidCallback? onPlaysTotalTap;

  const _FriendHeader({
    required this.username,
    required this.avatarUrl,
    required this.accentColor,
    required this.bio,
    required this.owned,
    required this.common,
    required this.playsTogether,
    this.playsTotal,
    this.onPlaysTogetherTap,
    this.onPlaysTotalTap,
  });

  @override
  Widget build(BuildContext context) {
    final accent = ProfileAvatar.colorFromHex(accentColor);
    final bioText = bio?.trim();
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.lerp(const Color(0xFF1E2128), accent, 0.28)!,
            const Color(0xFF1A1C22),
          ],
        ),
        border: Border.all(color: Colors.white.withValues(alpha: 0.06)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(2.5),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: accent, width: 2),
                ),
                child: ProfileAvatar(
                  avatarUrl: avatarUrl,
                  accentColorHex: accentColor,
                  fallbackInitial: username,
                  radius: 32,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      username,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.3,
                      ),
                    ),
                    if (bioText != null && bioText.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        bioText,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.72),
                          fontSize: 13,
                          height: 1.3,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              _MiniStat(value: '$owned', label: 'objets'),
              _statDivider(),
              _MiniStat(value: '$common', label: 'en commun'),
              _statDivider(),
              _MiniStat(
                value: playsTogether == null ? '–' : '$playsTogether',
                label: 'ensemble',
                onTap: onPlaysTogetherTap,
              ),
              _statDivider(),
              _MiniStat(
                value: playsTotal == null ? '–' : '$playsTotal',
                label: 'parties',
                onTap: onPlaysTotalTap,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _statDivider() => Container(
        width: 1,
        height: 26,
        color: Colors.white.withValues(alpha: 0.12),
      );
}

class _MiniStat extends StatelessWidget {
  final String value;
  final String label;
  final VoidCallback? onTap;

  const _MiniStat({
    required this.value,
    required this.label,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final col = Column(
      children: [
        Text(
          value,
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w800,
            fontSize: 18,
          ),
        ),
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.6),
            fontSize: 11.5,
          ),
        ),
      ],
    );
    return Expanded(
      child: onTap == null
          ? col
          : InkWell(
              onTap: onTap,
              borderRadius: BorderRadius.circular(8),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: col,
              ),
            ),
    );
  }
}

class _DarkActionButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final int count;
  final VoidCallback onTap;

  const _DarkActionButton({
    required this.icon,
    required this.label,
    required this.count,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white.withValues(alpha: 0.07),
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          child: Row(
            children: [
              Icon(icon, color: Colors.white, size: 20),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  label,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                  ),
                ),
              ),
              Text(
                '$count',
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.6),
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(width: 4),
              Icon(
                Icons.chevron_right_rounded,
                color: Colors.white.withValues(alpha: 0.5),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _InsightChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _InsightChip({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white.withValues(alpha: 0.08),
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 16, color: Colors.white.withValues(alpha: 0.85)),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.9),
                  fontWeight: FontWeight.w600,
                  fontSize: 12.5,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Pilule de filtre rapide (sans coche, contraste neutre).
class _QuickPill extends StatelessWidget {
  final String label;
  final int count;
  final bool selected;
  final VoidCallback onTap;

  const _QuickPill({
    required this.label,
    required this.count,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final fg = selected ? scheme.surface : scheme.onSurface;
    return Material(
      color: selected ? scheme.onSurface : scheme.surfaceContainerHighest,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Center(
            child: Text(
              '$label · $count',
              style: TextStyle(
                color: fg,
                fontWeight: FontWeight.w700,
                fontSize: 12.5,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Skeleton léger pendant le chargement profil ami (évite splash spinner).
class _FriendProfileSkeleton extends StatelessWidget {
  final bool dark;

  const _FriendProfileSkeleton({required this.dark});

  @override
  Widget build(BuildContext context) {
    final base = dark ? Colors.white12 : Colors.black12;
    Widget bar({double h = 14, double w = double.infinity}) => Container(
          height: h,
          width: w,
          decoration: BoxDecoration(
            color: base,
            borderRadius: BorderRadius.circular(8),
          ),
        );
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      children: [
        Row(
          children: [
            CircleAvatar(radius: 36, backgroundColor: base),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  bar(h: 18, w: 140),
                  const SizedBox(height: 8),
                  bar(h: 12, w: 200),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 20),
        Row(
          children: [
            for (var i = 0; i < 4; i++) ...[
              if (i > 0) const SizedBox(width: 10),
              Expanded(child: bar(h: 40)),
            ],
          ],
        ),
        const SizedBox(height: 24),
        bar(h: 16, w: 120),
        const SizedBox(height: 12),
        SizedBox(
          height: 110,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: 4,
            separatorBuilder: (_, _) => const SizedBox(width: 10),
            itemBuilder: (_, _) => Container(
              width: 90,
              decoration: BoxDecoration(
                color: base,
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _ProfileSessionCache {
  final List<CollectionItem> collection;
  final List<CollectionItem> groups;
  final List<CollectionItem> wishlist;
  final bool? wishlistShared;
  final Set<String> commonGroupIds;
  final List<String> pantheonIds;
  final Set<CollectionCategory> active;
  final String? bio;

  const _ProfileSessionCache({
    required this.collection,
    required this.groups,
    required this.wishlist,
    required this.wishlistShared,
    required this.commonGroupIds,
    required this.pantheonIds,
    required this.active,
    required this.bio,
  });

  static final Map<String, _ProfileSessionCache> _byId = {};

  static _ProfileSessionCache? of(String profileId) => _byId[profileId];

  static void save(String profileId, _ProfileSessionCache entry) {
    _byId[profileId] = entry;
  }
}
