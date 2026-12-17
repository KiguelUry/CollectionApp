import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/book_subcategory.dart';
import '../models/collection_category.dart';
import '../models/collection_group.dart';
import '../models/collection_item.dart';
import '../models/card_subcategory.dart';
import '../models/category_metadata.dart';
import '../models/media_format_ui.dart';
import '../services/boardgame_collection_preferences.dart';
import '../services/collection_display_preferences.dart';
import '../services/bgg_catalog_cache.dart';
import '../services/bgg_service.dart';
import '../services/inventory_service.dart';
import '../coordinators/book_item_add_coordinator.dart';
import '../services/book_catalog_service.dart';
import '../services/card_catalog_service.dart';
import '../services/media_catalog_service.dart';
import '../services/profile_service.dart';
import '../utils/boardgame_expansion_flow.dart';
import '../utils/boardgame_collection_visibility.dart';
import '../utils/boardgame_display.dart';
import '../utils/collection_item_filters.dart';
import '../utils/owned_quantity_index.dart';
import '../services/owned_catalog_index.dart';
import '../utils/debounced_runner.dart';
import '../utils/holder_filter.dart';
import '../utils/whereabouts_persistence.dart';
import '../utils/wishlist_promote.dart';
import '../services/global_play_history_service.dart';
import '../services/collection_change_history_service.dart';
import '../models/collection_view_mode.dart';
import '../models/item_tag.dart';
import '../models/storage_location.dart';
import '../services/item_group_service.dart';
import '../services/boardgame_shelf_sync_service.dart';
import '../services/group_service.dart';
import '../services/household_service.dart';
import '../services/location_service.dart';
import '../services/collection_refresh.dart';
import '../services/tag_service.dart';
import '../widgets/category_collection_tab_pane.dart';
import '../navigation/app_navigation.dart';
import '../widgets/category_collection_header.dart';
import '../widgets/category_collection_shell.dart';
import 'collection_change_history_screen.dart';
import 'community_forum_screen.dart';
import 'global_play_history_screen.dart';
import '../widgets/add_item_manual_dialog.dart';
import '../widgets/add_item_options_dialog.dart';
import '../widgets/bgg_search_dialog.dart';
import '../widgets/book_search_dialog.dart' show showBookSearch;
import '../widgets/card_search_dialog.dart' show showCardSearch;
import '../widgets/media_search_dialog.dart' show showMediaSearch;
import '../widgets/ui/add_option_tile.dart';
import '../models/lego_build_kind.dart';
import '../models/figure_line.dart';
import '../models/miniature_system.dart';
import '../models/perfume_concentration_bucket.dart';
import '../models/sneaker_brand_family.dart';
import '../models/spirit_kind.dart';
import '../models/tech_subcategory.dart';
import '../models/videogame_platform.dart';
import '../services/lego_catalog_service.dart';
import '../services/movie_catalog_service.dart';
import '../services/tmdb_service.dart';
import '../services/videogame_catalog_service.dart';
import '../services/wishlist_suggestion_service.dart';
import 'boardgame/boardgame_discover_screen.dart';
import '../widgets/watch_quick_search_sheet.dart';
import '../services/collection_local_cache.dart';
import '../services/offline_mode.dart';
import '../services/supabase_capacity.dart';
import '../widgets/offline_banner.dart';
import '../utils/catalog_hit_metadata.dart';
import '../widgets/catalog_search_sheet.dart';
import '../widgets/bgg_category_import_prompt.dart';
import '../widgets/collection_import_sheets.dart';
import '../widgets/external_import_prompt.dart';
import '../widgets/letterboxd_import_sheet.dart';
import '../widgets/tcg_csv_import_sheet.dart';
import '../widgets/videogame_platform_picker.dart';
import '../utils/videogame_metadata.dart';
import 'book/book_collection_screen.dart';
import 'book_wishlist_tab.dart';
import 'cards_collection_screen.dart';
import 'lego_build_queue_screen.dart';
import 'lego_collection_screen.dart';
import 'manual_category_hub_screen.dart';
import 'miniature_army_lists_screen.dart';
import 'miniature_paint_queue_screen.dart';
import 'media_catalog_grid_screen.dart';
import 'movie_collection_screen.dart';
import 'movie_watch_queue_screen.dart';
import 'sneaker_rotation_queue_screen.dart';
import 'tech_collection_screen.dart';
import 'tcg/tcg_completion_screen.dart';
import 'tcg/tcg_trade_desk_screen.dart';
import 'videogame_collection_screen.dart';
import 'videogame_play_queue_screen.dart';
import 'videogame_ranking_screen.dart';
import 'watch_collection_screen.dart';

class HomeScreen extends StatefulWidget {
  final CollectionCategory category;
  final String? screenTitle;
  final CardSubcategory? fixedCardSubcategory;
  final MediaFormat? fixedMediaFormat;

  final Color? accentOverride;
  final String? customTypeId;
  final String? customTypeName;
  final LegoBuildKind? fixedLegoKind;
  final TechSubcategory? fixedTechSubcategory;
  final VideogamePlatform? fixedVideogamePlatform;
  final MoviePhysicalFormat? fixedMovieFormat;
  /// Filtre / préremplissage Warhammer (40k, AoS…).
  final MiniatureSystem? fixedMiniatureSystem;
  final SneakerBrandFamily? fixedSneakerBrandFamily;
  final PerfumeConcentrationBucket? fixedPerfumeBucket;
  final SpiritKind? fixedSpiritKind;
  final FigureLine? fixedFigureLine;
  final Map<String, String>? pendingCatalogHit;

  /// Wishlist seule (évite la liste plate collection livres).
  final bool bookWishlistOnly;
  /// Ouvre directement l'onglet Wishlist (films, JV…).
  final bool initialWishlistTab;
  /// Lance le flux d’ajout manuel après le premier frame.
  final bool openAddOnLaunch;

  const HomeScreen({
    super.key,
    required this.category,
    this.screenTitle,
    this.fixedCardSubcategory,
    this.fixedMediaFormat,
    this.accentOverride,
    this.customTypeId,
    this.customTypeName,
    this.fixedLegoKind,
    this.fixedTechSubcategory,
    this.fixedVideogamePlatform,
    this.fixedMovieFormat,
    this.fixedMiniatureSystem,
    this.fixedSneakerBrandFamily,
    this.fixedPerfumeBucket,
    this.fixedSpiritKind,
    this.fixedFigureLine,
    this.pendingCatalogHit,
    this.bookWishlistOnly = false,
    this.initialWishlistTab = false,
    this.openAddOnLaunch = false,
  });

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen>
    with SingleTickerProviderStateMixin {
  final _tagService = TagService();
  late final TabController _tabController;

  late final String _userId;
  List<Map<String, dynamic>> _itemRows = [];
  bool _itemsLoading = true;
  int _enrichGeneration = 0;
  List<CollectionItem>? _enrichedItems;
  CollectionViewMode _viewMode = CollectionViewMode.grid;
  bool _mediaGroupByArtist = false;
  List<StorageLocation> _locations = [];
  List<ItemTag> _tags = [];
  List<CollectionGroup> _groups = [];
  Map<String, String> _groupNamesById = {};
  Set<String> _myGroupIds = {};
  bool _groupsReady = false;
  bool _bggRatingEnrichInFlight = false;
  bool _showOwnedExpansions = false;
  int _gridMobileColumns = 3;
  bool _modifsUnseen = false;
  final _reloadDebounce = DebouncedRunner();
  /// Debounce plus long : évite une tempête de SELECT * après chaque bump.
  static const _reloadDebounceDelay = Duration(milliseconds: 900);

  void _scheduleReloadItemsFromDb() {
    _reloadDebounce.run(
      delay: _reloadDebounceDelay,
      action: () {
        if (!mounted) return;
        unawaited(_reloadItemsFromDb());
      },
    );
  }

  Future<void> _refreshModifsBadge() async {
    if (widget.category != CollectionCategory.boardgame) return;
    final unseen = await CollectionChangeHistoryService.instance.hasUnseen(
      category: CollectionCategory.boardgame,
    );
    if (mounted) setState(() => _modifsUnseen = unseen);
  }

  @override
  void initState() {
    super.initState();
    _tabController = TabController(
      length: 2,
      vsync: this,
      initialIndex: widget.initialWishlistTab ? 1 : 0,
    );
    _userId = Supabase.instance.client.auth.currentUser!.id;
    // Pas de Realtime `.stream()` ici : chaque event relançait un SELECT *
    // (Egress + Log Ingestion). Refresh uniquement via CollectionRefresh.
    CollectionRefresh.instance.addListener(_scheduleReloadItemsFromDb);
    HouseholdService.instance.addListener(_onHouseholdsChanged);
    final cachedRows = CollectionLocalCache.peek(_userId, _cacheScope);
    if (cachedRows != null) {
      _itemRows = _filterAndScopeRows(cachedRows);
      _itemsLoading = false;
      _scheduleEnrich();
    } else {
      unawaited(_restoreFromDiskCache());
    }
    _reloadItemsFromDb();
    _loadFilterData();
    unawaited(_loadGridDisplayPrefs());
    unawaited(_refreshModifsBadge());
    if (widget.pendingCatalogHit != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _openFromCatalogHit(widget.pendingCatalogHit!);
      });
    }
    if (widget.openAddOnLaunch) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_showManualAddFlow());
      });
    }
    if (widget.category == CollectionCategory.boardgame) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        unawaited(_loadBoardgameDisplayPrefs());
        BggCategoryImportPrompt.maybeShow(context);
      });
      _tabController.addListener(_onTabChanged);
    }
  }

  void _onTabChanged() {
    // Pas d'enrichissement prix BGG en arrière-plan (Egress + PATCH en boucle).
  }

  Future<void> _loadGridDisplayPrefs() async {
    await CollectionDisplayPreferences.instance.load();
    if (!mounted) return;
    setState(() {
      _gridMobileColumns =
          CollectionDisplayPreferences.instance.gridMobileColumns;
    });
  }

  Future<void> _loadBoardgameDisplayPrefs() async {
    await BoardgameCollectionPreferences.instance.load();
    if (!mounted) return;
    setState(() {
      _showOwnedExpansions =
          BoardgameCollectionPreferences.instance.showOwnedExpansions;
    });
  }

  List<Map<String, dynamic>> _filterAndScopeRows(
    List<Map<String, dynamic>> rows,
  ) {
    var filtered = _scopeRows(rows);

    if (widget.customTypeId != null) {
      filtered = filtered
          .where((r) => r['subcategory'] == widget.customTypeId)
          .toList();
    }

    if (widget.fixedLegoKind != null) {
      filtered = filtered.where((r) {
        final meta = CategoryMetadata.parse(r['metadata']);
        final kind = meta?['lego_kind']?.toString() ?? 'lego';
        return kind == widget.fixedLegoKind!.dbValue;
      }).toList();
    }

    return filtered;
  }

  Color get _accentColor => widget.accentOverride ?? widget.category.color;

  void _openFromCatalogHit(Map<String, String> hit) async {
    var meta = widget.category == CollectionCategory.media
        ? MediaCatalogService.metadataFromLookup(
            hit,
            widget.fixedMediaFormat ?? MediaFormat.vinyl,
          )
        : metadataFromCatalogHit(hit, widget.category);
    if (widget.fixedLegoKind != null) {
      meta = {...meta, 'lego_kind': widget.fixedLegoKind!.dbValue};
    }
    if (widget.fixedMovieFormat != null) {
      meta = {
        ...meta,
        'physical_format': widget.fixedMovieFormat!.dbValue,
      };
    }
    if (widget.category == CollectionCategory.movie) {
      final tmdbId = hit['tmdb_id']?.trim();
      if (tmdbId != null &&
          tmdbId.isNotEmpty &&
          (meta['director'] == null ||
              meta['director'].toString().trim().isEmpty)) {
        final director = await TmdbService.fetchDirector(tmdbId);
        if (director != null && director.isNotEmpty) {
          meta = {...meta, 'director': director};
        }
        if (!mounted) return;
      }
    }
    if (widget.category == CollectionCategory.videogame) {
      final suggested = VideogamePlatform.inferFromText(hit['platform']);
      final platforms = await showVideogamePlatformPicker(
        context,
        suggested: suggested,
      );
      if (!mounted) return;
      if (platforms != null && platforms.isNotEmpty) {
        meta = metadataWithPlatforms(meta, platforms);
      }
    }
    _showOptionsDialog(
      title: hit['title'] ?? 'Objet',
      imageUrl: hit['image_url']?.isNotEmpty == true ? hit['image_url'] : null,
      metadata: meta,
    );
  }

  @override
  void dispose() {
    if (widget.category == CollectionCategory.boardgame) {
      _tabController.removeListener(_onTabChanged);
    }
    _reloadDebounce.dispose();
    CollectionRefresh.instance.removeListener(_scheduleReloadItemsFromDb);
    HouseholdService.instance.removeListener(_onHouseholdsChanged);
    _tabController.dispose();
    super.dispose();
  }

  bool _externalImportPromptScheduled = false;

  void _onItemRows(List<Map<String, dynamic>> rows) {
    if (!mounted) return;
    setState(() {
      _itemRows = rows;
      _itemsLoading = false;
    });
    _scheduleEnrich();
    _maybePromptExternalImport();
  }

  void _maybePromptExternalImport() {
    if (_externalImportPromptScheduled || !_syncedFromDb) return;
    final cat = widget.category;
    if (cat != CollectionCategory.movie &&
        cat != CollectionCategory.media &&
        cat != CollectionCategory.videogame &&
        cat != CollectionCategory.book) {
      return;
    }
    final scoped = _filterHubScope(_parseItems(_itemRows));
    final hasOwned = scoped.any(
      (item) => !item.isWishlist && isActiveCollectionItem(item),
    );
    _externalImportPromptScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(
        ExternalImportPrompt.maybeShow(
          context,
          category: cat,
          collectionIsEmpty: !hasOwned,
        ),
      );
    });
  }

  String get _cacheScope => 'category:${widget.category.dbValue}';

  bool _syncedFromDb = false;

  Future<void> _restoreFromDiskCache() async {
    final rows = await CollectionLocalCache.read(_userId, _cacheScope);
    if (rows == null || !mounted || _syncedFromDb) return;
    _onItemRows(_filterAndScopeRows(rows));
  }

  Future<void> _reloadItemsFromDb({bool force = false}) async {
    try {
      // GET scoped à la catégorie si le cache global est froid.
      final rows = await InventoryService().fetchRows(
        force: force,
        category: widget.category.dbValue,
      );
      if (!mounted) return;
      _syncedFromDb = true;
      final scoped = _filterAndScopeRows(rows);
      CollectionLocalCache.write(_userId, _cacheScope, scoped);
      OfflineMode.instance.setOnline();
      _onItemRows(scoped);
    } catch (e) {
      final degraded = SupabaseCapacity.markDegraded(e);
      if (!_syncedFromDb) await _restoreFromDiskCache();
      if (mounted) {
        setState(() => _itemsLoading = false);
        if (degraded) SupabaseCapacity.showOfflineSnackIfNeeded(context);
      }
    }
  }

  void _scheduleEnrich() {
    final gen = ++_enrichGeneration;
    final parsed = _parseItems(_itemRows);
    // Prix BGG : uniquement à l'ouverture d'une fiche / puce prix — jamais en lot.
    _tagService.enrichItems(parsed).then((items) {
      if (!mounted || gen != _enrichGeneration) return;
      OwnedCatalogIndex.rebuild(items);
      setState(() => _enrichedItems = items);
    });
  }

  List<CollectionItem> _visibleCollectionItems(List<CollectionItem> scoped) {
    if (widget.category != CollectionCategory.boardgame) return scoped;
    final hydrated = _hydrateExpansionFallbackStats(scoped);
    return hydrated
        .where(
          (item) => !isBoardgameHiddenInGlobalCollection(
            item,
            hydrated,
            showOwnedExpansions: _showOwnedExpansions,
          ),
        )
        .toList();
  }

  List<CollectionItem> _hydrateExpansionFallbackStats(
    List<CollectionItem> items,
  ) {
    final byId = {for (final item in items) item.id: item};
    return items.map((item) {
      if (!item.isExpansion &&
          (item.parentGameId == null || item.parentGameId!.isEmpty)) {
        return item;
      }
      if ((item.minPlayers ?? item.maxPlayers ?? item.playingTime) != null) {
        return item;
      }
      final parentId = item.parentGameId;
      final base = parentId == null ? null : byId[parentId];
      if (base == null) return item;
      return item.copyWith(
        minPlayers: item.minPlayers ?? base.minPlayers,
        maxPlayers: item.maxPlayers ?? base.maxPlayers,
        playingTime: item.playingTime ?? base.playingTime,
      );
    }).toList();
  }

  bool get _addingToWishlist => _tabController.index == 1;

  List<CollectionItem> _parseItems(List<Map<String, dynamic>> rows) {
    return rows.map((json) {
      final item = CollectionItem.fromJson(json);
      final gid = item.groupId;
      if (gid == null) return item;
      final name = _groupNamesById[gid] ?? item.groupName;
      if (name == null || name == item.groupName) return item;
      return item.copyWith(groupName: name);
    }).toList();
  }

  Future<void> _enrichBggRatingsForSort(List<CollectionItem> items) async {
    if (widget.category != CollectionCategory.boardgame) return;
    if (_bggRatingEnrichInFlight) return;

    final missing = items
        .where(
          (i) =>
              parseBggAvgRating(i.metadata?['bgg_avg_rating']) == null &&
              (i.metadata?['bgg_id']?.toString().isNotEmpty ?? false),
        )
        .toList();
    if (missing.isEmpty) return;

    _bggRatingEnrichInFlight = true;
    try {
      final ids = [
        for (final item in missing) item.metadata!['bgg_id'].toString(),
      ];
      final cached = await BggCatalogCache.instance.readManyFresh(
        ids,
        BggCacheKind.details,
      );
      var changed = false;
      for (final item in missing) {
        final bggId = item.metadata!['bgg_id'].toString();
        final raw = cached[bggId];
        if (raw is! Map) continue;
        final rating = parseBggAvgRating(raw['bgg_avg_rating']);
        if (rating == null) continue;
        final meta = Map<String, dynamic>.from(item.metadata ?? {});
        if (parseBggAvgRating(meta['bgg_avg_rating']) != null) continue;
        meta['bgg_avg_rating'] = rating;
        try {
          await Supabase.instance.client
              .from('collection_items')
              .update({'metadata': meta})
              .eq('id', item.id);
        } catch (_) {
          continue;
        }
        InventoryService.patchRow(item.id, (row) => row['metadata'] = meta);
        changed = true;
        if (_enrichedItems != null) {
          final idx = _enrichedItems!.indexWhere((i) => i.id == item.id);
          if (idx >= 0) {
            _enrichedItems![idx] = _enrichedItems![idx].copyWith(
              metadata: meta,
            );
          }
        }
      }
      if (changed && mounted) setState(() {});
    } finally {
      _bggRatingEnrichInFlight = false;
    }
  }

  void _onHouseholdsChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _loadFilterData() async {
    try {
      final results = await Future.wait([
        LocationService().fetchLocations(),
        _tagService.fetchMyTags(),
        GroupService().fetchMyGroups(),
        HouseholdService.instance.ensureLoaded(),
      ]);
      unawaited(HouseholdService.instance.refreshPeers());
      if (mounted) {
        final groups = results[2] as List<CollectionGroup>;
        setState(() {
          _locations = results[0] as List<StorageLocation>;
          _tags = results[1] as List<ItemTag>;
          _groups = groups;
          _groupNamesById = {for (final g in groups) g.id: g.name};
          _myGroupIds = groups.map((g) => g.id).toSet();
          _groupsReady = true;
        });
        _scheduleReloadItemsFromDb();
      }
    } catch (_) {}
  }

  Future<void> _scanIsbnAndAdd() async {
    await BookItemAddCoordinator(context).scanIsbn();
  }

  List<Map<String, dynamic>> _scopeRows(List<Map<String, dynamic>> rows) {
    return rows.where((row) {
      final addedBy = row['added_by'] as String?;
      final locUser = row['location_user_id'] as String?;
      if (addedBy == _userId || locUser == _userId) return true;
      final gid = row['group_id'] as String?;
      if (gid == null || gid.isEmpty) return false;
      // Tant que les groupes ne sont pas connus, on garde les lignes déjà
      // fusionnées (cache ou RLS) pour ne pas masquer un jeu partagé.
      if (!_groupsReady) return true;
      return _myGroupIds.contains(gid);
    }).toList();
  }

  Future<void> _confirmDeleteItem(CollectionItem item) async {
    final uid = Supabase.instance.client.auth.currentUser?.id;
    if (item.isGroupOwned) {
      final isOwner = item.addedBy == uid;
      if (isOwner) {
        final choice = await showDialog<String>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Retirer du groupe ?'),
            content: Text(
              '« ${item.title} » est dans « ${item.groupName ?? 'ce groupe'} ».\n\n'
              'Les autres membres pourront choisir de le garder dans leur collection.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Annuler'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(ctx, 'keep'),
                child: const Text('Retirer du groupe (garder chez moi)'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(ctx, 'delete'),
                style: TextButton.styleFrom(foregroundColor: Colors.red),
                child: const Text('Supprimer définitivement'),
              ),
            ],
          ),
        );
        if (choice == null || !mounted) return;
        await GroupService().removeItemFromGroup(
          itemId: item.id,
          keepForCaller: choice == 'keep',
        );
        if (choice == 'delete') {
          await BoardgameShelfSyncService.instance.purgeItemId(item.id);
        }
      } else {
        final ok = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Retirer du groupe ?'),
            content: Text(
              '« ${item.title} » reviendra dans la collection perso du propriétaire. '
              'Les autres membres pourront aussi choisir de le garder chez eux.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Annuler'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Retirer'),
              ),
            ],
          ),
        );
        if (ok != true || !mounted) return;
        await GroupService().removeItemFromGroup(
          itemId: item.id,
          keepForCaller: true,
        );
      }
      CollectionRefresh.instance.bump();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('« ${item.title} » retiré du groupe')),
      );
      return;
    }

    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Supprimer ?'),
        content: Text(
          item.isWishlist
              ? '« ${item.title} » sera retiré de ta wishlist.'
              : '« ${item.title} » sera retiré de ta collection.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Annuler'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('Supprimer'),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return;

    await CollectionChangeHistoryService.instance.recordDeleted(item);
    if (item.category == CollectionCategory.boardgame) {
      await GlobalPlayHistoryService().archivePlaysFromDeletedItem(item);
    }

    await Supabase.instance.client
        .from('collection_items')
        .delete()
        .eq('id', item.id);
    await BoardgameShelfSyncService.instance.purgeItemId(item.id);
    CollectionRefresh.instance.bump();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('« ${item.title} » supprimé')),
    );
  }

  Future<void> _confirmBulkDeleteItems(List<CollectionItem> items) async {
    for (final item in items) {
      await CollectionChangeHistoryService.instance.recordDeleted(item);
      if (item.category == CollectionCategory.boardgame) {
        await GlobalPlayHistoryService().archivePlaysFromDeletedItem(item);
      }
      await Supabase.instance.client
          .from('collection_items')
          .delete()
          .eq('id', item.id);
      await BoardgameShelfSyncService.instance.purgeItemId(item.id);
    }
    CollectionRefresh.instance.bump();
    if (!mounted) return;
    final count = items.length;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          '$count objet${count > 1 ? 's' : ''} supprimé${count > 1 ? 's' : ''}',
        ),
      ),
    );
  }

  void _onAddPressed() {
    if (widget.category.supportsBggSearch) {
      _showBoardgameAddChooser();
    } else if (widget.category.supportsOpenLibrarySearch) {
      _showBookSearchDialog();
    } else if (widget.category == CollectionCategory.card) {
      _showCardAddChooser();
    } else if (widget.category == CollectionCategory.media) {
      _showMediaAddChooser();
    } else if (widget.category == CollectionCategory.movie) {
      _showMovieAddChooser();
    } else if (widget.category == CollectionCategory.videogame) {
      _showVideogameAddChooser();
    } else if (widget.category == CollectionCategory.lego) {
      _showLegoAddChooser();
    } else if (widget.category == CollectionCategory.watch) {
      _showWatchAddChooser();
    } else {
      _showManualAddFlow();
    }
  }

  void _showCardAddChooser() {
    final fixed = widget.fixedCardSubcategory;
    // « Toutes les cartes » : recherche multi-univers (prefs hub).
    if (fixed == null || !CardCatalogService.supportsSearch(fixed)) {
      _showCardSearchDialog(
        CardSubcategory.pokemon,
        lockUniverse: false,
      );
      return;
    }
    _showCardSearchDialog(fixed, lockUniverse: true);
  }

  void _showCardSearchDialog(
    CardSubcategory sub, {
    bool lockUniverse = true,
  }) {
    showCardSearch(
      context,
      subcategory: sub,
      lockUniverse: lockUniverse,
      onManualEntry: () => _showManualAddFlow(cardSubcategory: sub),
    ).then((card) {
      if (card == null || !mounted) return;
      final rawSub = card['subcategory'] ?? sub.dbValue;
      final used = CardSubcategory.values.firstWhere(
        (s) => s.dbValue == rawSub,
        orElse: () => sub,
      );
      _showOptionsDialog(
        title: card['title']!,
        imageUrl: card['image_url']?.isNotEmpty == true
            ? card['image_url']
            : null,
        subcategory: used.dbValue,
        metadata: CardCatalogService.metadataFromResult(card, used),
      );
    });
  }

  void _showMediaAddChooser() {
    final locked = widget.fixedMediaFormat;
    final format = locked ?? MediaFormat.vinyl;

    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                locked == null ? 'Ajouter un album' : 'Ajouter — ${format.label}',
                style: Theme.of(
                  ctx,
                ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 12),
              if (locked == null) ...[
                for (final f in MediaFormat.values) ...[
                  AddOptionTile(
                    icon: f.icon,
                    color: f.color,
                    title: f.label,
                    subtitle: 'Recherche / scan filtrés ${f.label}',
                    onTap: () {
                      Navigator.pop(ctx);
                      _showMediaSearchDialog(f);
                    },
                  ),
                  const SizedBox(height: 8),
                ],
                AddOptionTile(
                  icon: Icons.search_rounded,
                  color: Colors.teal.shade700,
                  title: 'Tous formats',
                  subtitle: MediaCatalogService.catalogLabel(),
                  onTap: () {
                    Navigator.pop(ctx);
                    _showMediaSearchDialog(MediaFormat.vinyl);
                  },
                ),
                const SizedBox(height: 8),
              ] else
                AddOptionTile(
                  icon: Icons.search_rounded,
                  color: format.color,
                  title: 'Rechercher / scanner',
                  subtitle: MediaCatalogService.catalogLabel(format: format),
                  onTap: () {
                    Navigator.pop(ctx);
                    _showMediaSearchDialog(format);
                  },
                ),
              if (locked != null) const SizedBox(height: 8),
              AddOptionTile(
                icon: Icons.edit_outlined,
                color: format.color,
                title: 'Saisir à la main',
                subtitle: 'Titre, artiste, photo…',
                onTap: () {
                  Navigator.pop(ctx);
                  _showManualAddFlow(mediaFormat: format);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showMediaSearchDialog(MediaFormat format) {
    showMediaSearch(
      context,
      format: format,
      onManualEntry: () => _showManualAddFlow(mediaFormat: format),
    ).then((album) {
      if (album == null || !mounted) return;
      final resolved = MediaCatalogService.resolvedFormat(album, format);
      final meta = MediaCatalogService.metadataFromLookup(album, resolved);
      _showOptionsDialog(
        title: album['title'] ?? '',
        imageUrl: album['image_url']?.isNotEmpty == true
            ? album['image_url']
            : null,
        metadata: meta,
      );
    });
  }

  void _showCatalogAddChooser({
    required String label,
    required Color color,
    required VoidCallback onSearch,
  }) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Ajouter — $label',
                style: Theme.of(
                  ctx,
                ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 12),
              AddOptionTile(
                icon: Icons.search_rounded,
                color: color,
                title: 'Chercher dans le catalogue',
                subtitle: 'Recherche en ligne si clé API',
                onTap: () {
                  Navigator.pop(ctx);
                  onSearch();
                },
              ),
              const SizedBox(height: 8),
              AddOptionTile(
                icon: Icons.edit_outlined,
                color: color,
                title: 'Saisir à la main',
                subtitle: 'Titre, détails, photo…',
                onTap: () {
                  Navigator.pop(ctx);
                  _showManualAddFlow();
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showMovieAddChooser() {
    _showCatalogAddChooser(
      label: widget.screenTitle ?? 'Films',
      color: _accentColor,
      onSearch: () {
        showCatalogSearchSheet(
          context,
          title: 'Rechercher un film (Blu-ray, DVD…)',
          hint: 'Titre du film',
          apiHint: MovieCatalogService.catalogLabel,
          search: MovieCatalogService.search,
          accent: _accentColor,
          onManualEntry: _showManualAddFlow,
        ).then((hit) {
          if (hit != null && mounted) _openFromCatalogHit(hit);
        });
      },
    );
  }

  void _showVideogameAddChooser() {
    _showCatalogAddChooser(
      label: widget.screenTitle ?? 'Jeux vidéo',
      color: _accentColor,
      onSearch: () {
        showCatalogSearchSheet(
          context,
          title: 'Rechercher un jeu',
          hint: 'Nom du jeu',
          apiHint: VideogameCatalogService.catalogLabel,
          search: VideogameCatalogService.search,
          searchError: () => VideogameCatalogService.lastError,
          accent: _accentColor,
          onManualEntry: _showManualAddFlow,
        ).then((hit) {
          if (hit != null && mounted) _openFromCatalogHit(hit);
        });
      },
    );
  }

  void _showLegoAddChooser() {
    _showCatalogAddChooser(
      label: widget.screenTitle ?? 'Lego',
      color: _accentColor,
      onSearch: () {
        showCatalogSearchSheet(
          context,
          title: 'Rechercher un set Lego',
          hint: 'Nom ou n° de set (ex: 75192)',
          apiHint: LegoCatalogService.catalogLabel,
          search: LegoCatalogService.search,
          accent: _accentColor,
          onManualEntry: () =>
              _showManualAddFlow(legoKind: widget.fixedLegoKind),
        ).then((hit) {
          if (hit != null && mounted) _openFromCatalogHit(hit);
        });
      },
    );
  }

  void _showWatchAddChooser() {
    _showCatalogAddChooser(
      label: widget.screenTitle ?? 'Montres',
      color: _accentColor,
      onSearch: () {
        showWatchQuickSearchSheet(
          context,
          accent: _accentColor,
          onManualEntry: _showManualAddFlow,
        ).then((hit) {
          if (hit != null && mounted) _openFromCatalogHit(hit);
        });
      },
    );
  }

  void _showBoardgameAddChooser() {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.search),
              title: const Text('Chercher sur BGG'),
              subtitle: const Text('Recherche complète via BoardGameGeek'),
              onTap: () {
                Navigator.pop(ctx);
                _showBggSearchDialog();
              },
            ),
            ListTile(
              leading: const Icon(Icons.edit_outlined),
              title: const Text('Saisir le nom à la main'),
              subtitle: const Text('Sans recherche BGG'),
              onTap: () {
                Navigator.pop(ctx);
                _showManualAddFlow();
              },
            ),
          ],
        ),
      ),
    );
  }

  void _showBggSearchDialog() {
    showDialog(
      context: context,
      builder: (dialogContext) => BggSearchDialog(
        onGameSelected: (bggGame) {
          // Garde la recherche ouverte dessous → flèche retour y revient.
          _prepareBggAdd(bggGame, fromSearch: true);
        },
        onManualAdd: kIsWeb
            ? () {
                Navigator.pop(dialogContext);
                _showManualAddFlow();
              }
            : null,
      ),
    );
  }

  Future<void> _prepareBggAdd(
    Map<String, String> bggGame, {
    bool fromSearch = false,
  }) async {
    if (!mounted) return;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => const PopScope(
        canPop: false,
        child: AlertDialog(
          content: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircularProgressIndicator(),
              SizedBox(width: 20),
              Flexible(child: Text('Chargement des infos BGG…')),
            ],
          ),
        ),
      ),
    );

    final bggId = bggGame['id']!;
    final details = await BggService.getGameFullDetails(bggId);
    final photos = bggId.isEmpty
        ? const <BggGalleryPhoto>[]
        : await BggService.fetchCommunityGallery(bggId);

    if (!mounted) return;
    Navigator.pop(context); // ferme le loader

    final detailTitle = details?['title']?.toString().trim() ?? '';
    final searchTitle = bggGame['title']?.trim() ?? '';
    final title = (detailTitle.isNotEmpty &&
            detailTitle.toLowerCase() != 'sans titre')
        ? detailTitle
        : (searchTitle.isNotEmpty ? searchTitle : detailTitle);

    _showOptionsDialog(
      title: title,
      bggId: bggId,
      imageUrl: (details?['image_url'] as String?) ?? bggGame['image_url'],
      bggDetails: details,
      photos: photos,
      showBackToSearch: fromSearch,
      closesTwoDialogs: fromSearch,
    );
  }

  void _showBookSearchDialog() {
    final books = BookItemAddCoordinator(context);
    showBookSearch(
      context,
      onManualEntry: _showManualAddFlow,
      onQuickAddVolume: books.quickAddVolume,
      onBookSelected: (book, subcategory) async {
        var filled = book;
        if (subcategory == BookSubcategory.manga) {
          filled = await BookCatalogService.fillMangaYearIfMissing(book);
        }
        if (!mounted) return;
        _showOptionsDialog(
          title: filled['title']!,
          imageUrl: filled['image_url']!.isEmpty ? null : filled['image_url'],
          subcategory: subcategory.dbValue,
          metadata: BookCatalogService.metadataFromLookup(filled),
          closesTwoDialogs: true,
        );
      },
    );
  }

  List<CollectionItem> _filterHubScope(List<CollectionItem> items) {
    final cardSub = widget.fixedCardSubcategory;
    if (cardSub != null) {
      return items.where((i) => i.subcategory == cardSub.dbValue).toList();
    }
    final mediaFmt = widget.fixedMediaFormat;
    if (mediaFmt != null) {
      return items
          .where((i) => i.metadata?['format']?.toString() == mediaFmt.dbValue)
          .toList();
    }
    final legoKind = widget.fixedLegoKind;
    if (legoKind != null) {
      return items.where((i) {
        final k = i.metadata?['lego_kind']?.toString() ?? 'lego';
        return k == legoKind.dbValue;
      }).toList();
    }
    final techSub = widget.fixedTechSubcategory;
    if (techSub != null) {
      return items.where((i) => i.subcategory == techSub.dbValue).toList();
    }
    final vgPlatform = widget.fixedVideogamePlatform;
    if (vgPlatform != null) {
      return items
          .where((i) => itemMatchesVideogamePlatform(i.metadata, vgPlatform))
          .toList();
    }
    final movieFmt = widget.fixedMovieFormat;
    if (movieFmt != null) {
      return items.where((i) {
        final raw = i.metadata?['physical_format']?.toString();
        return MoviePhysicalFormat.fromDbValue(raw) == movieFmt;
      }).toList();
    }
    final miniSys = widget.fixedMiniatureSystem;
    if (miniSys != null) {
      return items.where((i) => i.subcategory == miniSys.dbValue).toList();
    }
    final sneakerFam = widget.fixedSneakerBrandFamily;
    if (sneakerFam != null) {
      return items
          .where(
            (i) => SneakerBrandFamily.matches(
              i.metadata?['brand']?.toString(),
              sneakerFam,
            ),
          )
          .toList();
    }
    final perfumeBucket = widget.fixedPerfumeBucket;
    if (perfumeBucket != null) {
      return items
          .where(
            (i) => PerfumeConcentrationBucket.matches(
              i.metadata?['concentration']?.toString(),
              perfumeBucket,
            ),
          )
          .toList();
    }
    final spiritKind = widget.fixedSpiritKind;
    if (spiritKind != null) {
      return items.where((i) => i.subcategory == spiritKind.dbValue).toList();
    }
    final figureLine = widget.fixedFigureLine;
    if (figureLine != null) {
      return items.where((i) => i.subcategory == figureLine.dbValue).toList();
    }
    return items;
  }

  Future<void> _showManualAddFlow({
    CardSubcategory? cardSubcategory,
    MediaFormat? mediaFormat,
    LegoBuildKind? legoKind,
    TechSubcategory? techSubcategory,
  }) async {
    final draft = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (context) => AddItemManualDialog(
        categoryLabel: widget.screenTitle ?? widget.category.label,
        category: widget.category,
        initialCardSubcategory: cardSubcategory ?? widget.fixedCardSubcategory,
        initialMediaFormat: mediaFormat ?? widget.fixedMediaFormat,
        initialLegoKind: legoKind ?? widget.fixedLegoKind,
        initialMiniatureSystem: widget.fixedMiniatureSystem,
        initialTechSubcategory: techSubcategory ?? widget.fixedTechSubcategory,
        initialSneakerBrandFamily: widget.fixedSneakerBrandFamily,
        initialPerfumeBucket: widget.fixedPerfumeBucket,
        initialSpiritKind: widget.fixedSpiritKind,
        initialFigureLine: widget.fixedFigureLine,
        lockSubcategory:
            widget.fixedCardSubcategory != null ||
            widget.fixedMediaFormat != null ||
            widget.fixedLegoKind != null ||
            widget.fixedTechSubcategory != null ||
            widget.fixedMiniatureSystem != null ||
            widget.fixedSneakerBrandFamily != null ||
            widget.fixedPerfumeBucket != null ||
            widget.fixedSpiritKind != null ||
            widget.fixedFigureLine != null,
      ),
    );
    if (draft == null || !mounted) return;

    _showOptionsDialog(
      title: draft['title'] as String,
      imageUrl: draft['image_url'] as String?,
      subcategory: draft['subcategory'] as String?,
      metadata: draft['metadata'] as Map<String, dynamic>?,
    );
  }

  void _showOptionsDialog({
    required String title,
    String? imageUrl,
    String? subcategory,
    Map<String, dynamic>? metadata,
    String? bggId,
    Map<String, dynamic>? bggDetails,
    List<BggGalleryPhoto>? photos,
    bool showBackToSearch = false,
    bool closesTwoDialogs = false,
  }) {
    final year = bggDetails?['year_published'] is int
        ? bggDetails!['year_published'] as int
        : int.tryParse('${bggDetails?['year_published'] ?? ''}');
    final minP = bggDetails?['min_players'] is int
        ? bggDetails!['min_players'] as int
        : int.tryParse('${bggDetails?['min_players'] ?? ''}');
    final maxP = bggDetails?['max_players'] is int
        ? bggDetails!['max_players'] as int
        : int.tryParse('${bggDetails?['max_players'] ?? ''}');
    final playingTime = _positivePlayingTime(bggDetails?['playing_time']);
    final desc = bggDetails?['bgg_description']?.toString() ??
        bggDetails?['bgg_short_description']?.toString();
    final avg = parseBggAvgRating(bggDetails?['bgg_avg_rating']);
    // Matériel communauté seulement — pas les bgg_gallery_urls (boîte).
    final seedPhotos = <BggGalleryPhoto>[...?photos];

    showDialog(
      context: context,
      builder: (dialogContext) => AddItemOptionsDialog(
        itemTitle: title,
        itemImageUrl: imageUrl,
        defaultWishlist: _addingToWishlist,
        bggId: bggId,
        bggAvgRating: avg,
        yearPublished: year,
        minPlayers: minP,
        maxPlayers: maxP,
        playingTime: playingTime,
        description: desc,
        photos: seedPhotos.isEmpty ? null : seedPhotos,
        showBackButton: showBackToSearch,
        showCrowdfundingSearch:
            year != null && year > DateTime.now().year,
        onBack: showBackToSearch
            ? () => Navigator.pop(dialogContext)
            : null,
        onConfirm: (options) async {
          await _handleSave(
            dialogContext: dialogContext,
            title: title,
            options: options,
            imageUrl: imageUrl,
            subcategory: subcategory,
            metadata: metadata,
            bggId: bggId,
            bggDetails: bggDetails,
            closesTwoDialogs: closesTwoDialogs,
          );
        },
      ),
    );
  }

  Future<void> _insertCollectionItem({
    required CollectionItem item,
    required String userId,
    required AddItemOptions options,
  }) async {
    final client = Supabase.instance.client;
    final payload = buildCollectionItemInsertPayload(
      item: item,
      addedBy: userId,
      isWishlist: options.isWishlist,
      holderLabel: options.holderLabel,
      defaultUserId: userId,
    );
    final inserted = await client
        .from('collection_items')
        .insert(payload)
        .select(InventoryService.hubSelect)
        .single();
    final savedItem = CollectionItem.fromJson(
      Map<String, dynamic>.from(inserted as Map),
    );
    await CollectionChangeHistoryService.instance.recordAdded(savedItem);
    final groupId = options.groupId;
    if (groupId != null && groupId.isNotEmpty && !options.isWishlist) {
      final saved = savedItem.copyWith(
        metadata: Map<String, dynamic>.from(
          payload['metadata'] as Map? ?? {},
        ),
        locationUserId: payload['location_user_id'] as String?,
        groupId: groupId,
      );
      await ItemGroupService().syncItemGroupsWithItem(saved, [groupId]);
    }
  }

  Future<void> _handleSave({
    required BuildContext dialogContext,
    required String title,
    required AddItemOptions options,
    String? imageUrl,
    String? subcategory,
    Map<String, dynamic>? metadata,
    String? bggId,
    Map<String, dynamic>? bggDetails,
    bool closesTwoDialogs = false,
  }) async {
    final client = Supabase.instance.client;
    final userId = client.auth.currentUser!.id;

    String? resolvedImageUrl = imageUrl;
    int? resolvedMin;
    int? resolvedMax;
    int? resolvedTime;

    try {
      await ProfileService().ensureCurrentUserProfile();

      if (bggDetails != null) {
        resolvedImageUrl =
            (bggDetails['image_url'] as String?) ?? resolvedImageUrl;
        resolvedMin = bggDetails['min_players'] as int?;
        resolvedMax = bggDetails['max_players'] as int?;
        resolvedTime = _positivePlayingTime(bggDetails['playing_time']);
      } else if (bggId != null) {
        final details = await BggService.getGameFullDetails(bggId);
        resolvedImageUrl =
            (details?['image_url'] as String?) ?? resolvedImageUrl;
        resolvedMin = details?['min_players'] as int?;
        resolvedMax = details?['max_players'] as int?;
        resolvedTime = _positivePlayingTime(details?['playing_time']);
      }

      final resolvedSub = widget.customTypeId ?? subcategory;
      final existing = await findDuplicateRow(
        title: title,
        categoryDb: widget.category.dbValue,
        isWishlist: options.isWishlist,
        subcategory: resolvedSub,
        groupId: options.groupId,
        bggId: bggId,
      );
      if (!mounted) return;
      var message = '« $title » ajouté';
      if (existing != null && options.isWishlist) {
        message = 'Déjà dans ta wishlist';
      } else if (existing != null) {
        final baseQty = (existing['quantity'] as int?) ?? 1;
        final newQty = baseQty + options.quantity;
        await client
            .from('collection_items')
            .update({'quantity': newQty})
            .eq('id', existing['id']);
        message = 'Quantité mise à jour ($newQty)';
        CollectionRefresh.instance.bump();
      } else {
        final meta = Map<String, dynamic>.from(metadata ?? {});
        if (bggId != null) meta['bgg_id'] = bggId;
        if (bggDetails != null) {
          for (final key in [
            'year_published',
            'min_age',
            'bgg_categories',
            'bgg_is_expansion',
            'base_game_bgg_id',
            'base_game_title',
            'bgg_short_description',
            'bgg_avg_rating',
            'bgg_best_players',
            'bgg_gallery_urls',
          ]) {
            final v = bggDetails[key];
            if (v != null) meta[key] = v;
          }
        }
        if (widget.fixedLegoKind != null && !meta.containsKey('lego_kind')) {
          meta['lego_kind'] = widget.fixedLegoKind!.dbValue;
        }
        if (widget.fixedTechSubcategory != null && subcategory == null) {
          subcategory = widget.fixedTechSubcategory!.dbValue;
        }
        if (widget.customTypeName != null) {
          meta['custom_type_name'] = widget.customTypeName;
        }

        if (widget.category == CollectionCategory.boardgame &&
            bggId != null &&
            !options.isWishlist) {
          if (!mounted) return;
          final expansionMsg = await insertBoardgameWithExpansionRules(
            context: context,
            title: title,
            bggId: bggId,
            bggDetails: bggDetails,
            imageUrl: resolvedImageUrl,
            isWishlist: false,
            quantity: options.quantity,
            locationId: options.locationId,
            groupId: options.groupId,
            locationUserId: options.locationUserId,
            minPlayers: resolvedMin,
            maxPlayers: resolvedMax,
            playingTime: resolvedTime,
          );
          if (expansionMsg != null) {
            message = expansionMsg;
          } else {
            final item = CollectionItem(
              id: '',
              title: title.trim(),
              category: widget.category,
              subcategory: resolvedSub,
              metadata: meta.isEmpty ? null : meta,
              imageUrl: resolvedImageUrl,
              isWishlist: options.isWishlist,
              quantity: options.quantity,
              locationId: options.locationId,
              groupId: options.groupId,
              locationUserId: options.isWishlist
                  ? null
                  : options.locationUserId,
              minPlayers: resolvedMin,
              maxPlayers: resolvedMax,
              playingTime: resolvedTime,
            );

            await _insertCollectionItem(
              item: item,
              userId: userId,
              options: options,
            );
          }
        } else {
          final item = CollectionItem(
            id: '',
            title: title.trim(),
            category: widget.category,
            subcategory: resolvedSub,
            metadata: meta.isEmpty ? null : meta,
            imageUrl: resolvedImageUrl,
            isWishlist: options.isWishlist,
            quantity: options.quantity,
            locationId: options.locationId,
            groupId: options.groupId,
            locationUserId: options.isWishlist ? null : options.locationUserId,
            minPlayers: resolvedMin,
            maxPlayers: resolvedMax,
            playingTime: resolvedTime,
          );

          await _insertCollectionItem(
            item: item,
            userId: userId,
            options: options,
          );
        }
        if (options.isWishlist) {
          message = '« $title » ajouté à la wishlist';
        } else {
          final removedWishlist =
              await consumeWishlistDuplicateForCollectionAdd(
            title: title,
            categoryDb: widget.category.dbValue,
            bggId: bggId,
            subcategory: resolvedSub,
          );
          if (removedWishlist) {
            message =
                'Ajouté à ta collection et retiré de ta wishlist !';
          }
        }
      }

      CollectionRefresh.instance.bump();

      if (!mounted) return;
      if (!dialogContext.mounted) return;
      Navigator.pop(dialogContext);
      if (closesTwoDialogs && context.mounted && Navigator.canPop(context)) {
        Navigator.pop(context);
      }
      if (!context.mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message)));
    } on PostgrestException catch (e) {
      if (mounted) {
        final msg = ProfileService.isMissingProfileFk(e)
            ? ProfileService.missingProfileUserMessage()
            : 'Impossible d\'ajouter : $e';
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(msg)));
      }
      rethrow;
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Impossible d\'ajouter : $e')));
      }
      rethrow;
    }
  }

  Color get _onAccent {
    final c = _accentColor;
    return c.computeLuminance() > 0.55 ? Colors.black87 : Colors.white;
  }

  IconData get _collectionViewIcon {
    if (_viewMode == CollectionViewMode.list) return Icons.view_list_rounded;
    if (_gridMobileColumns == 2) return Icons.grid_view_rounded;
    return Icons.view_compact_rounded;
  }

  String get _collectionViewTooltip {
    if (_viewMode == CollectionViewMode.list) return 'Vue liste · passer en grille';
    if (_gridMobileColumns == 2) {
      return 'Grille large · passer en grille dense';
    }
    return 'Grille dense · passer en liste';
  }

  Future<void> _cycleCollectionView() async {
    if (_viewMode == CollectionViewMode.list) {
      await CollectionDisplayPreferences.instance.setGridMobileColumns(2);
      if (!mounted) return;
      setState(() {
        _viewMode = CollectionViewMode.grid;
        _gridMobileColumns = 2;
      });
      return;
    }
    if (_gridMobileColumns <= 2) {
      await CollectionDisplayPreferences.instance.setGridMobileColumns(3);
      if (!mounted) return;
      setState(() => _gridMobileColumns = 3);
      return;
    }
    setState(() => _viewMode = CollectionViewMode.list);
  }

  List<Widget> get _headerActions => [
    IconButton(
      icon: Icon(_collectionViewIcon, color: _onAccent),
      tooltip: _collectionViewTooltip,
      onPressed: _cycleCollectionView,
    ),
    if (widget.category.supportsOpenLibrarySearch)
      IconButton(
        icon: Icon(Icons.qr_code_scanner_rounded, color: _onAccent),
        tooltip: 'Scanner ISBN',
        onPressed: _scanIsbnAndAdd,
      ),
  ];

  double _headerPreferredHeight(BuildContext context, {required bool compact}) {
    // Sur web : pas de padding.top (évite la bande verte vide).
    final top = kIsWeb ? 0.0 : MediaQuery.paddingOf(context).top;
    final width = MediaQuery.sizeOf(context).width;
    final actions = _quickActions();
    final showHome = !AppNavigation.isOnCollectionsHome(context);
    final hasToolbar =
        showHome || actions.isNotEmpty || _headerActions.isNotEmpty;
    return top +
        CategoryCollectionHeader.contentHeight(
          maxWidth: width,
          compact: compact,
          quickActionCount: actions.length,
          hasToolbar: hasToolbar,
        );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.category == CollectionCategory.book) {
      if (widget.bookWishlistOnly) {
        return Scaffold(
          appBar: AppBar(
            title: Text(widget.screenTitle ?? 'Wishlist Livres'),
            backgroundColor: _accentColor,
            foregroundColor: _onAccent,
          ),
          body: const BookWishlistTab(),
        );
      }
      return const BookCollectionScreen();
    }

    final title = widget.screenTitle ?? widget.category.label;

    return Scaffold(
      floatingActionButton: FloatingActionButton(
        onPressed: _onAddPressed,
        backgroundColor: _accentColor,
        foregroundColor: _onAccent,
        tooltip: 'Ajouter',
        child: const Icon(Icons.add_rounded),
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.endFloat,
      body: Column(
        children: [
          const OfflineBanner(),
          Expanded(
            child: NestedScrollView(
              floatHeaderSlivers: false,
              headerSliverBuilder: (context, innerBoxIsScrolled) {
                return [
                  SliverAppBar(
                    floating: false,
                    snap: false,
                    pinned: true,
                    // primary:false — le SafeArea du header gère déjà le notch.
                    primary: false,
                    forceElevated: innerBoxIsScrolled,
                    automaticallyImplyLeading: false,
                    backgroundColor: _accentColor,
                    elevation: 0,
                    scrolledUnderElevation: 0,
                    toolbarHeight: 0,
                    bottom: PreferredSize(
                      preferredSize: Size.fromHeight(
                        _headerPreferredHeight(
                          context,
                          compact: innerBoxIsScrolled,
                        ),
                      ),
                      child: CategoryCollectionHeader(
                        category: widget.category,
                        title: title,
                        tabController: _tabController,
                        accentOverride: widget.accentOverride,
                        quickActions: _quickActions(),
                        titleActions: _titleActions(),
                        extraActions: _headerActions,
                        compactActions: innerBoxIsScrolled,
                      ),
                    ),
                  ),
                ];
              },
              body: _itemsLoading && _enrichedItems == null
                  ? const Center(child: CircularProgressIndicator())
                  : _buildCollectionTabs(),
            ),
          ),
        ],
      ),
    );
  }

  List<CategoryQuickAction> _titleActions() {
    if (widget.category != CollectionCategory.boardgame) return const [];
    return [
      CategoryQuickAction(
        label: 'Modifications récentes',
        icon: Icons.restore_rounded,
        showBadge: _modifsUnseen,
        onTap: () async {
          await Navigator.push(
            context,
            MaterialPageRoute(
              builder: (ctx) => const CollectionChangeHistoryScreen(
                category: CollectionCategory.boardgame,
              ),
            ),
          );
          if (mounted) {
            setState(() => _modifsUnseen = false);
          }
        },
      ),
    ];
  }

  List<CategoryQuickAction> _quickActions() {
    final actions = switch (widget.category) {
      CollectionCategory.boardgame => [
        CategoryQuickAction(
          label: 'Découvrir',
          icon: Icons.auto_awesome,
          onTap: () {
            final owned = _filterHubScope(_parseItems(_itemRows))
                .where((i) => !i.isWishlist && !i.isSold)
                .toList();
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => BoardgameDiscoverScreen(owned: owned),
              ),
            );
          },
        ),
        CategoryQuickAction(
          label: 'Parties',
          icon: Icons.history_edu,
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (ctx) => const GlobalPlayHistoryScreen(),
            ),
          ),
        ),
        CategoryQuickAction(
          label: 'Forum',
          icon: Icons.public,
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (ctx) => const CommunityForumScreen(),
            ),
          ),
        ),
      ],
      CollectionCategory.book => [
        CategoryQuickAction(
          label: 'Rechercher',
          icon: Icons.menu_book_rounded,
          onTap: _showBookSearchDialog,
        ),
        CategoryQuickAction(
          label: 'Scan ISBN',
          icon: Icons.qr_code_scanner_rounded,
          onTap: _scanIsbnAndAdd,
        ),
        CategoryQuickAction(
          label: 'Import AniList',
          icon: Icons.download_rounded,
          onTap: () => showAnilistImportSheet(context),
        ),
      ],
      CollectionCategory.card => [
        CategoryQuickAction(
          label: 'Découvrir',
          icon: Icons.auto_awesome,
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const CardsCollectionScreen()),
          ),
        ),
        CategoryQuickAction(
          label: 'Chercher une carte',
          icon: Icons.search_rounded,
          onTap: _showCardAddChooser,
        ),
        CategoryQuickAction(
          label: 'Complétion',
          icon: Icons.pie_chart_outline_rounded,
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const TcgCompletionScreen()),
          ),
        ),
        CategoryQuickAction(
          label: 'Desiderata',
          icon: Icons.swap_horiz_rounded,
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const TcgTradeDeskScreen()),
          ),
        ),
        CategoryQuickAction(
          label: 'Import CSV',
          icon: Icons.upload_file_rounded,
          onTap: () => showTcgCsvImportSheet(context),
        ),
      ],
      CollectionCategory.media => [
        CategoryQuickAction(
          label: 'Découvrir',
          icon: Icons.auto_awesome,
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => const MediaCatalogGridScreen(
                source: MediaCatalogSource.discover,
                title: 'Découvrir des albums',
              ),
            ),
          ),
        ),
        CategoryQuickAction(
          label: 'Chercher / scanner',
          icon: Icons.album_rounded,
          onTap: _showMediaAddChooser,
        ),
        CategoryQuickAction(
          label: 'Import Discogs',
          icon: Icons.download_rounded,
          onTap: () => showDiscogsImportSheet(context),
        ),
      ],
      CollectionCategory.movie => [
        CategoryQuickAction(
          label: 'Découvrir',
          icon: Icons.auto_awesome,
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const MovieCollectionScreen()),
          ),
        ),
        CategoryQuickAction(
          label: 'Chercher',
          icon: Icons.search_rounded,
          onTap: _showMovieAddChooser,
        ),
        CategoryQuickAction(
          label: 'À voir',
          icon: Icons.visibility_outlined,
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const MovieWatchQueueScreen()),
          ),
        ),
        CategoryQuickAction(
          label: 'Import Letterboxd',
          icon: Icons.upload_file_rounded,
          onTap: () => showLetterboxdImportSheet(context),
        ),
      ],
      CollectionCategory.videogame => [
        CategoryQuickAction(
          label: 'Découvrir',
          icon: Icons.auto_awesome,
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => const VideogameCollectionScreen(),
            ),
          ),
        ),
        CategoryQuickAction(
          label: 'Chercher',
          icon: Icons.search_rounded,
          onTap: _showVideogameAddChooser,
        ),
        CategoryQuickAction(
          label: 'À jouer',
          icon: Icons.playlist_play_rounded,
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => const VideogamePlayQueueScreen(),
            ),
          ),
        ),
        CategoryQuickAction(
          label: 'Import Steam',
          icon: Icons.download_rounded,
          onTap: () => showSteamImportSheet(context),
        ),
        CategoryQuickAction(
          label: 'Classement',
          icon: Icons.emoji_events_rounded,
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => const VideogameRankingScreen(),
              ),
            );
          },
        ),
      ],
      CollectionCategory.lego => [
        CategoryQuickAction(
          label: 'Découvrir',
          icon: Icons.auto_awesome,
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const LegoCollectionScreen()),
          ),
        ),
        CategoryQuickAction(
          label: 'Chercher un set',
          icon: Icons.search_rounded,
          onTap: _showLegoAddChooser,
        ),
        CategoryQuickAction(
          label: 'À monter',
          icon: Icons.handyman_outlined,
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const LegoBuildQueueScreen()),
          ),
        ),
      ],
      CollectionCategory.watch => [
        CategoryQuickAction(
          label: 'Découvrir',
          icon: Icons.auto_awesome,
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const WatchCollectionScreen()),
          ),
        ),
        CategoryQuickAction(
          label: 'Chercher',
          icon: Icons.search_rounded,
          onTap: _showWatchAddChooser,
        ),
      ],
      CollectionCategory.tech => [
        CategoryQuickAction(
          label: 'Découvrir',
          icon: Icons.auto_awesome,
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const TechCollectionScreen()),
          ),
        ),
        CategoryQuickAction(
          label: 'Ajouter',
          icon: Icons.add_rounded,
          onTap: _showManualAddFlow,
        ),
      ],
      CollectionCategory.miniature => [
        CategoryQuickAction(
          label: 'Découvrir',
          icon: Icons.auto_awesome,
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => const ManualCategoryHubScreen(
                category: CollectionCategory.miniature,
              ),
            ),
          ),
        ),
        CategoryQuickAction(
          label: 'Ajouter',
          icon: Icons.add_rounded,
          onTap: _showManualAddFlow,
        ),
        CategoryQuickAction(
          label: 'À peindre',
          icon: Icons.brush_outlined,
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => const MiniaturePaintQueueScreen(),
            ),
          ),
        ),
        CategoryQuickAction(
          label: 'Armées',
          icon: Icons.military_tech_outlined,
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => const MiniatureArmyListsScreen(),
            ),
          ),
        ),
      ],
      CollectionCategory.sneaker => [
        CategoryQuickAction(
          label: 'Découvrir',
          icon: Icons.auto_awesome,
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => const ManualCategoryHubScreen(
                category: CollectionCategory.sneaker,
              ),
            ),
          ),
        ),
        CategoryQuickAction(
          label: 'Ajouter',
          icon: Icons.add_rounded,
          onTap: _showManualAddFlow,
        ),
        CategoryQuickAction(
          label: 'Rotation',
          icon: Icons.directions_walk_outlined,
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => const SneakerRotationQueueScreen(),
            ),
          ),
        ),
      ],
      CollectionCategory.perfume ||
      CollectionCategory.spirit ||
      CollectionCategory.figure =>
        [
          CategoryQuickAction(
            label: 'Découvrir',
            icon: Icons.auto_awesome,
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => ManualCategoryHubScreen(category: widget.category),
              ),
            ),
          ),
          CategoryQuickAction(
            label: 'Ajouter',
            icon: Icons.add_rounded,
            onTap: _showManualAddFlow,
          ),
        ],
      _ => const <CategoryQuickAction>[],
    };
    // Pas d’entrée « Doublons » ici : trop confus à côté de Découvrir / Parties.
    // Nettoyage dispo après un import (prompt) + menu drawer « Doublons d’import ».
    return actions;
  }

  List<CategoryEmptyAction> _emptyImportActions() {
    return switch (widget.category) {
      CollectionCategory.movie => [
        CategoryEmptyAction(
          label: 'Import Letterboxd',
          icon: Icons.upload_file_rounded,
          onPressed: () => showLetterboxdImportSheet(context),
        ),
        CategoryEmptyAction(
          label: 'Chercher un film',
          icon: Icons.search_rounded,
          onPressed: _showMovieAddChooser,
        ),
      ],
      CollectionCategory.media => [
        CategoryEmptyAction(
          label: 'Import Discogs',
          icon: Icons.download_rounded,
          onPressed: () => showDiscogsImportSheet(context),
        ),
        CategoryEmptyAction(
          label: 'Chercher / scanner',
          icon: Icons.album_rounded,
          onPressed: _showMediaAddChooser,
        ),
      ],
      CollectionCategory.videogame => [
        CategoryEmptyAction(
          label: 'Import Steam',
          icon: Icons.download_rounded,
          onPressed: () => showSteamImportSheet(context),
        ),
        CategoryEmptyAction(
          label: 'Chercher un jeu',
          icon: Icons.search_rounded,
          onPressed: _showVideogameAddChooser,
        ),
      ],
      CollectionCategory.book => [
        CategoryEmptyAction(
          label: 'Import AniList',
          icon: Icons.download_rounded,
          onPressed: () => showAnilistImportSheet(context),
        ),
        CategoryEmptyAction(
          label: 'Rechercher',
          icon: Icons.menu_book_rounded,
          onPressed: _showBookSearchDialog,
        ),
      ],
      CollectionCategory.card => [
        CategoryEmptyAction(
          label: 'Import CSV',
          icon: Icons.upload_file_rounded,
          onPressed: () => showTcgCsvImportSheet(context),
        ),
        CategoryEmptyAction(
          label: 'Chercher une carte',
          icon: Icons.search_rounded,
          onPressed: _showCardAddChooser,
        ),
      ],
      _ => const <CategoryEmptyAction>[],
    };
  }

  Map<String, int> _groupActivityCounts(List<CollectionItem> items) {
    final counts = <String, int>{};
    for (final item in items) {
      final extra = item.metadata?['group_ids'];
      if (extra is List) {
        for (final raw in extra) {
          final id = raw.toString();
          if (id.isNotEmpty) counts[id] = (counts[id] ?? 0) + 1;
        }
      }
      final gid = item.groupId;
      if (gid != null && gid.isNotEmpty) {
        counts[gid] = (counts[gid] ?? 0) + 1;
      }
    }
    return counts;
  }

  List<CollectionItem>? _derivedCacheSource;
  Map<String, int> _collectionGroupActivity = const {};
  Map<String, int> _wishlistGroupActivity = const {};
  List<HolderFilterOption> _collectionHolderOptions = const [];

  void _syncDerivedCaches(
    List<CollectionItem> collection,
    List<CollectionItem> wishlist,
  ) {
    final source = _enrichedItems;
    if (identical(_derivedCacheSource, source)) return;
    _derivedCacheSource = source;
    if (widget.category == CollectionCategory.boardgame) {
      _collectionGroupActivity = _groupActivityCounts(collection);
      _wishlistGroupActivity = _groupActivityCounts(wishlist);
      _collectionHolderOptions = buildHolderFilterOptions(collection);
    } else {
      _collectionGroupActivity = const {};
      _wishlistGroupActivity = const {};
      _collectionHolderOptions = const [];
    }
  }

  Widget _buildCollectionTabs() {
    final allItems = _enrichedItems ?? _parseItems(_itemRows);
    final scoped = _filterHubScope(allItems);
    final rawCollection = scoped
        .where((item) => !item.isWishlist && isActiveCollectionItem(item))
        .toList();
    final collection = _visibleCollectionItems(rawCollection);
    final wishlist = scoped.where((item) => item.isWishlist).toList();
    final ownedIndex = buildOwnedQuantityIndex(scoped);
    _syncDerivedCaches(collection, wishlist);

    return TabBarView(
      controller: _tabController,
      children: [
        CategoryCollectionTabPane(
          category: widget.category,
          fixedCardSubcategory: widget.fixedCardSubcategory,
          items: collection,
          ownedQuantityIndex: ownedIndex,
          groupActivityCounts: _collectionGroupActivity,
          holderFilterOptions: _collectionHolderOptions,
          groupNamesById: _groupNamesById,
          boardgameGroups: _groups,
          locations: _locations,
          tags: _tags,
          viewMode: _viewMode,
          mediaGroupByArtist: _mediaGroupByArtist,
          onMediaGroupByArtistChanged: (v) =>
              setState(() => _mediaGroupByArtist = v),
          emptyHint:
              'Ta collection est vide ici. Commence par chercher un titre, '
              'ou importe ce que tu as déjà ailleurs.',
          emptyActions: _emptyImportActions(),
          showFocusFilter: true,
          showLocationFilter: widget.category != CollectionCategory.boardgame,
          showTagFilter: widget.category != CollectionCategory.boardgame,
          enableBulkSelection: true,
          currentUserId: _userId,
          onReload: _reloadItemsFromDb,
          onDeleteItem: _confirmDeleteItem,
          onBulkDeleteItems: _confirmBulkDeleteItems,
          onBggRatingSortEnrich: widget.category == CollectionCategory.boardgame
              ? () => _enrichBggRatingsForSort(
                  _filterHubScope(_parseItems(_itemRows)),
                )
              : null,
          showExpansionVisibilityToggle:
              widget.category == CollectionCategory.boardgame,
          showOwnedExpansions: _showOwnedExpansions,
          onShowOwnedExpansionsChanged: (v) async {
            await BoardgameCollectionPreferences.instance
                .setShowOwnedExpansions(v);
            if (!mounted) return;
            setState(() => _showOwnedExpansions = v);
          },
          gridMobileColumns: _gridMobileColumns,
        ),
        CategoryCollectionTabPane(
          category: widget.category,
          fixedCardSubcategory: widget.fixedCardSubcategory,
          items: wishlist,
          ownedQuantityIndex: ownedIndex,
          groupActivityCounts: _wishlistGroupActivity,
          holderFilterOptions: const [],
          groupNamesById: _groupNamesById,
          boardgameGroups: _groups,
          locations: _locations,
          tags: _tags,
          viewMode: _viewMode,
          mediaGroupByArtist: _mediaGroupByArtist,
          onMediaGroupByArtistChanged: (v) =>
              setState(() => _mediaGroupByArtist = v),
          emptyHint:
              'Rien en wishlist pour cette catégorie. '
              'Ajoute une idée ci-dessous, ou cherche un titre.',
          emptyActions: _emptyImportActions(),
          showFocusFilter: true,
          showLocationFilter: widget.category != CollectionCategory.boardgame,
          showTagFilter: widget.category != CollectionCategory.boardgame,
          showWishlistSuggestions: WishlistSuggestionService.supports(
            widget.category,
          ),
          enableBulkSelection: true,
          defaultWishlistMineFilter: true,
          currentUserId: _userId,
          onReload: _reloadItemsFromDb,
          onDeleteItem: _confirmDeleteItem,
          onBulkDeleteItems: _confirmBulkDeleteItems,
          showWishlistSortOptions:
              widget.category == CollectionCategory.boardgame,
          gridMobileColumns: _gridMobileColumns,
        ),
      ],
    );
  }
}

int? _positivePlayingTime(dynamic value) {
  if (value is int) return value > 0 ? value : null;
  final parsed = int.tryParse('$value');
  return parsed != null && parsed > 0 ? parsed : null;
}
