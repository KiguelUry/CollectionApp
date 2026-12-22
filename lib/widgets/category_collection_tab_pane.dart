import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollCacheExtent;
import 'package:flutter/services.dart';

import '../models/card_subcategory.dart';
import '../models/category_metadata.dart';
import '../models/collection_category.dart';
import '../models/media_format_ui.dart';
import '../models/collection_group.dart';
import '../models/collection_item.dart';
import '../models/collection_list_filters.dart';
import '../models/collection_view_mode.dart';
import '../models/item_tag.dart';
import '../models/storage_location.dart';
import '../screens/home_screen.dart';
import '../screens/item_detail_screen.dart';
import '../screens/media_artist_albums_screen.dart';
import '../utils/boardgame_genres.dart';
import '../utils/videogame_metadata.dart';
import '../utils/card_item_metadata.dart';
import '../utils/collection_count_label.dart';
import '../utils/collection_grid_grouper.dart';
import '../utils/collection_grid_layout.dart';
import '../utils/holder_filter.dart';
import '../utils/owned_quantity_index.dart';
import '../utils/tcg_rarity_order.dart';
import '../services/friend_loan_lookup.dart';
import '../utils/friend_catalog_match.dart';
import '../utils/media_friend_ownership.dart';
import '../utils/app_page_route.dart';
import 'media_friends_who_have.dart';
import 'collection_filter_bar.dart';
import 'collection_item_list_tile.dart';
import 'collection_item_tile.dart';
import 'cover_preview_sheet.dart';
import 'wishlist_suggestions_banner.dart';
import 'bulk_selection_actions_sheet.dart';

class CategoryEmptyAction {
  final String label;
  final IconData icon;
  final VoidCallback onPressed;

  const CategoryEmptyAction({
    required this.label,
    required this.icon,
    required this.onPressed,
  });
}

/// Onglet Collection ou Wishlist isolé (filtres locaux → moins de rebuilds).
class CategoryCollectionTabPane extends StatefulWidget {
  final CollectionCategory category;
  final CardSubcategory? fixedCardSubcategory;
  final List<CollectionItem> items;
  final Map<String, int> ownedQuantityIndex;
  final Map<String, int> groupActivityCounts;
  final List<HolderFilterOption> holderFilterOptions;
  final Map<String, String> groupNamesById;
  final List<CollectionGroup> boardgameGroups;
  final List<StorageLocation> locations;
  final List<ItemTag> tags;
  final CollectionViewMode viewMode;
  final bool mediaGroupByArtist;
  final ValueChanged<bool> onMediaGroupByArtistChanged;
  final String emptyHint;
  /// Actions optionnelles sous l’état vide (ex. import Letterboxd).
  final List<CategoryEmptyAction> emptyActions;
  final bool showFocusFilter;
  final bool showLocationFilter;
  final bool showTagFilter;
  final bool showWishlistSuggestions;
  final bool enableBulkSelection;
  final bool defaultWishlistMineFilter;
  final String? currentUserId;
  final Future<void> Function() onReload;
  final Future<void> Function(CollectionItem item) onDeleteItem;
  final Future<void> Function(List<CollectionItem> items)? onBulkDeleteItems;
  final VoidCallback? onBggRatingSortEnrich;
  final bool showExpansionVisibilityToggle;
  final bool showOwnedExpansions;
  final ValueChanged<bool>? onShowOwnedExpansionsChanged;
  final bool showWishlistSortOptions;

  /// Colonnes grille mobile (2 ou 3).
  final int gridMobileColumns;

  const CategoryCollectionTabPane({
    super.key,
    required this.category,
    this.fixedCardSubcategory,
    required this.items,
    required this.ownedQuantityIndex,
    required this.groupActivityCounts,
    required this.holderFilterOptions,
    required this.groupNamesById,
    required this.boardgameGroups,
    required this.locations,
    required this.tags,
    required this.viewMode,
    required this.mediaGroupByArtist,
    required this.onMediaGroupByArtistChanged,
    required this.emptyHint,
    this.emptyActions = const [],
    required this.onReload,
    required this.onDeleteItem,
    this.showFocusFilter = true,
    this.showLocationFilter = true,
    this.showTagFilter = true,
    this.showWishlistSuggestions = false,
    this.enableBulkSelection = false,
    this.defaultWishlistMineFilter = false,
    this.currentUserId,
    this.onBulkDeleteItems,
    this.onBggRatingSortEnrich,
    this.showExpansionVisibilityToggle = false,
    this.showOwnedExpansions = false,
    this.onShowOwnedExpansionsChanged,
    this.showWishlistSortOptions = false,
    this.gridMobileColumns = 3,
  });

  @override
  State<CategoryCollectionTabPane> createState() =>
      _CategoryCollectionTabPaneState();
}

class _CategoryCollectionTabPaneState extends State<CategoryCollectionTabPane>
    with AutomaticKeepAliveClientMixin {
  late CollectionListFilters _filters;
  final _searchController = TextEditingController();
  bool _selectionMode = false;
  final Set<String> _selectedIds = {};
  final Map<String, GlobalKey> _tileKeys = {};
  String? _highlightItemId;
  Timer? _highlightTimer;

  /// Cache du regroupement (évite le recalcul à chaque rebuild scroll).
  List<GroupedCollectionItem>? _cachedGrouped;
  List<CollectionItem>? _groupedSourceRef;

  /// Fenêtre UI : évite de monter des milliers de tuiles d’un coup.
  static const _pageSize = 72;
  int _visibleCount = _pageSize;
  MediaFormat? _mediaFormatFilter;
  List<FriendCatalogHit> _friendCatalog = [];

  bool get _socialWishlistPane =>
      widget.showWishlistSuggestions &&
      (widget.category == CollectionCategory.videogame ||
          widget.category == CollectionCategory.movie);

  @override
  void initState() {
    super.initState();
    _filters = widget.defaultWishlistMineFilter && widget.currentUserId != null
        ? CollectionListFilters(
            wishlistMineOnly: true,
            wishlistMineUserId: widget.currentUserId,
            // Coups de cœur / prioritaires en haut de la wishlist.
            sort: CollectionSort.favoritesFirst,
          )
        : CollectionListFilters();
    if (_socialWishlistPane) {
      unawaited(_loadFriendCatalog());
    }
  }

  Future<void> _loadFriendCatalog() async {
    try {
      final catalog = await FriendLoanLookup().visibleCatalog();
      if (!mounted) return;
      setState(() => _friendCatalog = catalog);
    } catch (_) {
      if (!mounted) return;
      setState(() => _friendCatalog = []);
    }
  }

  @override
  bool get wantKeepAlive => true;

  @override
  void didUpdateWidget(covariant CategoryCollectionTabPane oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.items, widget.items) ||
        oldWidget.category != widget.category) {
      _invalidateFilterCache();
    }
  }

  void _invalidateFilterCache() {
    _cachedGrouped = null;
    _groupedSourceRef = null;
    _visibleCount = _pageSize;
    final owned = _ownedMediaFormats();
    if (_mediaFormatFilter != null &&
        !owned.contains(_mediaFormatFilter)) {
      _mediaFormatFilter = null;
    }
  }

  /// Formats réellement présents en collection (hors wishlist).
  List<MediaFormat> _ownedMediaFormats() {
    final found = <MediaFormat>{};
    for (final item in widget.items) {
      if (item.isWishlist) continue;
      found.add(
        MediaFormat.fromDbValue(item.metadata?['format']?.toString()),
      );
    }
    return [
      for (final f in MediaFormat.values)
        if (found.contains(f)) f,
    ];
  }

  List<CollectionItem> _filteredItems() {
    var filtered = _filters.apply(widget.items);
    final fmt = _mediaFormatFilter;
    if (fmt != null && widget.category == CollectionCategory.media) {
      filtered = filtered
          .where((i) => i.metadata?['format']?.toString() == fmt.dbValue)
          .toList();
    }
    _cachedGrouped = null;
    _groupedSourceRef = null;
    return filtered;
  }

  List<GroupedCollectionItem> _groupedEntries(List<CollectionItem> filtered) {
    if (_cachedGrouped != null && identical(_groupedSourceRef, filtered)) {
      return _cachedGrouped!;
    }
    final grouped = CollectionGridGrouper.group(filtered);
    _cachedGrouped = grouped;
    _groupedSourceRef = filtered;
    return grouped;
  }

  @override
  void dispose() {
    _highlightTimer?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _focusExpansionBase(CollectionItem base) async {
    _tileKeys.putIfAbsent(base.id, GlobalKey.new);
    setState(() => _highlightItemId = base.id);
    _highlightTimer?.cancel();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = _tileKeys[base.id]?.currentContext;
      if (ctx != null && ctx.mounted) {
        Scrollable.ensureVisible(
          ctx,
          duration: const Duration(milliseconds: 480),
          curve: Curves.easeInOutCubic,
          alignment: 0.2,
        );
      }
    });
    _highlightTimer = Timer(const Duration(milliseconds: 2400), () {
      if (mounted) setState(() => _highlightItemId = null);
    });
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Extension de « ${base.title} »'),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  String _countLabel(
    List<CollectionItem> items,
    List<CollectionItem> filtered,
  ) {
    if (filtered.length != items.length) {
      return '${filtered.length} sur ${items.length}';
    }
    final inGroup = items.where((i) => i.isGroupOwned).length;
    return formatCollectionCountLabel(total: items.length, inGroup: inGroup);
  }

  void _exitSelectionMode() {
    setState(() {
      _selectionMode = false;
      _selectedIds.clear();
      _tileKeys.clear();
    });
  }

  void _enterSelectionWith(String itemId) {
    HapticFeedback.selectionClick();
    setState(() {
      _selectionMode = true;
      _selectedIds.add(itemId);
    });
  }

  void _toggleSelection(String itemId) {
    setState(() {
      if (_selectedIds.contains(itemId)) {
        _selectedIds.remove(itemId);
      } else {
        _selectedIds.add(itemId);
      }
    });
  }

  List<FriendCatalogHit> _friendHitsFor(CollectionItem item) {
    if (!_socialWishlistPane || !item.isWishlist) return const [];
    return friendsWhoOwnItem(item, _friendCatalog);
  }

  String? _friendBadgeFor(CollectionItem item) =>
      friendWhoHaveBadgeLabel(_friendHitsFor(item));

  void _selectAll(List<CollectionItem> filtered) {
    for (final item in filtered) {
      _selectedIds.add(item.id);
    }
  }

  List<CollectionItem> _selectedItems(List<CollectionItem> filtered) =>
      filtered.where((i) => _selectedIds.contains(i.id)).toList();

  Future<void> _openBulkActions(List<CollectionItem> filtered) async {
    final selected = _selectedItems(filtered);
    if (selected.isEmpty) return;
    final action = await showBulkSelectionActionsSheet(
      context,
      selected: selected,
      groups: widget.boardgameGroups,
      groupActivityCounts: widget.groupActivityCounts,
      onDelete: (_) => _bulkDeleteSelected(filtered),
    );
    if (!mounted || action == null) return;
    if (action == BulkSelectionAction.delete) return;
    _exitSelectionMode();
    await widget.onReload();
  }

  Future<void> _bulkDeleteSelected(List<CollectionItem> filtered) async {
    final selected = _selectedItems(filtered);
    if (selected.isEmpty) return;
    final count = selected.length;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Supprimer $count objet${count > 1 ? 's' : ''} ?'),
        content: Text(
          count == 1
              ? '« ${selected.first.title} » sera retiré de ta liste.'
              : '$count objets seront retirés de ta liste.',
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

    if (widget.onBulkDeleteItems != null) {
      await widget.onBulkDeleteItems!(selected);
    } else {
      for (final item in selected) {
        await widget.onDeleteItem(item);
      }
    }
    if (mounted) {
      _exitSelectionMode();
      await widget.onReload();
    }
  }

  Future<void> _showCardTileMenu(CollectionItem item) async {
    final action = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.open_in_new_rounded),
              title: const Text('Ouvrir la fiche'),
              onTap: () => Navigator.pop(ctx, 'open'),
            ),
            if (widget.enableBulkSelection)
              ListTile(
                leading: const Icon(Icons.checklist_rounded),
                title: const Text('Sélectionner'),
                onTap: () => Navigator.pop(ctx, 'select'),
              ),
            ListTile(
              leading: Icon(Icons.delete_outline, color: Colors.red.shade400),
              title: Text(
                'Supprimer',
                style: TextStyle(color: Colors.red.shade400),
              ),
              onTap: () => Navigator.pop(ctx, 'delete'),
            ),
          ],
        ),
      ),
    );
    if (!mounted || action == null) return;
    if (action == 'open') {
      await Navigator.push(
        context,
        appPageRoute(
          builder: (context) => ItemDetailScreen(item: item),
        ),
      );
      if (!mounted) return;
      return;
    }
    if (action == 'select') {
      _enterSelectionWith(item.id);
      return;
    }
    if (action == 'delete') {
      await widget.onDeleteItem(item);
      if (!mounted) return;
    }
  }

  Widget? _buildBulkSelectionBar(List<CollectionItem> filtered) {
    if (!widget.enableBulkSelection) return null;
    final allSelected =
        filtered.isNotEmpty &&
        filtered.every((i) => _selectedIds.contains(i.id));
    if (!_selectionMode) return null;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${_selectedIds.length} sélectionné${_selectedIds.length > 1 ? 's' : ''}',
                  style: TextStyle(
                    fontSize: 13,
                    color: Colors.grey.shade800,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.1,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              TextButton(
                onPressed: () => setState(() {
                  if (allSelected) {
                    _selectedIds.clear();
                  } else {
                    _selectAll(filtered);
                  }
                }),
                child: Text(allSelected ? 'Tout désél.' : 'Tout sélect.'),
              ),
              TextButton(
                onPressed: _exitSelectionMode,
                child: const Text('✕ Annuler'),
              ),
            ],
          ),
          FilledButton.tonalIcon(
            onPressed: _selectedIds.isEmpty
                ? null
                : () => _openBulkActions(filtered),
            icon: const Icon(Icons.bolt_rounded, size: 18),
            label: const Text('Actions groupées'),
          ),
        ],
      ),
    );
  }

  Widget _wrapSelectable(Widget child, String itemId) {
    if (!_selectionMode) return child;
    final selected = _selectedIds.contains(itemId);
    final primary = Theme.of(context).colorScheme.primary;
    return Stack(
      children: [
        child,
        Positioned(
          top: 4,
          left: 4,
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: () => _toggleSelection(itemId),
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: Icon(
                  selected ? Icons.circle : Icons.circle_outlined,
                  size: 22,
                  color: selected ? primary : Colors.white,
                  shadows: const [
                    Shadow(color: Colors.black54, blurRadius: 4),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildTile({
    required CollectionItem item,
    required int totalQuantity,
    required bool showDuplicateBadge,
    required Map<String, int> ownedIndex,
    required Map<String, int> groupActivity,
    required bool isGrid,
  }) {
    final trackKeys =
        widget.category == CollectionCategory.boardgame && !_selectionMode;
    if (_selectionMode || trackKeys) {
      _tileKeys.putIfAbsent(item.id, GlobalKey.new);
    }

    final expansionFocus = trackKeys ? _focusExpansionBase : null;

    final isMedia = widget.category == CollectionCategory.media;
    final tile = isGrid
        ? CollectionItemTile(
            key: ValueKey(item.id),
            item: item,
            category: widget.category,
            totalQuantity: totalQuantity,
            ownedQuantity: ownedQuantityFor(item, ownedIndex),
            showDuplicateBadge: showDuplicateBadge,
            compactCover: !isMedia,
            showFavoriteHeart: !_selectionMode,
            groupNamesById: widget.groupNamesById,
            boardgameQuickEditGroups:
                (widget.category == CollectionCategory.boardgame ||
                        widget.category == CollectionCategory.media) &&
                    !_selectionMode
                ? widget.boardgameGroups
                : null,
            groupActivityCounts: groupActivity,
            onExpansionBaseFocus: expansionFocus,
            friendOwnerBadge: _friendBadgeFor(item),
            onFriendOwnerBadgeTap: _friendHitsFor(item).isEmpty
                ? null
                : () => showMediaFriendsSheet(context, _friendHitsFor(item)),
            onMediaFormatTap: isMedia && !_selectionMode
                ? () {
                    final fmt = MediaFormat.fromDbValue(
                      item.metadata?['format']?.toString(),
                    );
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => HomeScreen(
                          category: CollectionCategory.media,
                          screenTitle: fmt.label,
                          fixedMediaFormat: fmt,
                        ),
                      ),
                    );
                  }
                : null,
            onDelete: _selectionMode ||
                    isMedia ||
                    widget.category == CollectionCategory.card
                ? null
                : () => widget.onDeleteItem(item),
            onTap: _selectionMode
                ? () => _toggleSelection(item.id)
                : () => Navigator.push(
                    context,
                    appPageRoute(
                      builder: (context) => ItemDetailScreen(
                        item: item.copyWith(quantity: totalQuantity),
                        ownedQuantity: ownedQuantityFor(item, ownedIndex),
                      ),
                    ),
                  ),
            onLongPress: _selectionMode
                ? null
                : widget.category == CollectionCategory.card
                ? () => _showCardTileMenu(item)
                : widget.enableBulkSelection
                ? () => _enterSelectionWith(item.id)
                : item.imageUrl != null && item.imageUrl!.trim().isNotEmpty
                ? () => showCoverPreview(
                    context,
                    imageUrl: item.imageUrl,
                    title: item.title,
                    bookCover: widget.category == CollectionCategory.book,
                  )
                : null,
            onSecondaryTap: !_selectionMode &&
                    widget.category == CollectionCategory.card
                ? () => _showCardTileMenu(item)
                : null,
          )
        : CollectionItemListTile(
            key: ValueKey(item.id),
            item: item,
            category: widget.category,
            totalQuantity: totalQuantity,
            ownedQuantity: ownedQuantityFor(item, ownedIndex),
            boardgameQuickEditGroups:
                (widget.category == CollectionCategory.boardgame ||
                        widget.category == CollectionCategory.media) &&
                    !_selectionMode
                ? widget.boardgameGroups
                : null,
            groupActivityCounts: groupActivity,
            onExpansionBaseFocus: expansionFocus,
            onDelete: _selectionMode ? null : () => widget.onDeleteItem(item),
            onLongPress: _selectionMode || !widget.enableBulkSelection
                ? null
                : () => _enterSelectionWith(item.id),
            onTap: _selectionMode
                ? () => _toggleSelection(item.id)
                : () => Navigator.push(
                    context,
                    appPageRoute(
                      builder: (context) => ItemDetailScreen(
                        item: item.copyWith(quantity: totalQuantity),
                        ownedQuantity: ownedQuantityFor(item, ownedIndex),
                      ),
                    ),
                  ),
          );

    Widget keyed = (_selectionMode || trackKeys)
        ? KeyedSubtree(key: _tileKeys[item.id], child: tile)
        : tile;

    if (_highlightItemId == item.id) {
      keyed = AnimatedContainer(
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOut,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.blueGrey.shade400, width: 2.5),
          boxShadow: [
            BoxShadow(
              color: Colors.blueGrey.withValues(alpha: 0.35),
              blurRadius: 14,
              spreadRadius: 1,
            ),
          ],
        ),
        child: keyed,
      );
    }

    return _wrapSelectable(keyed, item.id);
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final items = widget.items;
    final filtered = _filteredItems();
    final countLabel = _countLabel(items, filtered);
    final groupOptions =
        widget.groupNamesById.entries
            .map((e) => GroupFilterOption(id: e.key, label: e.value))
            .toList()
          ..sort(
            (a, b) => a.label.toLowerCase().compareTo(b.label.toLowerCase()),
          );

    final cardSubcategoryOptions =
        widget.category == CollectionCategory.card &&
            widget.fixedCardSubcategory == null
        ? distinctCardSubcategories(items)
        : const <CardSubcategory>[];
    final selectedUniverse =
        widget.fixedCardSubcategory?.dbValue ??
        (_filters.cardSubcategories.length == 1
            ? _filters.cardSubcategories.first
            : null);
    final universeSub = selectedUniverse != null
        ? CardSubcategory.fromDbValue(selectedUniverse)
        : null;
    final universeScoped = selectedUniverse != null
        ? items
            .where((i) => i.cardSubcategory?.dbValue == selectedUniverse)
            .toList()
        : items;
    final cardRarityOptions =
        widget.category == CollectionCategory.card && universeSub != null
        ? sortRarityLabels(
            distinctCardRarities(universeScoped).toList(),
            universeSub,
          )
        : const <String>[];
    final pokemonTypeOptions =
        widget.category == CollectionCategory.card &&
            universeSub == CardSubcategory.pokemon
        ? (distinctPokemonTypes(universeScoped).toList()
            ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase())))
        : const <String>[];

    final filterBar = CollectionFilterBar(
      filters: _filters,
      onChanged: (f) {
        _invalidateFilterCache();
        setState(() {
          _filters = f;
          _visibleCount = _pageSize;
        });
        if (widget.category == CollectionCategory.boardgame &&
            f.sort == CollectionSort.bggRatingDesc) {
          widget.onBggRatingSortEnrich?.call();
        }
      },
      searchController: _searchController,
      locations: widget.locations,
      tags: widget.tags,
      showFocusFilter: widget.showFocusFilter,
      showLocationFilter: widget.showLocationFilter,
      showTagFilter: widget.showTagFilter,
      showBoardgameGenreFilter: widget.category == CollectionCategory.boardgame,
      boardgameGenres: widget.category == CollectionCategory.boardgame
          ? distinctBoardgameGenres(items)
          : const [],
      showVideogamePlatformFilter:
          widget.category == CollectionCategory.videogame,
      videogamePlatformOptions:
          widget.category == CollectionCategory.videogame
              ? distinctVideogamePlatformsInCollection(items)
              : const [],
      showCardFilter: false,
      showCardSubcategoryFilter: cardSubcategoryOptions.isNotEmpty,
      showCardUniverseDetailFilters: universeSub != null,
      cardRarities: cardRarityOptions,
      pokemonTypes: pokemonTypeOptions,
      cardSubcategoryOptions: cardSubcategoryOptions,
      groupOptions: groupOptions,
      holderFilterOptions: widget.category == CollectionCategory.boardgame
          ? widget.holderFilterOptions
          : const [],
      useHolderLocationFilter: widget.category == CollectionCategory.boardgame,
      showWishlistMineToggle: widget.defaultWishlistMineFilter,
      showExpansionVisibilityToggle: widget.showExpansionVisibilityToggle,
      showOwnedExpansions: widget.showOwnedExpansions,
      onShowOwnedExpansionsChanged: widget.onShowOwnedExpansionsChanged,
      showWishlistSortOptions: widget.showWishlistSortOptions,
      defaultSort: widget.defaultWishlistMineFilter
          ? CollectionSort.favoritesFirst
          : CollectionSort.titleAsc,
      onRandomPick: widget.category == CollectionCategory.boardgame
          ? () {
              final pool = filtered.where((i) => !i.isExpansion).toList();
              if (pool.isEmpty) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Aucun jeu à tirer avec ces filtres'),
                  ),
                );
                return;
              }
              pool.shuffle();
              final pick = pool.first;
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text('🎲 ${pick.title}'),
                  action: SnackBarAction(
                    label: 'Ouvrir',
                    onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => ItemDetailScreen(item: pick),
                      ),
                    ),
                  ),
                ),
              );
            }
          : null,
      trailing: widget.enableBulkSelection && !_selectionMode
          ? IconButton(
              key: const ValueKey('bulk_selection_toggle'),
              tooltip: 'Sélection multiple (ou appui long sur un objet)',
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.checklist_rounded, size: 22),
              onPressed: () => setState(() => _selectionMode = true),
            )
          : null,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.showWishlistSuggestions &&
            widget.category != CollectionCategory.media)
          WishlistSuggestionsBanner(category: widget.category),
        if (widget.category == CollectionCategory.media)
          _mediaFormatFilterBar(),
        if (widget.category == CollectionCategory.card &&
            widget.fixedCardSubcategory == null &&
            cardSubcategoryOptions.isNotEmpty)
          _cardUniverseFilterBar(cardSubcategoryOptions, items),
        ?_buildBulkSelectionBar(filtered),
        Expanded(
          child: RefreshIndicator(
            onRefresh: widget.onReload,
            child: CustomScrollView(
              physics: const AlwaysScrollableScrollPhysics(
                parent: ClampingScrollPhysics(),
              ),
              scrollCacheExtent: const ScrollCacheExtent.pixels(400),
              slivers: [
                SliverAppBar(
                  floating: false,
                  snap: false,
                  pinned: true,
                  primary: false,
                  automaticallyImplyLeading: false,
                  toolbarHeight: 0,
                  backgroundColor: Theme.of(
                    context,
                  ).colorScheme.surfaceContainerLowest,
                  elevation: 0,
                  scrolledUnderElevation: 0,
                  bottom: PreferredSize(
                    // GSM : recherche sur sa propre ligne → barre plus haute.
                    preferredSize: Size.fromHeight(
                      MediaQuery.sizeOf(context).width < 520 ? 108 : 64,
                    ),
                    child: filterBar,
                  ),
                ),
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 2,
                    ),
                    child: Text(
                      countLabel,
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.grey.shade600,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ),
                if (filtered.isEmpty)
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: _emptyState(),
                  )
                else if (widget.category == CollectionCategory.media &&
                    widget.mediaGroupByArtist)
                  ..._mediaArtistSlivers(filtered)
                else if (widget.viewMode == CollectionViewMode.grid)
                  ..._buildGridSlivers(filtered)
                else
                  ..._buildListSlivers(filtered),
                if (widget.showWishlistSuggestions &&
                    widget.category == CollectionCategory.media)
                  SliverToBoxAdapter(
                    child: WishlistSuggestionsBanner(
                      category: widget.category,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  List<Widget> _mediaArtistSlivers(List<CollectionItem> items) {
    final byArtist = <String, List<CollectionItem>>{};
    for (final item in items) {
      final raw = item.metadata?['artist']?.toString().trim();
      final key = raw != null && raw.isNotEmpty ? raw : 'Artiste inconnu';
      byArtist.putIfAbsent(key, () => []).add(item);
    }
    final artists = byArtist.keys.toList()
      ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));

    return [
      SliverList.separated(
        itemCount: artists.length,
        separatorBuilder: (_, _) => const Divider(height: 1),
        itemBuilder: (context, index) {
          final name = artists[index];
          final albums = byArtist[name]!;
          return ListTile(
            leading: CircleAvatar(
              backgroundColor: widget.category.color.withValues(alpha: 0.2),
              child: Icon(Icons.person, color: widget.category.color),
            ),
            title: Text(
              name,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            subtitle: Text(
              '${albums.length} album${albums.length > 1 ? 's' : ''}',
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (ctx) =>
                    MediaArtistAlbumsScreen(artist: name, items: albums),
              ),
            ),
          );
        },
      ),
    ];
  }

  Widget _emptyState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.inventory_2_outlined,
              size: 48,
              color: Colors.grey.shade400,
            ),
            const SizedBox(height: 12),
            Text(
              widget.emptyHint,
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.grey.shade600),
            ),
            if (widget.emptyActions.isNotEmpty &&
                !_filters.hasActiveFilters) ...[
              const SizedBox(height: 16),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.center,
                children: [
                  for (final action in widget.emptyActions)
                    OutlinedButton.icon(
                      onPressed: action.onPressed,
                      icon: Icon(action.icon, size: 18),
                      label: Text(action.label),
                    ),
                ],
              ),
            ],
            if (_filters.hasActiveFilters) ...[
              const SizedBox(height: 12),
              TextButton(
                onPressed: () {
                  _invalidateFilterCache();
                  setState(() {
                    _filters =
                        widget.defaultWishlistMineFilter &&
                            widget.currentUserId != null
                        ? CollectionListFilters(
                            wishlistMineOnly: true,
                            wishlistMineUserId: widget.currentUserId,
                          )
                        : CollectionListFilters();
                    _searchController.clear();
                  });
                },
                child: const Text('Réinitialiser les filtres'),
              ),
            ],
          ],
        ),
      ),
    );
  }

  List<Widget> _buildGridSlivers(List<CollectionItem> items) {
    final grouped = _groupedEntries(items);
    final shown = grouped.take(_visibleCount).toList();
    final remaining = grouped.length - shown.length;
    final ownedIndex = widget.ownedQuantityIndex;
    final groupActivity = widget.groupActivityCounts;
    final mobileCols = widget.category == CollectionCategory.media
        ? CollectionGridLayout.mediaMobileColumns(
            context,
            widget.gridMobileColumns,
          )
        : widget.category == CollectionCategory.card
        ? CollectionGridLayout.tcgMobileColumns(
            context,
            widget.gridMobileColumns,
          )
        : widget.gridMobileColumns.clamp(2, 3);

    return [
      SliverPadding(
        padding: EdgeInsets.fromLTRB(12, 12, 12, remaining > 0 ? 8 : 88),
        sliver: SliverGrid(
          gridDelegate: CollectionGridLayout.collectionDelegate(
            context,
            widget.category,
            mobileColumns: mobileCols,
          ),
          delegate: SliverChildBuilderDelegate(
            (context, index) {
              final entry = shown[index];
              return _buildTile(
                item: entry.item,
                totalQuantity: entry.totalQuantity,
                showDuplicateBadge: entry.hasDuplicates,
                ownedIndex: ownedIndex,
                groupActivity: groupActivity,
                isGrid: true,
              );
            },
            childCount: shown.length,
            // Ne pas geler le chargement initial des images (Web).
            addAutomaticKeepAlives: false,
          ),
        ),
      ),
      if (remaining > 0) _loadMoreSliver(remaining),
    ];
  }

  List<Widget> _buildListSlivers(List<CollectionItem> items) {
    final grouped = _groupedEntries(items);
    final shown = grouped.take(_visibleCount).toList();
    final remaining = grouped.length - shown.length;
    final ownedIndex = widget.ownedQuantityIndex;
    final groupActivity = widget.groupActivityCounts;

    return [
      SliverPadding(
        padding: EdgeInsets.only(bottom: remaining > 0 ? 8 : 88),
        sliver: SliverList(
          delegate: SliverChildBuilderDelegate(
            (context, index) {
              final entry = shown[index];
              return _buildTile(
                item: entry.item,
                totalQuantity: entry.totalQuantity,
                showDuplicateBadge: entry.hasDuplicates,
                ownedIndex: ownedIndex,
                groupActivity: groupActivity,
                isGrid: false,
              );
            },
            childCount: shown.length,
            addAutomaticKeepAlives: false,
          ),
        ),
      ),
      if (remaining > 0) _loadMoreSliver(remaining),
    ];
  }

  Widget _cardUniverseFilterBar(
    List<CardSubcategory> options,
    List<CollectionItem> items,
  ) {
    final selected = _filters.cardSubcategories.length == 1
        ? _filters.cardSubcategories.first
        : null;
    int countFor(CardSubcategory? sub) {
      if (sub == null) return items.length;
      return items.where((i) => i.cardSubcategory == sub).length;
    }

    final chips = <Widget>[
      FilterChip(
        label: Text('Tous (${countFor(null)})'),
        selected: selected == null,
        showCheckmark: false,
        visualDensity: VisualDensity.compact,
        onSelected: (_) {
          setState(() {
            _filters = _filters.copyWith(
              cardSubcategories: <String>{},
              clearCardFilters: true,
            );
            _invalidateFilterCache();
          });
        },
      ),
      for (final sub in options)
        FilterChip(
          avatar: Icon(sub.icon, size: 16, color: sub.color),
          label: Text('${sub.label} (${countFor(sub)})'),
          selected: selected == sub.dbValue,
          showCheckmark: false,
          visualDensity: VisualDensity.compact,
          onSelected: (_) {
            setState(() {
              _filters = _filters.copyWith(
                cardSubcategories: {sub.dbValue},
              );
              _invalidateFilterCache();
            });
          },
        ),
    ];

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 2),
      child: Wrap(spacing: 8, runSpacing: 4, children: chips),
    );
  }

  Widget _mediaFormatFilterBar() {
    final chips = <Widget>[
      FilterChip(
        label: const Text('Par artiste'),
        selected: widget.mediaGroupByArtist,
        onSelected: widget.onMediaGroupByArtistChanged,
        avatar: const Icon(Icons.person_outline, size: 18),
        visualDensity: VisualDensity.compact,
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
      FilterChip(
        label: const Text('Tous'),
        selected: _mediaFormatFilter == null,
        showCheckmark: false,
        visualDensity: VisualDensity.compact,
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
        onSelected: (_) {
          setState(() {
            _mediaFormatFilter = null;
            _invalidateFilterCache();
          });
        },
      ),
      for (final f in _ownedMediaFormats())
        FilterChip(
          label: Text(f.label),
          selected: _mediaFormatFilter == f,
          showCheckmark: false,
          avatar: Icon(f.icon, size: 16, color: f.color),
          visualDensity: VisualDensity.compact,
          materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
          onSelected: (_) {
            setState(() {
              _mediaFormatFilter = f;
              _invalidateFilterCache();
            });
          },
        ),
    ];

    final narrow = MediaQuery.sizeOf(context).width < 640;
    if (narrow) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(12, 6, 12, 2),
        child: Wrap(
          spacing: 8,
          runSpacing: 4,
          children: chips,
        ),
      );
    }

    return SizedBox(
      height: 44,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
        itemCount: chips.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (_, i) => chips[i],
      ),
    );
  }

  Widget _loadMoreSliver(int remaining) {
    return SliverToBoxAdapter(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 88),
        child: OutlinedButton(
          onPressed: () => setState(() => _visibleCount += _pageSize),
          child: Text(
            remaining == 1
                ? 'Voir 1 de plus'
                : 'Voir plus ($remaining restants)',
          ),
        ),
      ),
    );
  }
}
