import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/card_subcategory.dart';
import '../models/collection_category.dart';
import '../models/collection_item.dart';
import '../models/pokemon_card_lang.dart';
import '../models/tcg_completion_summary.dart';
import '../models/tcg_set_info.dart';
import '../services/collection_refresh.dart';
import '../services/inventory_service.dart';
import '../services/tcg_completion_catalog.dart';
import '../services/tcg_completion_service.dart';
import '../services/tcg_cover_pin_service.dart';
import '../utils/tcg_catalog_nav.dart';
import '../utils/tcg_hub_home.dart';
import '../utils/tcg_hub_layout.dart';
import '../widgets/category_hub_header.dart';
import '../widgets/centered_content_container.dart';
import '../widgets/tcg/tcg_binder_cover.dart';
import '../widgets/tcg/tcg_cover_picker_sheet.dart';
import '../widgets/tcg/tcg_hub_search.dart';
import '../widgets/tcg/tcg_hub_sections.dart';
import '../widgets/tcg_csv_import_sheet.dart';
import 'collection_change_history_screen.dart';
import 'home_screen.dart';
import 'item_detail_screen.dart';
import 'tcg/tcg_completion_screen.dart';
import 'tcg/tcg_set_cards_screen.dart';
import 'tcg/tcg_trade_desk_screen.dart';
import 'tcg/tcg_universe_binder_screen.dart';

/// Hub Cartes — étagère de classeurs par univers.
class CardsCollectionScreen extends StatefulWidget {
  /// Injection tests : collection locale, sans Supabase.
  final List<CollectionItem>? debugItems;

  /// Injection tests : noms et totaux de sets, sans réseau.
  final Map<CardSubcategory, List<TcgSetInfo>>? debugCatalog;

  /// Injection tests : recherche catalogue sans réseau.
  final TcgHubSearchFn? debugSearch;

  const CardsCollectionScreen({
    super.key,
    this.debugItems,
    this.debugCatalog,
    this.debugSearch,
  });

  @override
  State<CardsCollectionScreen> createState() => _CardsCollectionScreenState();
}

class _CardsCollectionScreenState extends State<CardsCollectionScreen> {
  static const _accent = Color(0xFFE65100);
  static const _tipKey = 'ux_tip_cards_hub';

  List<CollectionItem> _items = [];
  List<TcgSubcategoryStats> _completion = [];
  Map<CardSubcategory, String> _pins = {};
  int _completionRequest = 0;
  bool _loading = true;
  bool _exploreOpen = false;

  @override
  void initState() {
    super.initState();
    _loadPins();
    _maybeShowTip();
    CollectionRefresh.instance.addListener(_loadItems);
    _loadItems();
  }

  @override
  void dispose() {
    CollectionRefresh.instance.removeListener(_loadItems);
    super.dispose();
  }

  Future<void> _loadPins() async {
    final pins = await TcgCoverPinService.loadAll();
    if (mounted) setState(() => _pins = pins);
  }

  Future<void> _loadItems() async {
    if (widget.debugItems != null) {
      if (!mounted) return;
      setState(() {
        _items = widget.debugItems!;
        _loading = false;
      });
      await _loadCompletion();
      return;
    }
    try {
      final rows = await InventoryService().fetchRows(
        category: CollectionCategory.card.dbValue,
      );
      if (!mounted) return;
      setState(() {
        _items = [for (final row in rows) CollectionItem.fromJson(row)];
        _loading = false;
      });
      await _loadCompletion();
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// Progression immédiate depuis la collection, puis totaux catalogue.
  Future<void> _loadCompletion() async {
    final request = ++_completionRequest;
    var stats = TcgCompletionService.computeFromItems(_items);
    final catalog = widget.debugCatalog;
    if (catalog != null) {
      stats = TcgCompletionService.applyCatalog(stats: stats, catalog: catalog);
    }
    if (!mounted) return;
    setState(() => _completion = stats);
    if (widget.debugItems != null) return;
    final enriched = await TcgCompletionCatalog.enrich(stats);
    if (!mounted || request != _completionRequest) return;
    setState(() => _completion = enriched);
  }

  Future<void> _maybeShowTip() async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(_tipKey) == true) return;
    await prefs.setBool(_tipKey, true);
    if (!mounted) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          content: const Text(
            'Astuce : ouvre un classeur, ou utilise la barre d’outils pour ta collection.',
          ),
          duration: const Duration(seconds: 5),
        ),
      );
    });
  }

  Future<void> _openBinder(TcgUniverseCounts counts) async {
    await openTcgBinderWithAnimation(
      context: context,
      subcategory: counts.subcategory,
      page: TcgUniverseBinderScreen(
        subcategory: counts.subcategory,
        debugItems: widget.debugItems,
      ),
    );
    if (mounted) _loadItems();
  }

  Future<void> _pickCover(CardSubcategory sub) async {
    final chosen = await showTcgCoverPicker(
      context,
      subcategory: sub,
      items: _items,
      pinnedId: _pins[sub],
    );
    if (chosen == null || !mounted) return;
    await TcgCoverPinService.save(sub, chosen);
    await _loadPins();
  }

  Future<void> _openCard(CollectionItem item) async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => ItemDetailScreen(item: item)),
    );
    if (mounted) _loadItems();
  }

  Future<void> _openSet(TcgHubSetProgress entry) async {
    final row = entry.row;
    final sub = entry.subcategory;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => TcgSetCardsScreen(
          subcategory: sub,
          set: TcgSetInfo(
            id: row.catalogId ?? row.setKey,
            name: row.displayName,
            code: row.setCode ?? row.setKey,
            seriesName: '',
            totalCards: row.totalCards,
          ),
          tcgLang: sub == CardSubcategory.pokemon ? PokemonCardLang.fr : null,
        ),
      ),
    );
    if (mounted) _loadItems();
  }

  void _openCompletion() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const TcgCompletionScreen()),
    );
  }

  void _openAllCards({bool wishlist = false}) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => HomeScreen(
          category: CollectionCategory.card,
          screenTitle: wishlist ? 'Wishlist cartes' : 'Toutes les cartes',
          accentOverride: _accent,
          initialWishlistTab: wishlist,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final partition = partitionTcgHub(_items, pinnedIds: _pins);
    final stats = computeTcgHubStats(
      items: _items,
      binders: partition.active.length,
      completion: _completion,
    );
    final showcase = pickShowcaseCards(_items);
    final setsInProgress = pickSetsInProgress(_completion);
    final dark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: dark ? const Color(0xFF121214) : null,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const CategoryHubHeader(
            title: 'Cartes',
            accentColor: _accent,
            alwaysShowNavigation: true,
          ),
          Expanded(
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(
                parent: BouncingScrollPhysics(),
              ),
              children: [
                CenteredContentContainer(
                  maxWidth: 1200,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          'Tes classeurs par univers, sans mélanger les TCG.',
                          style: TextStyle(
                            color: Theme.of(context)
                                .colorScheme
                                .onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 12),
                        TcgHubSearch(
                          activeUniverses: [
                            for (final c in partition.active) c.subcategory,
                          ],
                          items: _items,
                          search: widget.debugSearch,
                        ),
                        const SizedBox(height: 18),
                        Text(
                          'Mes classeurs',
                          style: Theme.of(context)
                              .textTheme
                              .titleMedium
                              ?.copyWith(fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(height: 10),
                        if (_loading)
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 24),
                            child: Center(child: CircularProgressIndicator()),
                          )
                        else if (partition.active.isEmpty)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            child: Text(
                              'Ajoute une carte pour voir apparaître son classeur.',
                              style: TextStyle(
                                color: Theme.of(context)
                                    .colorScheme
                                    .onSurfaceVariant,
                              ),
                            ),
                          )
                        else
                          LayoutBuilder(
                            builder: (context, constraints) {
                              final w = constraints.maxWidth;
                              final cols = w >= 980
                                  ? 4
                                  : w >= 640
                                      ? 3
                                      : 2;
                              return GridView.builder(
                                shrinkWrap: true,
                                physics: const NeverScrollableScrollPhysics(),
                                itemCount: partition.active.length,
                                gridDelegate:
                                    SliverGridDelegateWithFixedCrossAxisCount(
                                  crossAxisCount: cols,
                                  mainAxisSpacing: 12,
                                  crossAxisSpacing: 12,
                                  childAspectRatio: 0.72,
                                ),
                                itemBuilder: (context, i) {
                                  final counts = partition.active[i];
                                  return TcgBinderCover(
                                    key: ValueKey(
                                      'binder_${counts.subcategory.dbValue}',
                                    ),
                                    subcategory: counts.subcategory,
                                    owned: counts.owned,
                                    wishlist: counts.wishlist,
                                    featuredImageUrls: counts.featuredImageUrls,
                                    onTap: () => _openBinder(counts),
                                    pinned: _items.any(
                                      (i) =>
                                          i.id == _pins[counts.subcategory],
                                    ),
                                    onPin: () =>
                                        _pickCover(counts.subcategory),
                                  );
                                },
                              );
                            },
                          ),
                        const SizedBox(height: 18),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            _ToolChip(
                              label: 'Toutes mes cartes',
                              icon: Icons.view_module_rounded,
                              onTap: () => _openAllCards(),
                            ),
                            _ToolChip(
                              label: 'Wishlist',
                              icon: Icons.favorite_outline,
                              onTap: () => _openAllCards(wishlist: true),
                            ),
                            _ToolChip(
                              key: const ValueKey('hub_extensions_series'),
                              label: 'Extensions & Séries',
                              icon: Icons.layers_outlined,
                              onTap: () => openTcgExtensionsPicker(context),
                            ),
                            _ToolChip(
                              label: 'Complétion',
                              icon: Icons.pie_chart_outline,
                              onTap: _openCompletion,
                            ),
                            _ToolChip(
                              label: 'Desiderata',
                              icon: Icons.swap_horiz,
                              onTap: () => Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => const TcgTradeDeskScreen(),
                                ),
                              ),
                            ),
                            _ToolChip(
                              label: 'Import CSV',
                              icon: Icons.upload_file_rounded,
                              onTap: () => showTcgCsvImportSheet(context),
                            ),
                            _ToolChip(
                              label: 'Modifs',
                              icon: Icons.restore_rounded,
                              onTap: () => Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) =>
                                      const CollectionChangeHistoryScreen(
                                    category: CollectionCategory.card,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                        if (!_loading && partition.active.isNotEmpty) ...[
                          const SizedBox(height: 18),
                          TcgHubStatsBanner(stats: stats),
                        ],
                        if (showcase.isNotEmpty) ...[
                          const SizedBox(height: 18),
                          const TcgHubSectionTitle('Mes cartes vedettes'),
                          TcgHubShowcase(cards: showcase, onOpen: _openCard),
                        ],
                        if (setsInProgress.isNotEmpty) ...[
                          const SizedBox(height: 14),
                          TcgHubSectionTitle(
                            'Sets en cours',
                            trailing: TextButton(
                              key: const ValueKey('hub_sets_see_all'),
                              onPressed: _openCompletion,
                              style: const ButtonStyle(
                                mouseCursor: WidgetStatePropertyAll(
                                  SystemMouseCursors.click,
                                ),
                              ),
                              child: const Text('Tout voir'),
                            ),
                          ),
                          const SizedBox(height: 6),
                          TcgHubSetsInProgress(
                            sets: setsInProgress,
                            onOpen: _openSet,
                          ),
                        ],
                        const SizedBox(height: 16),
                        Material(
                          color: Theme.of(context)
                              .colorScheme
                              .surfaceContainerLow,
                          borderRadius: BorderRadius.circular(12),
                          child: Column(
                            children: [
                              ListTile(
                                key: const ValueKey('explore_tcg_drawer'),
                                mouseCursor: SystemMouseCursors.click,
                                title: Text(
                                  'Explorer d’autres TCG (${partition.explore.length})',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                trailing: Icon(
                                  _exploreOpen
                                      ? Icons.expand_less
                                      : Icons.expand_more,
                                ),
                                onTap: () => setState(
                                  () => _exploreOpen = !_exploreOpen,
                                ),
                              ),
                              if (_exploreOpen)
                                Padding(
                                  padding: const EdgeInsets.fromLTRB(
                                    8,
                                    0,
                                    8,
                                    8,
                                  ),
                                  child: Column(
                                    children: [
                                      for (final counts in partition.explore)
                                        ListTile(
                                          mouseCursor:
                                              SystemMouseCursors.click,
                                          leading: Icon(
                                            counts.subcategory.icon,
                                            color: counts.subcategory.color,
                                          ),
                                          title: Text(counts.subcategory.label),
                                          subtitle: Text(
                                            counts.subcategory.description,
                                          ),
                                          onTap: () => _openBinder(counts),
                                        ),
                                    ],
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ToolChip extends StatelessWidget {
  final String label;
  final IconData icon;
  final VoidCallback onTap;

  const _ToolChip({
    super.key,
    required this.label,
    required this.icon,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return ActionChip(
      mouseCursor: SystemMouseCursors.click,
      avatar: Icon(icon, size: 16),
      label: Text(label),
      onPressed: onTap,
    );
  }
}
