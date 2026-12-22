import 'package:flutter/material.dart';

import '../../models/card_subcategory.dart';
import '../../models/tcg_set_info.dart';
import '../../services/altered_tcg_service.dart';
import '../../services/dbs_tcg_service.dart';
import '../../services/digimon_tcg_service.dart';
import '../../services/lorcast_service.dart';
import '../../services/onepiece_tcg_service.dart';
import '../../services/pokemon_tcg_service.dart';
import '../../services/riftscribe_service.dart';
import '../../services/scryfall_service.dart';
import '../../services/swu_db_service.dart';
import '../../services/ygoprodeck_service.dart';
import '../../services/user_card_collection_service.dart';
import '../../utils/collection_grid_layout.dart';
import '../../utils/card_quick_add.dart';
import '../../utils/tcg_bulk_add.dart';
import '../../utils/tcg_card_display.dart';
import '../../utils/tcg_catalog_nav.dart';
import '../../utils/tcg_rarity_order.dart';
import '../../widgets/app_app_bar.dart';
import '../../widgets/cover_preview_sheet.dart';
import '../../widgets/tcg/tcg_catalog_card_tile.dart';
import '../../widgets/ui/empty_state.dart';
import '../../widgets/ui/loading_placeholder.dart';

/// Toutes les cartes d'une extension + filtres + badge possédé.
class TcgSetCardsScreen extends StatefulWidget {
  final CardSubcategory subcategory;
  final TcgSetInfo set;
  /// Langue TCGdex (Pokémon uniquement).
  final String? tcgLang;

  const TcgSetCardsScreen({
    super.key,
    required this.subcategory,
    required this.set,
    this.tcgLang,
  });

  @override
  State<TcgSetCardsScreen> createState() => _TcgSetCardsScreenState();
}

class _TcgSetCardsScreenState extends State<TcgSetCardsScreen> {
  List<TcgCatalogCard> _cards = [];
  Set<String> _ownedIds = {};
  Set<String> _wishlistIds = {};
  bool _loading = true;
  bool _enrichingRarities = false;
  bool _ownedOnly = false;
  bool _missingOnly = false;
  String _query = '';
  final Set<String> _rarityFilters = {};
  final Set<String> _typeFilters = {};
  bool _bulkMode = false;
  final Set<String> _selectedIds = {};
  final ScrollController _scrollController = ScrollController();

  static const _pokemonTypes = [
    'Colorless',
    'Darkness',
    'Dragon',
    'Fairy',
    'Fighting',
    'Fire',
    'Grass',
    'Lightning',
    'Metal',
    'Psychic',
    'Water',
    'Incolore',
    'Ténèbres',
    'Dragon',
    'Fée',
    'Combat',
    'Feu',
    'Plante',
    'Électrique',
    'Métal',
    'Psy',
    'Eau',
  ];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _refreshOwned() async {
    final svc = UserCardCollectionService();
    final owned = await svc.ownedCatalogIds(widget.subcategory);
    final wishlist = await svc.wishlistCatalogIds(widget.subcategory);
    if (mounted) {
      setState(() {
        _ownedIds = owned;
        _wishlistIds = wishlist;
      });
    }
  }

  void _showAddedSnack(String name) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 2),
        content: Text('« $name » a été ajouté à la collection'),
      ),
    );
  }

  String _catalogKey(TcgCatalogCard card) =>
      UserCardCollectionService.catalogKeyForTcgCard(card, widget.subcategory);

  Future<void> _quickAddCard(TcgCatalogCard card) async {
    final key = _catalogKey(card);
    if (_ownedIds.contains(key)) {
      final ok = await UserCardCollectionService().removeOwnedByCatalogId(
        widget.subcategory,
        key,
      );
      if (!mounted || !ok) return;
      setState(() => _ownedIds.remove(key));
      return;
    }
    final ok = await silentAddTcgCard(
      context,
      subcategory: widget.subcategory,
      card: card,
    );
    if (!mounted || !ok) return;
    setState(() {
      _ownedIds.add(_catalogKey(card));
      _wishlistIds.remove(_catalogKey(card));
    });
    _showAddedSnack(card.name);
  }

  Future<void> _toggleWishlist(TcgCatalogCard card) async {
    final key = _catalogKey(card);
    final inWishlist = _wishlistIds.contains(key);
    final ok = await toggleTcgWishlist(
      context,
      subcategory: widget.subcategory,
      card: card,
      currentlyInWishlist: inWishlist,
    );
    if (!mounted || !ok) return;
    setState(() {
      if (inWishlist) {
        _wishlistIds.remove(key);
      } else {
        _wishlistIds.add(key);
      }
    });
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final cards = await _fetchCards();
      final svc = UserCardCollectionService();
      final owned = await svc.ownedCatalogIds(widget.subcategory);
      final wishlist = await svc.wishlistCatalogIds(widget.subcategory);
      if (!mounted) return;
      setState(() {
        _cards = cards;
        _ownedIds = owned;
        _wishlistIds = wishlist;
        _loading = false;
      });
      _maybeEnrichPokemonDetails();
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _maybeEnrichPokemonDetails() async {
    if (widget.subcategory != CardSubcategory.pokemon) return;
    if (!_cards.any(
      (c) =>
          c.rarity == null ||
          c.rarity!.isEmpty ||
          c.imageUrl == null ||
          c.imageUrl!.isEmpty,
    )) {
      return;
    }
    setState(() => _enrichingRarities = true);
    final copy = List<TcgCatalogCard>.from(_cards);
    await PokemonTcgService.enrichCardDetails(copy);
    if (!mounted) return;
    setState(() {
      _cards = copy;
      _enrichingRarities = false;
    });
  }

  Future<List<TcgCatalogCard>> _fetchCards() async {
    return switch (widget.subcategory) {
      CardSubcategory.pokemon =>
        PokemonTcgService.fetchCardsInSet(
          widget.set.id,
          lang: widget.tcgLang ?? 'fr',
          setInfo: widget.set,
        ),
      CardSubcategory.magic =>
        ScryfallService.fetchCardsInSet(widget.set.code ?? widget.set.id),
      CardSubcategory.yugioh =>
        YgoprodeckService.fetchCardsInSet(widget.set.name),
      CardSubcategory.onepiece =>
        OnepieceTcgService.fetchCardsInSet(widget.set.id),
      CardSubcategory.lorcana =>
        LorcastService.fetchCardsInSet(
          widget.set.id,
          setInfo: widget.set,
        ),
      CardSubcategory.riftbound =>
        RiftscribeService.fetchCardsInSet(
          widget.set.id,
          setInfo: widget.set,
        ),
      CardSubcategory.altered => AlteredTcgService.fetchCardsInSet(widget.set.id),
      CardSubcategory.swu => SwuDbService.fetchCardsInSet(widget.set.id),
      CardSubcategory.dragonball => DbsTcgService.fetchCardsInSet(widget.set.id),
      CardSubcategory.digimon => DigimonTcgService.fetchCardsInSet(widget.set.id),
      _ => [],
    };
  }

  Set<String> get _rarityOptions {
    final out = <String>{};
    for (final c in _cards) {
      final r = c.rarity?.trim();
      if (r != null && r.isNotEmpty) out.add(r);
    }
    return out;
  }

  Set<String> get _typeOptions {
    if (widget.subcategory != CardSubcategory.pokemon) return {};
    final out = <String>{};
    for (final c in _cards) {
      final types = c.raw['types'];
      if (types != null && types.isNotEmpty) {
        for (final t in types.split(',')) {
          final s = t.trim();
          if (s.isNotEmpty) out.add(s);
        }
      }
    }
    if (out.isEmpty) return _pokemonTypes.toSet();
    return out;
  }

  List<TcgCatalogCard> get _filtered {
    var list = _cards;
    if (_ownedOnly) {
      list = list.where((c) => _ownedIds.contains(_catalogKey(c))).toList();
    } else if (_missingOnly) {
      list = list.where((c) => !_ownedIds.contains(_catalogKey(c))).toList();
    }
    final q = _query.trim().toLowerCase();
    if (q.isNotEmpty) {
      list = list.where((c) => c.name.toLowerCase().contains(q)).toList();
    }
    if (_rarityFilters.isNotEmpty) {
      list = list
          .where(
            (c) =>
                c.rarity != null &&
                _rarityFilters.any(
                  (r) => r.toLowerCase() == c.rarity!.toLowerCase(),
                ),
          )
          .toList();
    }
    if (_typeFilters.isNotEmpty) {
      list = list.where((c) {
        final types = c.raw['types']?.split(',') ?? [];
        return types.any(
          (t) => _typeFilters.any(
            (sel) => sel.toLowerCase() == t.trim().toLowerCase(),
          ),
        );
      }).toList();
    }

    final sorted = List<TcgCatalogCard>.from(list);
    sortTcgCardsByRarity(
      sorted,
      widget.subcategory,
      rarityOf: (c) => c.rarity,
      tieBreaker: (c) => c.name,
      numberOf: (c) => c.number,
    );
    return sorted;
  }

  List<String> get _sortedRarityOptions =>
      sortRarityLabels(_rarityOptions.toList(), widget.subcategory);

  @override
  Widget build(BuildContext context) {
    final filtered = _filtered;
    final ownedInSet =
        _cards.where((c) => _ownedIds.contains(_catalogKey(c))).length;
    final total = widget.set.totalCards ?? _cards.length;
    final progress = total > 0 ? ownedInSet / total : 0.0;

    return Scaffold(
      appBar: AppAppBar(title: widget.set.displayName),
      body: Column(
        children: [
          if (total > 0)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: LinearProgressIndicator(
                      value: progress.clamp(0.0, 1.0),
                      minHeight: 8,
                      backgroundColor: widget.subcategory.color
                          .withValues(alpha: 0.12),
                      color: widget.subcategory.color,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${(progress * 100).round()} % · $ownedInSet / $total cartes',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  decoration: const InputDecoration(
                    hintText: 'Nom de carte…',
                    isDense: true,
                    prefixIcon: Icon(Icons.search, size: 20),
                  ),
                  onChanged: (v) => setState(() => _query = v),
                ),
                const SizedBox(height: 8),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      FilterChip(
                        label: Text('Possédées $ownedInSet/$total'),
                        selected: _ownedOnly,
                        onSelected: (v) => setState(() {
                          _ownedOnly = v;
                          if (v) _missingOnly = false;
                        }),
                      ),
                      const SizedBox(width: 6),
                      FilterChip(
                        label: Text(
                          'Manquantes ${total - ownedInSet}',
                        ),
                        selected: _missingOnly,
                        onSelected: (v) => setState(() {
                          _missingOnly = v;
                          if (v) _ownedOnly = false;
                        }),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    const Spacer(),
                    if (_enrichingRarities)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: widget.subcategory.color,
                          ),
                        ),
                      ),
                    IconButton(
                      tooltip: _rarityFilters.isEmpty
                          ? 'Filtrer par rareté'
                          : 'Rareté (${_rarityFilters.length})',
                      icon: Icon(
                        Icons.star_outline,
                        color: _rarityFilters.isNotEmpty
                            ? widget.subcategory.color
                            : null,
                      ),
                      onPressed: _sortedRarityOptions.isEmpty
                          ? null
                          : () => _openFilterDialog(
                                title: 'Rareté',
                                options: _sortedRarityOptions,
                                selected: _rarityFilters,
                                onApply: (s) => setState(() {
                                  _rarityFilters
                                    ..clear()
                                    ..addAll(s);
                                }),
                              ),
                    ),
                    IconButton(
                      tooltip:
                          _bulkMode ? 'Annuler sélection' : 'Sélection multiple',
                      icon: Icon(
                        _bulkMode ? Icons.close : Icons.playlist_add_check,
                      ),
                      onPressed: () => setState(() {
                        _bulkMode = !_bulkMode;
                        _selectedIds.clear();
                      }),
                    ),
                    if (widget.subcategory == CardSubcategory.pokemon)
                      IconButton(
                        tooltip: _typeFilters.isEmpty
                            ? 'Type Pokémon'
                            : 'Type (${_typeFilters.length})',
                        icon: Icon(
                          Icons.bolt_outlined,
                          color: _typeFilters.isNotEmpty
                              ? widget.subcategory.color
                              : null,
                        ),
                        onPressed: () => _openFilterDialog(
                          title: 'Type Pokémon',
                          options: _typeOptions.toList()..sort(),
                          selected: _typeFilters,
                          onApply: (s) => setState(() {
                            _typeFilters
                              ..clear()
                              ..addAll(s);
                          }),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
          Expanded(
            child: _loading
                ? LoadingPlaceholder(
                    grid: false,
                    count: 8,
                    message: widget.subcategory == CardSubcategory.pokemon
                        ? 'Chargement des cartes…'
                        : null,
                  )
                : filtered.isEmpty
                    ? EmptyState(
                        icon: Icons.style_outlined,
                        title: _ownedOnly ? 'Aucune possédée' : 'Aucune carte',
                        message: _query.isNotEmpty
                            ? 'Essaie un autre filtre.'
                            : (tcgCatalogLastError(widget.subcategory) ??
                                'Ce set est vide ou le catalogue a échoué. Saisie manuelle possible.'),
                        iconColor: widget.subcategory.color,
                      )
                    : GridView.builder(
                        controller: _scrollController,
                        padding: const EdgeInsets.all(12),
                        gridDelegate:
                            CollectionGridLayout.gridDelegate(
                          context,
                          mobileColumns: 3,
                          childAspectRatio: 0.5,
                          spacing: 4,
                        ),
                        itemCount: filtered.length,
                        itemBuilder: (context, i) {
                          final card = filtered[i];
                          final owned = _ownedIds.contains(_catalogKey(card));
                          final inWishlist =
                              _wishlistIds.contains(_catalogKey(card));
                          final sel = _selectedIds.contains(card.id);
                          return TcgCatalogCardTile(
                            key: ValueKey(_catalogKey(card)),
                            name: card.name,
                            imageUrl: card.imageUrl,
                            subtitle: tcgCatalogSubtitle(
                              card,
                              blockName: widget.set.seriesName,
                              setName: widget.set.displayName,
                              setTotal: widget.set.totalCards,
                            ),
                            accent: widget.subcategory.color,
                            owned: owned,
                            inWishlist: inWishlist,
                            selectionMode: _bulkMode,
                            selected: sel,
                            onTap: () {
                              if (_bulkMode) {
                                setState(() {
                                  if (sel) {
                                    _selectedIds.remove(card.id);
                                  } else {
                                    _selectedIds.add(card.id);
                                  }
                                });
                              } else {
                                quickAddTcgCatalogCard(
                                  context,
                                  subcategory: widget.subcategory,
                                  card: card,
                                ).then((_) => _refreshOwned());
                              }
                            },
                            onLongPress: () => showCoverPreview(
                              context,
                              imageUrl: card.imageUrl,
                              title: card.name,
                            ),
                            onQuickAdd:
                                _bulkMode ? null : () => _quickAddCard(card),
                            onQuickWishlist: _bulkMode
                                ? null
                                : () => _toggleWishlist(card),
                          );
                        },
                      ),
          ),
        ],
      ),
      floatingActionButton: _bulkMode && _selectedIds.isNotEmpty
          ? FloatingActionButton.extended(
              onPressed: () {
                final picked = filtered
                    .where((c) => _selectedIds.contains(c.id))
                    .toList();
                showBulkAddCardsDialog(
                  context,
                  subcategory: widget.subcategory,
                  cards: picked,
                  onDone: () {
                    setState(() {
                      _bulkMode = false;
                      _selectedIds.clear();
                    });
                    _refreshOwned();
                  },
                );
              },
              backgroundColor: widget.subcategory.color,
              icon: const Icon(Icons.add),
              label: Text('Ajouter ${_selectedIds.length}'),
            )
          : null,
    );
  }

  Future<void> _openFilterDialog({
    required String title,
    required List<String> options,
    required Set<String> selected,
    required void Function(Set<String>) onApply,
  }) async {
    final tmp = Set<String>.from(selected);
    final result = await showDialog<Set<String>>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setStateDialog) => AlertDialog(
          title: Text(title),
          content: SizedBox(
            width: 360,
            child: SingleChildScrollView(
              child: Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final o in options)
                    FilterChip(
                      label: Text(o),
                      selected: tmp.contains(o),
                      onSelected: (on) => setStateDialog(() {
                        if (on) {
                          tmp.add(o);
                        } else {
                          tmp.remove(o);
                        }
                      }),
                    ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, <String>{}),
              child: const Text('Effacer'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Annuler'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, tmp),
              child: const Text('Appliquer'),
            ),
          ],
        ),
      ),
    );
    if (result != null) onApply(result);
  }
}
