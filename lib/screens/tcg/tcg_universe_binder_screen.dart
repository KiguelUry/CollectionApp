import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../models/card_subcategory.dart';
import '../../models/collection_category.dart';
import '../../models/collection_item.dart';
import '../../services/collection_refresh.dart';
import '../../services/inventory_service.dart';
import '../../services/tcg_binder_layout_service.dart';
import '../../utils/card_quick_add.dart';
import '../../utils/collection_grid_grouper.dart';
import '../../utils/owned_quantity_index.dart';
import '../../utils/tcg_binder_layout.dart';
import '../../utils/tcg_catalog_nav.dart';
import '../../widgets/app_app_bar.dart';
import '../../widgets/card_search_dialog.dart';
import '../../widgets/collection_item_tile.dart';
import '../../widgets/tcg/tcg_binder_pocket.dart';
import '../home_screen.dart';
import '../item_detail_screen.dart';

enum _BinderMode { binder, grid }

const _densePrefPrefix = 'tcg_binder_dense_v1_';

/// Classeur d’un univers : vue feuilletable (double-page PC) ou grille.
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

class _TcgUniverseBinderScreenState extends State<TcgUniverseBinderScreen>
    with SingleTickerProviderStateMixin {
  _BinderMode _mode = _BinderMode.binder;
  bool _arrange = false;
  bool _loading = true;
  bool _dense = false;
  bool _densityResolved = false;
  Map<String, int> _quantityById = {};
  List<CollectionItem> _items = [];
  List<String> _slots = [];
  int _page = 0;
  String? _setFilter;
  int? _pickedSlot;
  String? _dragId;
  double _dragTravel = 0;
  late final AnimationController _flip;
  int _flipDir = 1;
  int? _flipToPage;
  final _focusNode = FocusNode();

  @override
  void initState() {
    super.initState();
    _flip = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 420),
    );
    CollectionRefresh.instance.addListener(_reload);
    _reload();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_densityResolved) return;
    _densityResolved = true;
    final wide = MediaQuery.sizeOf(context).width >= 900;
    _dense = wide;
    _loadDensity(wideDefault: wide);
  }

  @override
  void dispose() {
    CollectionRefresh.instance.removeListener(_reload);
    _flip.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  Future<void> _loadDensity({required bool wideDefault}) async {
    final prefs = await SharedPreferences.getInstance();
    final dense = prefs.getBool('$_densePrefPrefix${widget.subcategory.dbValue}');
    if (!mounted) return;
    setState(() => _dense = dense ?? wideDefault);
  }

  Future<void> _setDense(bool dense) async {
    setState(() {
      _dense = dense;
      _page = 0;
    });
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(
      '$_densePrefPrefix${widget.subcategory.dbValue}',
      dense,
    );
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

  int get _pocketsPerPage => TcgBinderPaging.pocketsPerPage(dense: _dense);

  Future<void> _applyItems(List<CollectionItem> items) async {
    final grouped = CollectionGridGrouper.group(items);
    final representativeById = <String, String>{};
    final quantityById = <String, int>{};
    final representativeIds = <String>[];
    for (final group in grouped) {
      representativeIds.add(group.item.id);
      quantityById[group.item.id] = group.totalQuantity;
      for (final id in group.itemIds) {
        representativeById[id] = group.item.id;
      }
    }
    final saved = await TcgBinderLayoutService.load(widget.subcategory);
    final remapped = <String>[
      for (final slot in saved)
        if (slot.isEmpty)
          ''
        else
          representativeById[slot] ?? slot,
    ];
    final slots = TcgBinderLayout.mergeSlots(
      savedSlots: remapped,
      currentIds: representativeIds,
    );
    // Nettoie les cartes supprimées (jamais sur une liste vide, qui peut
    // venir d'un chargement incomplet).
    final hasStale = saved.any(
      (id) => id.isNotEmpty && !representativeById.containsKey(id),
    );
    if (hasStale && representativeIds.isNotEmpty) {
      await TcgBinderLayoutService.save(widget.subcategory, slots);
    }
    if (!mounted) return;
    setState(() {
      _items = items;
      _quantityById = quantityById;
      _slots = slots;
      _loading = false;
      final pages = TcgBinderLayout.pageCount(
        _visibleSlots.length,
        slots: _pocketsPerPage,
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

  bool get _wide => TcgBinderPaging.isWide(MediaQuery.sizeOf(context).width);

  int get _pageCount =>
      TcgBinderLayout.pageCount(_visibleSlots.length, slots: _pocketsPerPage);

  Future<void> _persistSlots() {
    return TcgBinderLayoutService.save(widget.subcategory, _slots);
  }

  /// Souris sur grand écran : glisser direct. Sinon appui long.
  bool get _immediateDrag =>
      _wide &&
      defaultTargetPlatform != TargetPlatform.android &&
      defaultTargetPlatform != TargetPlatform.iOS;

  /// Pendant un glisser, un feuillet vierge de plus permet d'ouvrir une page.
  int get _displayPageCount {
    if (_dragId == null) return _pageCount;
    final step = TcgBinderPaging.pagesPerSpread(wide: _wide);
    return ((_pageCount + step - 1) ~/ step + 1) * step;
  }

  void _onDragStarted(String cardId) {
    if (!mounted) return;
    setState(() {
      _dragId = cardId;
      _dragTravel = 0;
      _pickedSlot = null;
    });
  }

  void _onDragEnded(String cardId) {
    if (!mounted) return;
    // À la souris, un clic qui tremble démarre un glisser : on ouvre la fiche.
    final wasClick = _immediateDrag && _dragTravel < 6;
    setState(() => _dragId = null);
    if (wasClick && !_arrange) _openCard(cardId);
  }

  /// Carte vers pochette : échange si occupée, déplacement si vide.
  Future<void> _onDrop(String cardId, int targetIndex) async {
    // Clic tremblé au bord d'une pochette : pas un déplacement.
    if (_immediateDrag && _dragTravel < 6) return;
    final from = _slots.indexOf(cardId);
    if (from < 0 || targetIndex < 0 || from == targetIndex) return;
    setState(() {
      _slots = TcgBinderLayout.swapSlots(_slots, from, targetIndex);
    });
    await _persistSlots();
  }

  Future<void> _openCard(String cardId) async {
    final item = _itemById(cardId);
    if (item == null || !mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => ItemDetailScreen(item: item)),
    );
    if (mounted) _reload();
  }

  Future<void> _onSlotTap(int globalIndex, String? cardId) async {
    if (_arrange) {
      // Filtre actif : les pochettes vides affichées ne sont pas réelles.
      if (_setFilter != null && cardId == null) return;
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
    await _openCard(cardId);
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

  int _aligned(int page) => TcgBinderPaging.alignPageIndex(
        TcgBinderPaging.clampPageIndex(page, _displayPageCount),
        wide: _wide,
      );

  Future<void> _goPage(int page, {int dir = 1}) async {
    final next = _aligned(page);
    if (next == _page || _flip.isAnimating) return;
    // Carte en main : page immédiate, pour viser sans attendre le feuilletage.
    final reduce = MediaQuery.disableAnimationsOf(context) || _dragId != null;
    if (reduce) {
      setState(() => _page = next);
      return;
    }
    setState(() {
      _flipDir = dir;
      _flipToPage = next;
    });
    await _flip.forward(from: 0);
    if (!mounted) return;
    setState(() {
      _page = next;
      _flipToPage = null;
    });
    _flip.reset();
  }

  void _turn(int dir) {
    final step = TcgBinderPaging.pagesPerSpread(wide: _wide);
    _goPage(_page + dir * step, dir: dir);
  }

  Future<void> _openPagePicker() async {
    final chosen = await showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => _PageJumpSheet(pageCount: _pageCount),
    );
    if (chosen == null || !mounted) return;
    final index = TcgBinderPaging.pageIndexFromJump(
      chosen,
      pageCount: _pageCount,
      wide: _wide,
    );
    await _goPage(index, dir: index >= _page ? 1 : -1);
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    if (_mode != _BinderMode.binder) return KeyEventResult.ignored;
    if (event.logicalKey == LogicalKeyboardKey.arrowLeft) {
      _turn(-1);
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.arrowRight) {
      _turn(1);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final sub = widget.subcategory;
    final compactToggle = MediaQuery.sizeOf(context).width < 720;
    return Focus(
      focusNode: _focusNode,
      autofocus: true,
      onKeyEvent: _onKey,
      child: Scaffold(
        backgroundColor: const Color(0xFF121214),
        appBar: AppAppBar(title: 'Classeur ${sub.label}'),
        body: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(28, 8, 28, 4),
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
                  TextButton.icon(
                    key: const ValueKey('binder_extensions_series'),
                    onPressed: () => openTcgCatalogBrowser(context, sub),
                    icon: const Icon(Icons.layers_outlined, size: 18),
                    label: const Text('Extensions & Séries'),
                  ),
                  if (_mode == _BinderMode.binder)
                    SegmentedButton<bool>(
                      key: const ValueKey('binder_density_toggle'),
                      segments: [
                        ButtonSegment(
                          value: false,
                          label: Text(compactToggle ? '4' : '4 / page'),
                        ),
                        ButtonSegment(
                          value: true,
                          label: Text(compactToggle ? '9' : '9 / page'),
                        ),
                      ],
                      selected: {_dense},
                      onSelectionChanged: (s) => _setDense(s.first),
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
                ],
              ),
            ),
            if (_setOptions.isNotEmpty)
              SizedBox(
                height: 40,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 28),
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
                            return (i.metadata?['set_name']?.toString() ??
                                    '') ==
                                _setFilter;
                          }).toList(),
                        )
                      : _buildBinder(context),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBinder(BuildContext context) {
    final wide = _wide;
    final aligned = _aligned(_page);
    if (aligned != _page) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _page != aligned) setState(() => _page = aligned);
      });
    }
    final pageCount = _displayPageCount;
    final indicator = TcgBinderPaging.indicator(
      pageIndex: aligned,
      pageCount: pageCount,
      wide: wide,
    );
    final canPrev = aligned > 0;
    final step = TcgBinderPaging.pagesPerSpread(wide: wide);
    final canNext = aligned + step < pageCount;

    return Column(
      children: [
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              return GestureDetector(
                onHorizontalDragEnd: (details) {
                  final v = details.primaryVelocity ?? 0;
                  if (v < -240) _turn(1);
                  if (v > 240) _turn(-1);
                },
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    AnimatedBuilder(
                      animation: _flip,
                      builder: (context, _) {
                        final showing =
                            _flipToPage != null && _flip.value >= 0.5
                                ? _flipToPage!
                                : aligned;
                        final spread = _spread(showing, constraints);
                        if (_flipToPage == null ||
                            MediaQuery.disableAnimationsOf(context)) {
                          return spread;
                        }
                        final t = Curves.easeInOut.transform(_flip.value);
                        final angle =
                            _flipDir > 0 ? -t * math.pi : t * math.pi;
                        return Stack(
                          alignment: Alignment.center,
                          children: [
                            spread,
                            IgnorePointer(
                              child: Transform(
                                alignment: Alignment.center,
                                transform: Matrix4.identity()
                                  ..setEntry(3, 2, 0.0012)
                                  ..rotateY(angle),
                                child: Opacity(
                                  opacity: t < 0.5 ? 1 : 0,
                                  child: _spread(aligned, constraints),
                                ),
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TcgBinderPageDropZone(
                        key: const ValueKey('binder_drop_prev'),
                        enabled: canPrev,
                        onTurn: () => _turn(-1),
                        builder: (context, hovering) => _BinderPagerButton(
                          tooltip: 'Page précédente',
                          icon: Icons.chevron_left_rounded,
                          hovering: hovering,
                          dragging: _dragId != null,
                          onPressed: canPrev ? () => _turn(-1) : null,
                        ),
                      ),
                    ),
                    Align(
                      alignment: Alignment.centerRight,
                      child: TcgBinderPageDropZone(
                        key: const ValueKey('binder_drop_next'),
                        enabled: canNext,
                        onTurn: () => _turn(1),
                        builder: (context, hovering) => _BinderPagerButton(
                          tooltip: 'Page suivante',
                          icon: Icons.chevron_right_rounded,
                          hovering: hovering,
                          dragging: _dragId != null,
                          onPressed: canNext ? () => _turn(1) : null,
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(28, 0, 28, 12),
          child: TextButton(
            key: const ValueKey('binder_page_indicator'),
            onPressed: _openPagePicker,
            child: Text(
              indicator,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white70,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _spread(int pageIndex, BoxConstraints constraints) {
    return _Spread(
      pocketsPerPage: _pocketsPerPage,
      dense: _dense,
      wide: _wide,
      pageIndex: pageIndex,
      slots: _visibleSlots,
      itemById: _itemById,
      quantityById: _quantityById,
      pickedSlot: _pickedSlot,
      filtered: _setFilter != null,
      indexInSlots: _indexInSlots,
      onSlotTap: _onSlotTap,
      draggingId: _dragId,
      immediateDrag: _immediateDrag,
      onDragStarted: _onDragStarted,
      onDragMoved: (distance) => _dragTravel += distance,
      onDragEnded: _onDragEnded,
      onDrop: _onDrop,
      maxWidth: constraints.maxWidth,
      maxHeight: constraints.maxHeight,
    );
  }

  int _indexInSlots(String? id, int fallback) {
    if (id == null) return fallback;
    final i = _slots.indexOf(id);
    return i >= 0 ? i : fallback;
  }
}

class _PageJumpSheet extends StatefulWidget {
  final int pageCount;

  const _PageJumpSheet({required this.pageCount});

  @override
  State<_PageJumpSheet> createState() => _PageJumpSheetState();
}

class _PageJumpSheetState extends State<_PageJumpSheet> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final n = int.tryParse(_controller.text.trim());
    if (n == null) return;
    Navigator.pop(context, n);
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Aller à la page…',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (var i = 1; i <= widget.pageCount; i++)
                  ActionChip(
                    label: Text('$i'),
                    onPressed: () => Navigator.pop(context, i),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _controller,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      hintText: 'Numéro de page',
                      isDense: true,
                    ),
                    onSubmitted: (_) => _submit(),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: _submit,
                  child: const Text('OK'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Spread extends StatelessWidget {
  final int pocketsPerPage;
  final bool dense;
  final bool wide;
  final int pageIndex;
  final List<String> slots;
  final CollectionItem? Function(String? id) itemById;
  final Map<String, int> quantityById;
  final int? pickedSlot;
  final bool filtered;
  final int Function(String? id, int fallback) indexInSlots;
  final Future<void> Function(int globalIndex, String? cardId) onSlotTap;
  final String? draggingId;
  final bool immediateDrag;
  final ValueChanged<String> onDragStarted;
  final ValueChanged<double> onDragMoved;
  final ValueChanged<String> onDragEnded;
  final Future<void> Function(String cardId, int targetIndex) onDrop;
  final double maxWidth;
  final double maxHeight;

  const _Spread({
    required this.pocketsPerPage,
    required this.dense,
    required this.wide,
    required this.pageIndex,
    required this.slots,
    required this.itemById,
    required this.quantityById,
    required this.pickedSlot,
    required this.filtered,
    required this.indexInSlots,
    required this.onSlotTap,
    required this.draggingId,
    required this.immediateDrag,
    required this.onDragStarted,
    required this.onDragMoved,
    required this.onDragEnded,
    required this.onDrop,
    required this.maxWidth,
    required this.maxHeight,
  });

  @override
  Widget build(BuildContext context) {
    const pad = 12.0;
    const spine = 28.0;
    final pages = wide ? 2 : 1;
    final cols = TcgBinderPaging.columns(dense: dense);
    final rows = TcgBinderPaging.rows(dense: dense);
    final availW = math.max(80.0, maxWidth - pad * 2);
    final availH = math.max(80.0, maxHeight - pad * 2);
    final pageW = wide ? (availW - spine) / 2 : availW;
    const gap = 8.0;
    const inner = 10.0;
    final gridW = pageW - inner * 2;
    final gridH = availH - inner * 2;
    final maxCardW = (gridW - gap * (cols - 1)) / cols;
    final maxCardH = (gridH - gap * (rows - 1)) / rows;
    var cardW = math.min(maxCardW, maxCardH * 63 / 88);
    var cardH = cardW * 88 / 63;
    if (cardH > maxCardH) {
      cardH = maxCardH;
      cardW = cardH * 63 / 88;
    }
    final usedPageW = cardW * cols + gap * (cols - 1) + inner * 2;
    final usedPageH = cardH * rows + gap * (rows - 1) + inner * 2;
    final binderW = usedPageW * pages + (wide ? spine : 0);
    final binderH = usedPageH;

    Widget page(int index) {
      final pageSlots = TcgBinderLayout.pageSlots(
        orderedSlots: slots,
        pageIndex: index,
        slots: pocketsPerPage,
      );
      return Container(
        width: usedPageW,
        height: usedPageH,
        padding: const EdgeInsets.all(inner),
        decoration: BoxDecoration(
          color: const Color(0xFF1A1A20),
          borderRadius: BorderRadius.horizontal(
            left: Radius.circular(wide && index.isOdd ? 0 : 14),
            right: Radius.circular(wide && index.isEven ? 0 : 14),
          ),
        ),
        child: Column(
          children: [
            for (var r = 0; r < rows; r++) ...[
              if (r > 0) const SizedBox(height: gap),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (var c = 0; c < cols; c++) ...[
                    if (c > 0) const SizedBox(width: gap),
                    SizedBox(
                      width: cardW,
                      height: cardH,
                      child: _pocket(
                        index,
                        r * cols + c,
                        pageSlots,
                        Size(cardW, cardH),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ],
        ),
      );
    }

    return Center(
      child: SizedBox(
        width: binderW,
        height: binderH,
        child: Row(
          children: [
            page(pageIndex),
            if (wide) const _SpineRings(width: spine),
            if (wide) page(pageIndex + 1),
          ],
        ),
      ),
    );
  }

  Widget _pocket(int page, int i, List<String?> pageSlots, Size size) {
    final global = page * pocketsPerPage + i;
    final id = i < pageSlots.length ? pageSlots[i] : null;
    final item = itemById(id);
    int target() => filtered ? indexInSlots(id, global) : global;
    return TcgBinderPocket(
      key: ValueKey('binder_pocket_$global'),
      item: item,
      quantity: id == null ? 1 : (quantityById[id] ?? item?.quantity ?? 1),
      picked: pickedSlot == global,
      size: size,
      onTap: () => onSlotTap(target(), id),
      draggingId: draggingId,
      immediateDrag: immediateDrag,
      // Filtre actif : seuls les échanges entre cartes ont un emplacement réel.
      acceptsDrop: !filtered || id != null,
      onDragStarted: onDragStarted,
      onDragMoved: onDragMoved,
      onDragEnded: onDragEnded,
      onDrop: (cardId) => onDrop(cardId, target()),
    );
  }
}

class _SpineRings extends StatelessWidget {
  final double width;

  const _SpineRings({required this.width});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            Colors.black.withValues(alpha: 0.55),
            const Color(0xFF2A2A32),
            Colors.black.withValues(alpha: 0.55),
          ],
        ),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          for (var i = 0; i < 6; i++)
            Container(
              width: 12,
              height: 12,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.28),
                ),
                color: Colors.white.withValues(alpha: 0.08),
              ),
            ),
        ],
      ),
    );
  }
}

class _BinderPagerButton extends StatelessWidget {
  final String tooltip;
  final IconData icon;
  final VoidCallback? onPressed;

  /// Une carte en main survole la flèche.
  final bool hovering;
  final bool dragging;

  const _BinderPagerButton({
    required this.tooltip,
    required this.icon,
    required this.onPressed,
    required this.hovering,
    required this.dragging,
  });

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: AnimatedScale(
        scale: hovering ? 1.25 : 1,
        duration: const Duration(milliseconds: 150),
        child: Material(
          color: hovering ? Colors.amber.shade800 : const Color(0xFF1C1C22),
          shape: const CircleBorder(),
          elevation: hovering ? 10 : (enabled ? 2 : 0),
          shadowColor: hovering ? Colors.amber : Colors.black,
          child: IconButton(
            tooltip: dragging ? null : tooltip,
            onPressed: onPressed,
            mouseCursor: dragging
                ? SystemMouseCursors.grabbing
                : (enabled
                    ? SystemMouseCursors.click
                    : SystemMouseCursors.basic),
            iconSize: 28,
            style: IconButton.styleFrom(
              minimumSize: const Size(48, 48),
              side: BorderSide(
                color: enabled
                    ? Colors.white.withValues(alpha: 0.35)
                    : Colors.white.withValues(alpha: 0.12),
              ),
            ),
            icon: Icon(
              icon,
              color: enabled ? Colors.white : Colors.white24,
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
    final grouped = CollectionGridGrouper.group(items);
    final ownedIndex = buildOwnedQuantityIndex(items);
    return GridView.builder(
      padding: const EdgeInsets.all(12),
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 210,
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
        childAspectRatio: 0.58,
      ),
      itemCount: grouped.length,
      itemBuilder: (context, i) {
        final entry = grouped[i];
        final item = entry.item;
        return CollectionItemTile(
          item: item,
          category: CollectionCategory.card,
          totalQuantity: entry.totalQuantity,
          ownedQuantity: ownedQuantityFor(item, ownedIndex) > 0
              ? ownedQuantityFor(item, ownedIndex)
              : entry.totalQuantity,
          showDuplicateBadge: entry.hasDuplicates,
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
