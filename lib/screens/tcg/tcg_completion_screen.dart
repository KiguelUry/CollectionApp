import 'package:flutter/material.dart';

import '../../models/card_subcategory.dart';
import '../../models/collection_item.dart';
import '../../models/pokemon_card_lang.dart';
import '../../models/tcg_completion_summary.dart';
import '../../models/tcg_set_info.dart';
import '../../services/onepiece_tcg_service.dart';
import '../../services/pokemon_tcg_service.dart';
import '../../services/tcg_completion_service.dart';
import '../../utils/tcg_catalog_nav.dart';
import '../../widgets/app_app_bar.dart';
import '../../widgets/centered_content_container.dart';
import 'pokemon_series_blocks_screen.dart';
import 'tcg_series_blocks_screen.dart';
import 'tcg_set_cards_screen.dart';
import 'tcg_trade_desk_screen.dart';

/// Vue progression par univers TCG (données collection, sans quota API).
class TcgCompletionScreen extends StatefulWidget {
  /// Injection tests : collection locale, sans Supabase ni catalogue.
  final List<CollectionItem>? debugItems;
  final Map<CardSubcategory, List<TcgSetInfo>>? debugCatalog;

  const TcgCompletionScreen({
    super.key,
    this.debugItems,
    this.debugCatalog,
  });

  @override
  State<TcgCompletionScreen> createState() => _TcgCompletionScreenState();
}

class _TcgCompletionScreenState extends State<TcgCompletionScreen> {
  List<TcgSubcategoryStats> _stats = [];
  bool _loading = true;
  bool _othersOpen = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      var stats = widget.debugItems != null
          ? TcgCompletionService.computeFromItems(widget.debugItems!)
          : await TcgCompletionService().fetchSubcategoryStats();
      if (widget.debugCatalog != null) {
        stats = TcgCompletionService.applyCatalog(
          stats: stats,
          catalog: widget.debugCatalog!,
        );
      } else if (widget.debugItems == null) {
        stats = await _enrichWithCatalog(stats);
      }
      if (mounted) {
        setState(() {
          _stats = stats;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<List<TcgSubcategoryStats>> _enrichWithCatalog(
    List<TcgSubcategoryStats> stats,
  ) async {
    final catalog = <CardSubcategory, List<TcgSetInfo>>{};
    for (final stat in stats.where((s) => s.hasCards)) {
      try {
        final blocks = await _loadBlocks(stat.subcategory);
        var sets = [
          for (final block in blocks) ...block.sets,
        ];
        if (stat.subcategory == CardSubcategory.onepiece) {
          sets = await _withOnePieceTotals(sets, stat);
        }
        catalog[stat.subcategory] = sets;
      } catch (_) {}
    }
    if (catalog.isEmpty) return stats;
    return TcgCompletionService.applyCatalog(stats: stats, catalog: catalog);
  }

  Future<List<TcgSetInfo>> _withOnePieceTotals(
    List<TcgSetInfo> sets,
    TcgSubcategoryStats stat,
  ) async {
    final ownedKeys = {
      for (final row in stat.topSets) ...[
        row.setKey.toLowerCase(),
        if (row.setCode != null) row.setCode!.toLowerCase(),
        if (row.setName != null) row.setName!.toLowerCase(),
        if (row.catalogId != null) row.catalogId!.toLowerCase(),
      ],
    };
    final out = <TcgSetInfo>[];
    for (final set in sets) {
      final touched = ownedKeys.contains(set.id.toLowerCase()) ||
          ownedKeys.contains(set.displayName.toLowerCase()) ||
          (set.code != null && ownedKeys.contains(set.code!.toLowerCase()));
      if (!touched || (set.totalCards != null && set.totalCards! > 0)) {
        out.add(set);
        continue;
      }
      final total = await OnepieceTcgService.fetchSetCardCount(set.id);
      out.add(
        total == null
            ? set
            : TcgSetInfo(
                id: set.id,
                name: set.name,
                nameFr: set.nameFr,
                code: set.code,
                seriesName: set.seriesName,
                imageUrl: set.imageUrl,
                symbolUrl: set.symbolUrl,
                releaseDate: set.releaseDate,
                totalCards: total,
              ),
      );
    }
    return out;
  }

  Future<List<TcgSeriesBlock>> _loadBlocks(CardSubcategory sub) {
    if (sub == CardSubcategory.pokemon) {
      return PokemonTcgService.fetchBlocks(lang: PokemonCardLang.fr);
    }
    final load = tcgLoadBlocksFor(sub);
    if (load == null) return Future.value(const []);
    return load();
  }

  void _openCatalogBrowser(CardSubcategory sub) {
    if (sub == CardSubcategory.pokemon) {
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const PokemonSeriesBlocksScreen()),
      );
      return;
    }
    final loadBlocks = tcgLoadBlocksFor(sub);
    if (loadBlocks == null) return;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => TcgSeriesBlocksScreen(
          subcategory: sub,
          loadBlocks: loadBlocks,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final totalOwned = _stats.fold<int>(0, (sum, s) => sum + s.ownedCards);
    final active = _stats.where((s) => s.hasCards).toList();
    final empty = _stats.where((s) => !s.hasCards).toList();
    final setsTouched =
        active.fold<int>(0, (sum, s) => sum + s.setsTouched);
    final keyFigures =
        '$totalOwned carte${totalOwned > 1 ? 's' : ''} · $setsTouched set${setsTouched > 1 ? 's' : ''} touché${setsTouched > 1 ? 's' : ''} · ${active.length} univers';

    return Scaffold(
      appBar: AppAppBar(
        title: 'Complétion TCG',
        actions: [
          IconButton(
            tooltip: 'Desiderata amis',
            icon: const Icon(Icons.swap_horiz_rounded),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const TcgTradeDeskScreen()),
            ),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                children: [
                  CenteredContentContainer(
                    maxWidth: 1200,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (totalOwned > 0)
                            Card(
                              child: Padding(
                                padding: const EdgeInsets.all(16),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      keyFigures,
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleMedium
                                          ?.copyWith(
                                            fontWeight: FontWeight.bold,
                                          ),
                                    ),
                                    const SizedBox(height: 12),
                                    OutlinedButton.icon(
                                      onPressed: () => Navigator.push(
                                        context,
                                        MaterialPageRoute(
                                          builder: (_) =>
                                              const TcgTradeDeskScreen(),
                                        ),
                                      ),
                                      icon: const Icon(
                                        Icons.swap_horiz_rounded,
                                      ),
                                      label: const Text(
                                        'Desiderata · chase & prêts',
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          const SizedBox(height: 8),
                          for (final stat in active)
                            _SubcategoryCard(
                              stat: stat,
                              onBrowse: () =>
                                  _openCatalogBrowser(stat.subcategory),
                            ),
                          if (active.isEmpty)
                            Padding(
                              padding: const EdgeInsets.all(24),
                              child: Text(
                                'Ajoute des cartes depuis un catalogue pour voir ta progression ici.',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                          if (empty.isNotEmpty) ...[
                            const SizedBox(height: 8),
                            Material(
                              color: scheme.surfaceContainerLow,
                              borderRadius: BorderRadius.circular(12),
                              child: Column(
                                children: [
                                  ListTile(
                                    key: const ValueKey('completion_other_tcg'),
                                    title: Text(
                                      'Autres TCG (${empty.length})',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    trailing: Icon(
                                      _othersOpen
                                          ? Icons.expand_less
                                          : Icons.expand_more,
                                    ),
                                    onTap: () => setState(
                                      () => _othersOpen = !_othersOpen,
                                    ),
                                  ),
                                  if (_othersOpen)
                                    for (final stat in empty)
                                      ListTile(
                                        leading: Icon(
                                          stat.subcategory.icon,
                                          color: stat.subcategory.color,
                                        ),
                                        title: Text(stat.subcategory.label),
                                        subtitle: const Text(
                                          'Aucune carte — parcourir le catalogue',
                                        ),
                                        onTap: () => _openCatalogBrowser(
                                          stat.subcategory,
                                        ),
                                      ),
                                ],
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}

class _SubcategoryCard extends StatelessWidget {
  final TcgSubcategoryStats stat;
  final VoidCallback onBrowse;

  const _SubcategoryCard({
    required this.stat,
    required this.onBrowse,
  });

  void _openSet(BuildContext context, TcgSetProgressRow row) {
    final sub = stat.subcategory;
    final set = TcgSetInfo(
      id: row.catalogId ?? row.setKey,
      name: row.displayName,
      code: row.setCode ?? row.setKey,
      seriesName: '',
      totalCards: row.totalCards,
    );
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => TcgSetCardsScreen(
          subcategory: sub,
          set: set,
          tcgLang: sub == CardSubcategory.pokemon ? PokemonCardLang.fr : null,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final sub = stat.subcategory;
    final scheme = Theme.of(context).colorScheme;

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            InkWell(
              onTap: onBrowse,
              borderRadius: BorderRadius.circular(12),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 18,
                    backgroundColor: sub.color.withValues(alpha: 0.15),
                    child: Icon(sub.icon, size: 20, color: sub.color),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          sub.label,
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 16,
                          ),
                        ),
                        Text(
                          '${stat.ownedLabel} · ${stat.setsLabel}',
                          style: TextStyle(
                            fontSize: 12,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Icon(Icons.chevron_right, color: scheme.onSurfaceVariant),
                ],
              ),
            ),
            if (stat.topSets.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(
                'Sets touchés — tape pour compléter',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 8),
              for (final row in stat.topSets)
                _SetProgressTile(
                  row: row,
                  accent: sub.color,
                  onTap: () => _openSet(context, row),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

class _SetProgressTile extends StatelessWidget {
  final TcgSetProgressRow row;
  final Color accent;
  final VoidCallback onTap;

  const _SetProgressTile({
    required this.row,
    required this.accent,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final code = row.setCode;
    final showCode = code != null &&
        code.isNotEmpty &&
        code.toLowerCase() != row.displayName.toLowerCase();
    final trailing = row.hasCatalogTotal
        ? '${row.owned} / ${row.totalCards} · ${row.percentLabel}'
        : (row.owned == 1 ? '1 carte' : '${row.owned} cartes');

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(10),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(
                              text: row.displayName,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 13,
                              ),
                            ),
                            if (showCode)
                              TextSpan(
                                text: '  $code',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                          ],
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      trailing,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
                if (row.hasCatalogTotal) ...[
                  const SizedBox(height: 6),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(99),
                    child: LinearProgressIndicator(
                      value: row.ratio,
                      minHeight: 6,
                      color: accent,
                      backgroundColor: accent.withValues(alpha: 0.16),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
