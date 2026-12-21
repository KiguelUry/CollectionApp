import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/collection_category.dart';
import '../services/category_hub_preferences.dart';
import '../services/oauth_link_notice.dart';
import '../widgets/main_drawer.dart';
import '../models/user_collection_type.dart';
import '../models/user_profile.dart';
import 'all_collection_screen.dart';
import 'boardgame/boardgame_collection_screen.dart';
import 'books_collection_screen.dart';
import 'home_screen.dart';
import 'media_collection_screen.dart';
import 'stats_screen.dart';
import '../utils/app_haptics.dart';
import '../utils/category_hub_order.dart';
import '../models/collection_item.dart';
import '../utils/boardgame_expansions.dart';
import '../utils/active_categories.dart';
import '../utils/hub_owned_count.dart';
import '../utils/hub_category_visibility.dart';
import '../utils/hub_greeting.dart';
import '../utils/hub_home_sections.dart';
import '../utils/item_search.dart';
import '../services/inventory_service.dart';
import '../services/offline_mode.dart';
import '../widgets/offline_banner.dart';
import '../widgets/onboarding/onboarding_flow.dart';
import '../services/profile_cache_service.dart';
import '../widgets/notifications/notification_bell.dart';
import '../navigation/app_route_observer.dart';
import '../widgets/centered_content_container.dart';
import '../widgets/hub/hub_collections_panel.dart';
import '../widgets/profile_avatar.dart';
import 'category_manage_screen.dart';
import 'item_detail_screen.dart';
import 'wildlife/wildlife_collection_screen.dart';
import 'restaurant/restaurant_collection_screen.dart';

class CategorySelectionScreen extends StatefulWidget {
  const CategorySelectionScreen({super.key});

  @override
  State<CategorySelectionScreen> createState() =>
      _CategorySelectionScreenState();
}

class _CategorySelectionScreenState extends State<CategorySelectionScreen>
    with RouteAware {
  static const _hubBg = Color(0xFF121214);

  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  final _search = TextEditingController();
  Map<CollectionCategory, int> _counts = {};
  Map<CollectionCategory, int> _groupCounts = {};
  Map<CollectionCategory, int> _wishlistCounts = {};
  Map<CollectionCategory, int> _duplicateCounts = {};
  int _boardgameExpansionCount = 0;
  bool _onboardingChecked = false;
  Map<String, int> _customCounts = {};
  bool _loadingCounts = true;
  List<HubTileEntry> _orderedTiles = [];
  int _ownedShown = 0;
  List<CollectionItem> _searchPool = [];
  String _searchQuery = '';

  /// `PopScope(canPop: false)` ne doit bloquer le Back **que** si cet écran
  /// est au sommet — sinon sur web GSM le back système quitte l'app depuis
  /// Accueil / Ma collection au lieu de pop la route du dessus.
  bool _isRouteCurrent = true;
  PageRoute<dynamic>? _subscribedRoute;

  @override
  void initState() {
    super.initState();
    ProfileCacheService.instance.addListener(_onProfileCacheChanged);
    _grammar = HubGreetingSession.grammar ?? GrammarGender.masculine;
    _greeting = HubGreetingSession.ensure(
      username: _username,
      grammarOverride: _grammar,
    );
    unawaited(_seedGrammarFromPrefs());
    final snap = _HubSnapshot.current;
    if (snap != null) {
      _counts = snap.counts;
      _groupCounts = snap.groupCounts;
      _wishlistCounts = snap.wishlistCounts;
      _duplicateCounts = snap.duplicateCounts;
      _boardgameExpansionCount = snap.boardgameExpansionCount;
      _customCounts = snap.customCounts;
      _orderedTiles = snap.orderedTiles;
      _ownedShown = snap.ownedShown;
      _searchPool = snap.searchPool;
      _loadingCounts = false;
    }
    _load(silent: snap != null);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      OAuthLinkNotice.showIfPending(context);
    });
  }

  Future<void> _seedGrammarFromPrefs() async {
    final g = await loadGrammarGender();
    if (!mounted) return;
    _grammar = g;
    // Ne re-tire pas le surnom : on met juste à jour le pseudo si besoin.
    setState(() {
      _greeting = HubGreetingSession.ensure(
        username: _username,
        grammarOverride: g,
      );
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    // S'abonner une seule fois pour la même route : un resubscribe rappelle
    // didPush() et réarmerait canPop:false alors qu'on est encore couvert.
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
    ProfileCacheService.instance.removeListener(_onProfileCacheChanged);
    _search.dispose();
    super.dispose();
  }

  @override
  void didPushNext() {
    if (mounted) setState(() => _isRouteCurrent = false);
  }

  @override
  void didPopNext() {
    if (mounted) {
      setState(() {
        _isRouteCurrent = true;
        // Nouveau surnom à chaque retour sur le Hub (fixe tant qu'on reste).
        _greeting = HubGreetingSession.reroll(
          username: _username,
          grammarOverride: _grammar,
        );
      });
    }
    _load(silent: true);
  }

  void _openOwnProfile() {
    AppHaptics.selection();
    Navigator.pushNamed(context, '/profile');
  }

  GrammarGender _grammar = GrammarGender.masculine;

  void _onProfileCacheChanged() {
    if (!mounted) return;
    setState(() {
      _greeting = HubGreetingSession.ensure(
        username: _username,
        grammarOverride: _grammar,
      );
    });
  }

  String get _username =>
      ProfileCacheService.instance.profile?.username ?? 'Aventurier';

  HubGreeting? _greeting;

  String get _greetingText {
    final g = _greeting;
    if (g == null || g.source == HubGreetingSource.pseudo) {
      return 'Salut $_username';
    }
    return g.text;
  }

  Color get _profileAccent {
    final hex = ProfileCacheService.instance.profile?.accentColor;
    return ProfileAvatar.colorFromHex(hex ?? profileAccentPresets.first);
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent && _orderedTiles.isEmpty) {
      setState(() => _loadingCounts = true);
    }

    await CategoryHubPreferences.instance.load();
    final counts = emptyCategoryCounts();
    final groupCounts = emptyCategoryCounts();
    final wishCounts = emptyCategoryCounts();
    final customCounts = <String, int>{};
    final duplicateCounts = <CollectionCategory, int>{};
    var boardgameExpansionCount = 0;
    var orderedTiles = <HubTileEntry>[];
    var ownedTotal = 0;
    var searchPool = <CollectionItem>[];
    String? loadError;

    try {
      final userId = Supabase.instance.client.auth.currentUser?.id;
      if (userId == null) {
        if (mounted) setState(() => _loadingCounts = false);
        return;
      }

      // 1 seul GET collection_items (inFlight partagé avec drawer / social).
      final allItems = await InventoryService().fetchOwnedItems();

      final boardgameRows = <Map<String, dynamic>>[];
      final ownedItems = <CollectionItem>[];

      for (final item in allItems) {
        if (item.isWishlist && !item.isExpansion) {
          if (item.category != CollectionCategory.custom) {
            wishCounts[item.category] = (wishCounts[item.category] ?? 0) + 1;
          }
        }
        if (item.isWishlist || item.isSold) continue;
        ownedItems.add(item);
        if (item.category == CollectionCategory.boardgame) {
          boardgameRows.add({
            'id': item.id,
            'title': item.title,
            'quantity': item.quantity,
            'category': item.category.dbValue,
            'is_wishlist': item.isWishlist,
            'is_sold': item.isSold,
            'is_expansion': item.isExpansion,
            'parent_game_id': item.parentGameId,
            'added_by': item.addedBy,
            'metadata': item.metadata,
          });
        }
      }

      boardgameExpansionCount = countUniqueOwnedExpansions(boardgameRows);

      final visible = visibleOwnedLikeGrid(ownedItems);
      searchPool = visible;
      final byCategory = <CollectionCategory, List<CollectionItem>>{};
      for (final item in visible) {
        if (item.category == CollectionCategory.custom) {
          final sub = item.subcategory;
          if (sub != null) customCounts[sub] = (customCounts[sub] ?? 0) + 1;
          continue;
        }
        counts[item.category] = (counts[item.category] ?? 0) + 1;
        byCategory.putIfAbsent(item.category, () => []).add(item);
      }
      for (final entry in byCategory.entries) {
        final n = countDuplicateGames(entry.value);
        if (n > 0) duplicateCounts[entry.key] = n;
      }

      orderedTiles = await loadVisibleHubTiles();
      final active = await ActiveCategories.load();
      ownedTotal = hubOwnedItems(visible, active: active).length;
    } catch (e) {
      loadError = e.toString();
      OfflineMode.instance.markIfNetworkError(e);
    }

    if (loadError != null && _orderedTiles.isNotEmpty) {
      if (mounted) setState(() => _loadingCounts = false);
      return;
    }

    if (mounted) {
      final cached = ProfileCacheService.instance.profile;
      if (cached != null && loadError == null) {
        unawaited(
          ProfileCacheService.instance.apply(cached, itemCount: ownedTotal),
        );
      }
      _grammar = HubGreetingSession.grammar ?? await loadGrammarGender();
      if (!mounted) return;
      setState(() {
        _counts = counts;
        _groupCounts = groupCounts;
        _wishlistCounts = wishCounts;
        _duplicateCounts = duplicateCounts;
        _boardgameExpansionCount = boardgameExpansionCount;
        _customCounts = customCounts;
        _orderedTiles = orderedTiles;
        _searchPool = searchPool;
        if (loadError == null) _ownedShown = ownedTotal;
        _loadingCounts = false;
        _greeting = HubGreetingSession.ensure(
          username: _username,
          grammarOverride: _grammar,
        );
      });
      if (loadError == null) {
        _HubSnapshot.current = _HubSnapshot(
          counts: _counts,
          groupCounts: _groupCounts,
          wishlistCounts: _wishlistCounts,
          duplicateCounts: _duplicateCounts,
          boardgameExpansionCount: _boardgameExpansionCount,
          customCounts: _customCounts,
          orderedTiles: _orderedTiles,
          ownedShown: _ownedShown,
          searchPool: _searchPool,
        );
      }
      _maybeShowOnboarding(
        counts,
        groupCounts,
        customCounts,
        failed: loadError != null,
      );
      if (loadError != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              loadError.contains('infinite recursion')
                  ? 'Erreur base de données (groupes). '
                        'Exécute supabase/schema_rls_group_members_fix.sql '
                        'dans Supabase.'
                  : 'Chargement partiel : $loadError',
            ),
            duration: const Duration(seconds: 8),
          ),
        );
      }
    }
  }

  void _maybeShowOnboarding(
    Map<CollectionCategory, int> counts,
    Map<CollectionCategory, int> groupCounts,
    Map<String, int> customCounts, {
    required bool failed,
  }) {
    if (_onboardingChecked || !mounted || failed) return;
    _onboardingChecked = true;
    final total =
        counts.values.fold<int>(0, (a, b) => a + b) +
        groupCounts.values.fold<int>(0, (a, b) => a + b) +
        customCounts.values.fold<int>(0, (a, b) => a + b);
    if (total != 0) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) showOnboardingIfNeeded(context);
    });
  }

  void _openCategory(CollectionCategory category) {
    AppHaptics.selection();
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => switch (category) {
          CollectionCategory.boardgame => const BoardgameCollectionScreen(),
          CollectionCategory.book => const BooksCollectionScreen(),
          // Entrée directe collection/wishlist (comme JdS) — hubs via « Découvrir ».
          CollectionCategory.card => const HomeScreen(
            category: CollectionCategory.card,
            screenTitle: 'Mes cartes',
            accentOverride: Color(0xFFE65100),
          ),
          CollectionCategory.media => const MediaCollectionScreen(),
          CollectionCategory.lego => const HomeScreen(
            category: CollectionCategory.lego,
            screenTitle: 'Lego & maquettes',
          ),
          CollectionCategory.watch => const HomeScreen(
            category: CollectionCategory.watch,
            screenTitle: 'Montres',
          ),
          CollectionCategory.videogame => const HomeScreen(
            category: CollectionCategory.videogame,
            screenTitle: 'Mes jeux vidéo',
            accentOverride: Color(0xFF2E7D32),
          ),
          CollectionCategory.movie => const HomeScreen(
            category: CollectionCategory.movie,
            screenTitle: 'Films',
          ),
          CollectionCategory.wildlife => const WildlifeCollectionScreen(),
          CollectionCategory.restaurant => const RestaurantCollectionScreen(),
          CollectionCategory.tech => const HomeScreen(
            category: CollectionCategory.tech,
            screenTitle: 'High-Tech',
            accentOverride: Color(0xFF3949AB),
          ),
          CollectionCategory.miniature ||
          CollectionCategory.sneaker ||
          CollectionCategory.perfume ||
          CollectionCategory.spirit ||
          CollectionCategory.figure => HomeScreen(
            category: category,
            screenTitle: category.label,
            accentOverride: category.color,
          ),
          _ => HomeScreen(category: category),
        },
      ),
    ).then((_) => _load());
  }

  void _openCustomType(UserCollectionType type) {
    AppHaptics.selection();
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => HomeScreen(
          category: CollectionCategory.custom,
          screenTitle: type.name,
          customTypeId: type.id,
          customTypeName: type.name,
          accentOverride: type.color,
        ),
      ),
    ).then((_) => _load());
  }

  Future<void> _openManageCollections() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const CategoryManageScreen()),
    );
    if (mounted) _load();
  }

  void _onReorderPopulated(int from, int to) {
    final sections = splitHubHomeTiles(
      tiles: _orderedTiles,
      ownedCounts: _counts,
      wishlistCounts: _wishlistCounts,
    );
    final populated = List<HubTileEntry>.from(sections.populated);
    if (from == to || from < 0 || to < 0) return;
    if (from >= populated.length || to >= populated.length) return;
    final item = populated.removeAt(from);
    populated.insert(to, item);
    final emptyKeys = {for (final e in sections.empty) e.storageKey};
    final next = <HubTileEntry>[];
    var p = 0;
    for (final original in _orderedTiles) {
      if (emptyKeys.contains(original.storageKey)) {
        next.add(original);
      } else {
        next.add(populated[p++]);
      }
    }
    setState(() => _orderedTiles = next);
    CategoryHubOrder.saveTileOrder(_orderedTiles);
    AppHaptics.selection();
  }

  void _openHubTile(HubTileEntry entry) {
    if (entry.category != null) {
      _openCategory(entry.category!);
    } else if (entry.customType != null) {
      _openCustomType(entry.customType!);
    }
  }

  void _openStats() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (ctx) => const StatsScreen()),
    ).then((_) => _load());
  }

  List<CollectionItem> get _liveSearchHits {
    final q = _searchQuery.trim();
    if (q.isEmpty) return const [];
    return _searchPool
        .where((item) => itemMatchesSearch(item, q))
        .take(8)
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        Navigator.pushReplacementNamed(context, '/login');
      });
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    final accent = _profileAccent;
    final drawerOpen = _scaffoldKey.currentState?.isDrawerOpen ?? false;
    final searchOpen =
        _searchQuery.trim().isNotEmpty || _search.text.trim().isNotEmpty;
    // Racine native : dialogue Quitter. Web/PWA : laisser le navigateur
    // quitter depuis l’accueil — un PopScope(canPop: false) ré-arme
    // l’historique et Chrome Android saute le 2ᵉ Retour.
    // Sous-écran : canPop true, le Navigator dépile comme la flèche AppBar.
    final interceptRootBack = _isRouteCurrent &&
        (drawerOpen || searchOpen || !kIsWeb);

    return PopScope(
      canPop: !interceptRootBack,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop || !_isRouteCurrent) return;
        unawaited(_onRootSystemBack());
      },
      child: Scaffold(
        key: _scaffoldKey,
        backgroundColor: _hubBg,
        onDrawerChanged: (_) {
          if (mounted) setState(() {});
        },
        appBar: AppBar(
          backgroundColor: _hubBg,
          foregroundColor: Colors.white,
          iconTheme: const IconThemeData(color: Colors.white),
          title: const Text('Collections'),
          actions: [
            const NotificationBell(),
            IconButton(
              icon: const Icon(Icons.bar_chart_outlined),
              tooltip: 'Statistiques — tableau de bord de ta collection',
              onPressed: _openStats,
            ),
          ],
        ),
        drawer: const MainDrawer(),
        body: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            const SliverToBoxAdapter(child: OfflineBanner()),
            SliverToBoxAdapter(
              child: CenteredContentContainer(
                maxWidth: 1280,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _buildGreeting(accent),
                      const SizedBox(height: 10),
                      _buildSearchAndCollection(accent),
                      if (_searchQuery.trim().isNotEmpty) ...[
                        const SizedBox(height: 10),
                        _buildLiveResults(),
                      ],
                      const SizedBox(height: 18),
                      if (_loadingCounts)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 48),
                          child: Center(child: CircularProgressIndicator()),
                        )
                      else
                        HubCollectionsPanel(
                          tiles: _orderedTiles,
                          ownedCounts: _counts,
                          wishlistCounts: _wishlistCounts,
                          duplicateCounts: _duplicateCounts,
                          customCounts: _customCounts,
                          boardgameExpansionCount: _boardgameExpansionCount,
                          onOpen: _openHubTile,
                          onManage: _openManageCollections,
                          onReorderPopulated: _onReorderPopulated,
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _onRootSystemBack() async {
    if (_scaffoldKey.currentState?.isDrawerOpen ?? false) {
      _scaffoldKey.currentState!.closeDrawer();
      return;
    }
    if (_searchQuery.trim().isNotEmpty || _search.text.trim().isNotEmpty) {
      _search.clear();
      setState(() => _searchQuery = '');
      return;
    }
    if (kIsWeb) return;
    final quit = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Quitter Paloma ?'),
        content: const Text('Fermer l’application maintenant ?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Non'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Oui'),
          ),
        ],
      ),
    );
    if (quit == true && mounted) {
      await SystemNavigator.pop();
    }
  }

  void _openAllCollection({String? query, bool focusSearch = false}) {
    AppHaptics.selection();
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => AllCollectionScreen(
          initialQuery: query,
          autofocusSearch: focusSearch,
        ),
      ),
    ).then((_) => _load());
  }

  Widget _buildGreeting(Color accent) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: _openOwnProfile,
        borderRadius: BorderRadius.circular(16),
        child: Ink(
          padding: const EdgeInsets.fromLTRB(14, 10, 12, 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Color.lerp(const Color(0xFF1C1C22), accent, 0.28)!,
                const Color(0xFF16161B),
              ],
            ),
            border: Border.all(color: Colors.white.withValues(alpha: 0.06)),
          ),
          child: Row(
            children: [
              ProfileAvatar(
                avatarUrl: ProfileCacheService.instance.profile?.avatarUrl,
                accentColorHex:
                    ProfileCacheService.instance.profile?.accentColor,
                fallbackInitial: _username,
                radius: 18,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _greetingText,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        fontSize: 18,
                      ),
                    ),
                    Text(
                      'Quelle collection ouvrir ?',
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.white.withValues(alpha: 0.58),
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.chevron_right_rounded,
                color: Colors.white.withValues(alpha: 0.45),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSearchAndCollection(Color accent) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 720;
        final search = TextField(
          controller: _search,
          onChanged: (v) => setState(() => _searchQuery = v),
          onSubmitted: (v) =>
              _openAllCollection(query: v.trim(), focusSearch: true),
          style: const TextStyle(color: Colors.white),
          cursorColor: accent,
          decoration: InputDecoration(
            isDense: true,
            hintText: 'Rechercher un objet…',
            hintStyle: TextStyle(color: Colors.white.withValues(alpha: 0.45)),
            prefixIcon: Icon(Icons.search, color: accent),
            filled: true,
            fillColor: const Color(0xFF1C1C22),
            suffixIcon: _searchQuery.trim().isEmpty
                ? null
                : IconButton(
                    icon: const Icon(Icons.close, color: Colors.white54),
                    onPressed: () {
                      _search.clear();
                      setState(() => _searchQuery = '');
                    },
                  ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide(
                color: Colors.white.withValues(alpha: 0.08),
              ),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide(
                color: Colors.white.withValues(alpha: 0.08),
              ),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide(color: accent.withValues(alpha: 0.7)),
            ),
          ),
        );
        final pill = _buildAllCollectionPill(accent);
        if (wide) {
          return Row(
            children: [
              Expanded(child: search),
              const SizedBox(width: 10),
              pill,
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            search,
            const SizedBox(height: 8),
            Align(alignment: Alignment.centerLeft, child: pill),
          ],
        );
      },
    );
  }

  Widget _buildAllCollectionPill(Color accent) {
    final total = _ownedShown;
    return Material(
      color: accent.withValues(alpha: 0.16),
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: () => _openAllCollection(),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 10, 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.all_inbox_rounded, size: 16, color: accent),
              const SizedBox(width: 6),
              Text(
                _loadingCounts
                    ? 'Toute ma collection'
                    : 'Toute ma collection · $total objet${total > 1 ? 's' : ''}',
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                ),
              ),
              const SizedBox(width: 2),
              Icon(
                Icons.chevron_right_rounded,
                size: 18,
                color: Colors.white.withValues(alpha: 0.55),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildLiveResults() {
    final hits = _liveSearchHits;
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF16161B),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
      ),
      child: Column(
        children: [
          if (hits.isEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Aucun objet trouvé',
                  style: TextStyle(color: Colors.white.withValues(alpha: 0.55)),
                ),
              ),
            )
          else
            for (final item in hits)
              ListTile(
                dense: true,
                leading: Icon(item.category.icon, color: item.category.color),
                title: Text(
                  item.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white),
                ),
                subtitle: Text(
                  item.category.label,
                  style: TextStyle(color: Colors.white.withValues(alpha: 0.5)),
                ),
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => ItemDetailScreen(item: item),
                    ),
                  ).then((_) => _load());
                },
              ),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: () => _openAllCollection(
                query: _searchQuery.trim(),
                focusSearch: true,
              ),
              child: const Text('Voir tous les résultats'),
            ),
          ),
        ],
      ),
    );
  }
}

class _HubSnapshot {
  final Map<CollectionCategory, int> counts;
  final Map<CollectionCategory, int> groupCounts;
  final Map<CollectionCategory, int> wishlistCounts;
  final Map<CollectionCategory, int> duplicateCounts;
  final int boardgameExpansionCount;
  final Map<String, int> customCounts;
  final List<HubTileEntry> orderedTiles;
  final int ownedShown;
  final List<CollectionItem> searchPool;

  const _HubSnapshot({
    required this.counts,
    required this.groupCounts,
    required this.wishlistCounts,
    required this.duplicateCounts,
    required this.boardgameExpansionCount,
    required this.customCounts,
    required this.orderedTiles,
    required this.ownedShown,
    required this.searchPool,
  });

  static _HubSnapshot? current;
}
