import 'package:flutter/material.dart';

import '../../models/card_subcategory.dart';
import '../../models/collection_category.dart';
import '../../models/collection_item.dart';
import '../../services/collection_refresh.dart';
import '../../services/inventory_service.dart';
import '../../services/tcg_binder_layout_service.dart';
import '../../utils/card_quick_add.dart';
import '../../utils/tcg_binder_layout.dart';
import '../../utils/tcg_catalog_nav.dart';
import '../../widgets/app_app_bar.dart';
import '../../widgets/bgg_network_image.dart';
import '../../widgets/card_search_dialog.dart';
import '../../widgets/collection_item_tile.dart';
import '../home_screen.dart';
import '../item_detail_screen.dart';

enum _BinderMode { binder, grid }

/// Classeur d’un univers : vue 3×3 feuilletable ou grille.
class TcgUniverseBinderScreen extends StatefulWidget {
  final CardSubcategory subcategory;
  /// Injection tests : évite Supabase.
  final List<CollectionItem>? debugItems;

  const TcgUniverseBinderScreen({
    super.key,
    required this.subcategory,
    this.debugItems,
  });

  @override
  State<TcgUniverseBinderScreen> createState() => _TcgUniverseBinderScreenState();
}

class _TcgUniverseBinderScreenState extends State<TcgUniverseBinderScreen> {
  _BinderMode _mode = _BinderMode.binder;
  bool _arrange = false;
  bool _loading = true;
  List<CollectionItem> _items = [];
  List<String> _slots = [];
  int _page = 0;
  String? _setFilter;
  int? _pickedSlot;
  int _slotsPerPage = 9;
  late final PageController _pageController;

  @override
  void initState() {
    super.initState();
    _pageController = PageController();
    CollectionRefresh.instance.addListener(_reload);
    _reload();
  }

  @override
  void dispose() {
    CollectionRefresh.instance.removeListener(_reload);
    _pageController.dispose();
    super.dispose();
  }

  Future<void> _reload() async {
    if (widget.debugItems != null) {
      final items = widget.debugItems!
          .where((i) => i.cardSubcategory == widget.subcategory)
          .where((i) => !i.isWishlist && i.quantity > 0 && !i.isSold)
          .toList();
      await _applyItems(items);
      return;
    }
    try {
      final rows = await InventoryService().fetchRows(
        category: CollectionCategory.card.dbValue,
      );
      final items = <CollectionItem>[];
      for (final row in rows) {
        final item = CollectionItem.fromJson(row);
        if (item.cardSubcategory != widget.subcategory) continue;
        if (item.isWishlist || item.quantity <= 0 || item.isSold) continue;
        items.add(item);
      }
      if (!mounted) return;
      await _applyItems(items);
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _applyItems(List<CollectionItem> items) async {
    final ids = items.map((i) => i.id).where((id) => id.isNotEmpty).toList();
    final slots = await TcgBinderLayoutService.loadMerged(
      sub: widget.subcategory,
      currentIds: ids,
    );
    if (!mounted) return;
    setState(() {
      _items = items;
      _slots = slots;
      _loading = false;
      final pages = TcgBinderLayout.pageCount(
        _visibleSlots.length,
        slots: _slotsPerPage,
      );
      if (_page >= pages) _page = pages - 1;
    });
  }

  List<CollectionItem> get _universeItems => _items
      .where((i) => i.cardSubcategory == widget.subcategory)
      .toList();

  List<String> get _setOptions {
    final names = <String>{};
    for (final item in _universeItems) {
      final set = item.metadata?['set_name']?.toString().trim() ?? '';
      if (set.isNotEmpty) names.add(set);
    }
    final out = names.toList()..sort();
    return out;
  }

  List<String> get _visibleSlots {
    if (_setFilter == null) return _slots;
    final byId = {for (final i in _universeItems) i.id: i};
    return [
      for (final id in _slots)
        if (id.isEmpty)
          id
        else if ((byId[id]?.metadata?['set_name']?.toString() ?? '') ==
            _setFilter)
          id,
    ];
  }

  CollectionItem? _itemById(String? id) {
    if (id == null || id.isEmpty) return null;
    for (final item in _universeItems) {
      if (item.id == id) return item;
    }
    return null;
  }

  int get _pageCount =>
      TcgBinderLayout.pageCount(_visibleSlots.length, slots: _slotsPerPage);

  int _slotCountFor(double width) {
    if (width < 520) return 6; // 2×3 mobile
    return 9;
  }

  Future<void> _persistSlots() {
    return TcgBinderLayoutService.save(widget.subcategory, _slots);
  }

  Future<void> _onSlotTap(int globalIndex, String? cardId) async {
    if (_arrange) {
      if (_pickedSlot == null) {
        setState(() => _pickedSlot = globalIndex);
        return;
      }
      final next = TcgBinderLayout.swapSlots(_slots, _pickedSlot!, globalIndex);
      if (!mounted) return;
      setState(() {
        _slots = next;
        _pickedSlot = null;
      });
      await _persistSlots();
      return;
    }
    if (cardId == null) {
      await _addCard();
      return;
    }
    final item = _itemById(cardId);
    if (item == null || !mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => ItemDetailScreen(item: item)),
    );
    if (mounted) _reload();
  }

  Future<void> _addCard() async {
    final card = await showCardSearch(
      context,
      subcategory: widget.subcategory,
      lockUniverse: true,
    );
    if (card == null || !mounted) return;
    await quickAddCardFromCatalog(
      context,
      subcategory: widget.subcategory,
      title: card['title'] ?? '',
      imageUrl: card['image_url'],
      metadata: {
        for (final e in card.entries) e.key: e.value,
      },
    );
    if (mounted) _reload();
  }

  void _goPage(int page) {
    final next = page.clamp(0, _pageCount - 1);
    setState(() => _page = next);
    if (_pageController.hasClients) {
      _pageController.animateToPage(
        next,
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOut,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final sub = widget.subcategory;
    return Scaffold(
      backgroundColor: const Color(0xFF121214),
      appBar: AppAppBar(title: 'Classeur ${sub.label}'),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
            child: Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                SegmentedButton<_BinderMode>(
                  segments: const [
                    ButtonSegment(
                      value: _BinderMode.binder,
                      label: Text('Classeur'),
                      icon: Icon(Icons.menu_book_outlined, size: 16),
                    ),
                    ButtonSegment(
                      value: _BinderMode.grid,
                      label: Text('Grille'),
                      icon: Icon(Icons.grid_view_rounded, size: 16),
                    ),
                  ],
                  selected: {_mode},
                  onSelectionChanged: (s) => setState(() => _mode = s.first),
                ),
                if (_mode == _BinderMode.binder)
                  FilterChip(
                    label: Text(_arrange ? 'Ranger ✓' : 'Ranger'),
                    selected: _arrange,
                    onSelected: (v) => setState(() {
                      _arrange = v;
                      _pickedSlot = null;
                    }),
                  ),
                if (_mode == _BinderMode.grid)
                  TextButton.icon(
                    onPressed: () => openTcgCatalogBrowser(context, sub),
                    icon: const Icon(Icons.layers_outlined, size: 18),
                    label: const Text('Catalogue'),
                  ),
              ],
            ),
          ),
          if (_setOptions.isNotEmpty)
            SizedBox(
              height: 40,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                children: [
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: FilterChip(
                      label: const Text('Toutes les séries'),
                      selected: _setFilter == null,
                      onSelected: (_) => setState(() {
                        _setFilter = null;
                        _page = 0;
                      }),
                    ),
                  ),
                  for (final set in _setOptions)
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: FilterChip(
                        label: Text(set),
                        selected: _setFilter == set,
                        onSelected: (_) => setState(() {
                          _setFilter = set;
                          _page = 0;
                        }),
                      ),
                    ),
                ],
              ),
            ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _mode == _BinderMode.grid
                    ? _GridMode(
                        items: _universeItems.where((i) {
                          if (_setFilter == null) return true;
                          return (i.metadata?['set_name']?.toString() ?? '') ==
                              _setFilter;
                        }).toList(),
                      )
                    : _buildBinder(context),
          ),
        ],
      ),
    );
  }

  Widget _buildBinder(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 900;
    return Column(
      children: [
        Expanded(
          child: PageView.builder(
            controller: _pageController,
            itemCount: _pageCount,
            onPageChanged: (i) => setState(() => _page = i),
            itemBuilder: (context, pageIndex) {
              return LayoutBuilder(
                builder: (context, constraints) {
                  final slots = _slotCountFor(constraints.maxWidth);
                  if (slots != _slotsPerPage) {
                    WidgetsBinding.instance.addPostFrameCallback((_) {
                      if (mounted && slots != _slotsPerPage) {
                        setState(() => _slotsPerPage = slots);
                      }
                    });
                  }
                  final cols = slots == 6 ? 2 : 3;
                  final pageSlots = TcgBinderLayout.pageSlots(
                    orderedSlots: _visibleSlots,
                    pageIndex: pageIndex,
                    slots: slots,
                  );
                  return Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: const Color(0xFF1A1A20),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.08),
                        ),
                      ),
                      child: GridView.builder(
                        physics: const NeverScrollableScrollPhysics(),
                        padding: const EdgeInsets.all(12),
                        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: cols,
                          mainAxisSpacing: 10,
                          crossAxisSpacing: 10,
                          childAspectRatio: 63 / 88,
                        ),
                        itemCount: pageSlots.length,
                        itemBuilder: (context, i) {
                          final global = pageIndex * slots + i;
                          final id = pageSlots[i];
                          final item = _itemById(id);
                          final picked = _pickedSlot == global;
                          return _Pocket(
                            item: item,
                            picked: picked,
                            onTap: () => _onSlotTap(
                              _setFilter == null ? global : _indexInSlots(id, global),
                              id,
                            ),
                          );
                        },
                      ),
                    ),
                  );
                },
              );
            },
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 0, 8, 12),
          child: Row(
            children: [
              if (wide)
                IconButton(
                  tooltip: 'Page précédente',
                  onPressed: _page > 0 ? () => _goPage(_page - 1) : null,
                  icon: const Icon(Icons.chevron_left),
                ),
              Expanded(
                child: Text(
                  'Page ${_page + 1} / $_pageCount',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Colors.white70,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (wide)
                IconButton(
                  tooltip: 'Page suivante',
                  onPressed:
                      _page < _pageCount - 1 ? () => _goPage(_page + 1) : null,
                  icon: const Icon(Icons.chevron_right),
                ),
            ],
          ),
        ),
      ],
    );
  }

  int _indexInSlots(String? id, int fallback) {
    if (id == null) return fallback;
    final i = _slots.indexOf(id);
    return i >= 0 ? i : fallback;
  }
}

class _Pocket extends StatelessWidget {
  final CollectionItem? item;
  final bool picked;
  final VoidCallback onTap;

  const _Pocket({
    required this.item,
    required this.picked,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    if (item == null) {
      return Material(
        color: Colors.white.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(8),
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: picked
                    ? Colors.amber
                    : Colors.white.withValues(alpha: 0.12),
              ),
            ),
            child: const Center(
              child: Icon(Icons.add, color: Colors.white38),
            ),
          ),
        ),
      );
    }
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: picked ? Colors.amber : Colors.white.withValues(alpha: 0.1),
              width: picked ? 2 : 1,
            ),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(7),
            child: item!.imageUrl != null && item!.imageUrl!.isNotEmpty
                ? BggNetworkImage(url: item!.imageUrl!, fit: BoxFit.cover)
                : ColoredBox(
                    color: const Color(0xFF16161B),
                    child: Center(
                      child: Text(
                        item!.title,
                        textAlign: TextAlign.center,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Colors.white70, fontSize: 11),
                      ),
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}

class _GridMode extends StatelessWidget {
  final List<CollectionItem> items;

  const _GridMode({required this.items});

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) {
      return const Center(
        child: Text(
          'Aucune carte de cet univers.',
          style: TextStyle(color: Colors.white70),
        ),
      );
    }
    final cols = MediaQuery.sizeOf(context).width < 640 ? 2 : 6;
    return GridView.builder(
      padding: const EdgeInsets.all(12),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: cols,
        mainAxisSpacing: 8,
        crossAxisSpacing: 8,
        childAspectRatio: 0.62,
      ),
      itemCount: items.length,
      itemBuilder: (context, i) {
        final item = items[i];
        return CollectionItemTile(
          item: item,
          category: CollectionCategory.card,
          totalQuantity: item.quantity,
          ownedQuantity: item.quantity,
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => ItemDetailScreen(item: item)),
          ),
        );
      },
    );
  }
}

/// Ouvre le classeur d’univers (utilisé aussi depuis le hub).
void openUniverseCollection(BuildContext context, CardSubcategory sub) {
  Navigator.push(
    context,
    MaterialPageRoute(
      builder: (_) => HomeScreen(
        category: CollectionCategory.card,
        screenTitle: sub.label,
        fixedCardSubcategory: sub,
        accentOverride: sub.color,
      ),
    ),
  );
}
