import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/card_subcategory.dart';
import '../models/collection_category.dart';
import '../models/collection_item.dart';
import '../models/pokemon_card_lang.dart';
import '../services/card_catalog_service.dart';
import '../services/card_hub_preferences.dart';
import '../services/collection_refresh.dart';
import '../services/inventory_service.dart';
import '../utils/card_quick_add.dart';
import '../utils/tcg_catalog_nav.dart';
import '../utils/tcg_hub_layout.dart';
import '../widgets/card_search_dialog.dart';
import '../widgets/category_hub_header.dart';
import '../widgets/centered_content_container.dart';
import '../widgets/discovery_hub_scaffold.dart';
import '../widgets/tcg/tcg_binder_cover.dart';
import '../widgets/tcg_csv_import_sheet.dart';
import 'collection_change_history_screen.dart';
import 'home_screen.dart';
import 'tcg/tcg_completion_screen.dart';
import 'tcg/tcg_global_search_screen.dart';
import 'tcg/tcg_trade_desk_screen.dart';
import 'tcg/tcg_universe_binder_screen.dart';

/// Hub Cartes — étagère de classeurs par univers.
class CardsCollectionScreen extends StatefulWidget {
  /// Injection tests : collection locale, sans Supabase.
  final List<CollectionItem>? debugItems;

  const CardsCollectionScreen({super.key, this.debugItems});

  @override
  State<CardsCollectionScreen> createState() => _CardsCollectionScreenState();
}

class _CardsCollectionScreenState extends State<CardsCollectionScreen> {
  static const _accent = Color(0xFFE65100);
  static const _tipKey = 'ux_tip_cards_hub';

  CardSubcategory _searchSub = CardSubcategory.pokemon;
  final _searchController = TextEditingController();
  List<CollectionItem> _items = [];
  bool _loading = true;
  bool _exploreOpen = false;

  @override
  void initState() {
    super.initState();
    _loadHubPrefs();
    _maybeShowTip();
    CollectionRefresh.instance.addListener(_loadItems);
    _loadItems();
  }

  @override
  void dispose() {
    CollectionRefresh.instance.removeListener(_loadItems);
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadHubPrefs() async {
    final sub = await CardHubPreferences.loadSubcategory();
    if (!mounted) return;
    setState(() => _searchSub = sub);
  }

  Future<void> _loadItems() async {
    if (widget.debugItems != null) {
      if (!mounted) return;
      setState(() {
        _items = widget.debugItems!;
        _loading = false;
      });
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
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _openGlobalSearch() {
    final q = _searchController.text.trim();
    if (q.length < 2) {
      _openQuickSearch();
      return;
    }
    CardHubPreferences.save(
      subcategory: _searchSub,
      pokemonLang: PokemonCardLang.fr,
    );
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => TcgGlobalSearchScreen(
          subcategory: _searchSub,
          query: q,
          pokemonLang: PokemonCardLang.fr,
        ),
      ),
    );
  }

  Future<void> _openQuickSearch() async {
    final card = await showCardSearch(
      context,
      subcategory: _searchSub,
      pokemonLang: PokemonCardLang.fr,
      lockUniverse: false,
    );
    if (!mounted) return;
    final sub = await CardHubPreferences.loadSubcategory();
    if (!mounted) return;
    setState(() => _searchSub = sub);
    if (card == null) return;
    final rawSub = card['subcategory'] ?? _searchSub.dbValue;
    final used = CardSubcategory.fromDbValue(rawSub);
    if (!mounted) return;
    await quickAddCardFromCatalog(
      context,
      subcategory: used,
      title: card['title'] ?? '',
      imageUrl: card['image_url'],
      metadata: CardCatalogService.metadataFromResult(card, used),
    );
    if (mounted) _loadItems();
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
    final partition = partitionTcgHub(_items);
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
                        DiscoveryHubSearchField(
                          controller: _searchController,
                          hint: 'Rechercher une carte…',
                          onSubmit: _openGlobalSearch,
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
                              onTap: () => Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => const TcgCompletionScreen(),
                                ),
                              ),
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
      avatar: Icon(icon, size: 16),
      label: Text(label),
      onPressed: onTap,
    );
  }
}
