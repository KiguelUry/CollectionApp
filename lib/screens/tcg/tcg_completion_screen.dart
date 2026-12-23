import 'package:flutter/material.dart';

import '../../models/card_subcategory.dart';
import '../../models/collection_item.dart';
import '../../models/pokemon_card_lang.dart';
import '../../models/tcg_completion_summary.dart';
import '../../models/tcg_set_info.dart';
import '../../services/tcg_completion_catalog.dart';
import '../../services/tcg_completion_service.dart';
import '../../utils/tcg_catalog_nav.dart';
import '../../widgets/app_app_bar.dart';
import '../../widgets/centered_content_container.dart';
import '../../widgets/tcg/tcg_set_logo.dart';
import 'pokemon_series_blocks_screen.dart';
import 'tcg_series_blocks_screen.dart';
import 'tcg_set_cards_screen.dart';
import 'tcg_trade_desk_screen.dart';

enum _Sort {
  closest('Presque finis'),
  mostCards('Le plus de cartes'),
  name('Nom');

  const _Sort(this.label);
  final String label;
}

enum _Scope { all, inProgress, complete }

class _Entry {
  final CardSubcategory subcategory;
  final TcgSetProgressRow row;

  const _Entry(this.subcategory, this.row);
}

/// Progression par set : ce qui est fini, ce qui est presque fini, ce qui manque.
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
  CardSubcategory? _universe;
  _Sort _sort = _Sort.closest;
  _Scope _scope = _Scope.all;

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
        stats = await TcgCompletionCatalog.enrich(stats);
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

  void _openSet(BuildContext context, CardSubcategory sub, TcgSetProgressRow row) {
    Navigator.push(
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
            imageUrl: row.imageUrl,
          ),
          tcgLang: sub == CardSubcategory.pokemon ? PokemonCardLang.fr : null,
        ),
      ),
    );
  }

  List<_Entry> _entries(List<TcgSubcategoryStats> active) {
    final out = [
      for (final stat in active)
        for (final row in stat.topSets) _Entry(stat.subcategory, row),
    ];
    int compare(_Entry a, _Entry b) => switch (_sort) {
          _Sort.closest => () {
              final byDone = (b.row.ratio ?? -1).compareTo(a.row.ratio ?? -1);
              if (byDone != 0) return byDone;
              final byOwned = b.row.owned.compareTo(a.row.owned);
              return byOwned != 0
                  ? byOwned
                  : a.row.displayName.compareTo(b.row.displayName);
            }(),
          _Sort.mostCards => b.row.owned.compareTo(a.row.owned),
          _Sort.name => a.row.displayName.compareTo(b.row.displayName),
        };
    out.sort(compare);
    return [
      for (final e in out)
        if ((_universe == null || e.subcategory == _universe) &&
            switch (_scope) {
              _Scope.all => true,
              _Scope.inProgress => !e.row.isComplete,
              _Scope.complete => e.row.isComplete,
            })
          e,
    ];
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final active = _stats.where((s) => s.hasCards).toList();
    final empty = _stats.where((s) => !s.hasCards).toList();
    final shown = _universe == null
        ? active
        : active.where((s) => s.subcategory == _universe).toList();
    final entries = _entries(active);

    final ownedCards = shown.fold<int>(0, (sum, s) => sum + s.ownedCards);
    final started = shown.fold<int>(0, (sum, s) => sum + s.topSets.length);
    final complete = shown.fold<int>(
      0,
      (sum, s) => sum + s.topSets.where((r) => r.isComplete).length,
    );
    final known = shown.fold<int>(
      0,
      (sum, s) => sum +
          s.topSets
              .where((r) => r.hasCatalogTotal)
              .fold<int>(0, (t, r) => t + r.totalCards!),
    );
    final inKnown = shown.fold<int>(
      0,
      (sum, s) => sum +
          s.topSets
              .where((r) => r.hasCatalogTotal)
              .fold<int>(0, (t, r) => t + r.owned.clamp(0, r.totalCards!)),
    );

    return Scaffold(
      appBar: AppAppBar(
        title: 'Complétion TCG',
        actions: [
          IconButton(
            tooltip: 'Desiderata amis',
            mouseCursor: SystemMouseCursors.click,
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
                    maxWidth: 1280,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (active.isEmpty)
                            Padding(
                              padding: const EdgeInsets.all(24),
                              child: Text(
                                'Ajoute des cartes depuis un catalogue pour '
                                'voir ta progression ici.',
                                textAlign: TextAlign.center,
                                style: TextStyle(color: scheme.onSurfaceVariant),
                              ),
                            )
                          else ...[
                            _Overview(
                              keyFigures: [
                                ('$ownedCards', 'cartes'),
                                ('$started', 'sets commencés'),
                                ('$complete', 'sets complets'),
                                if (known > 0)
                                  ('${(inKnown * 100 / known).round()} %',
                                      'des cartes des sets connus'),
                              ],
                            ),
                            const SizedBox(height: 14),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                ChoiceChip(
                                  key: const ValueKey('completion_scope_all'),
                                  label: const Text('Tous'),
                                  selected: _universe == null,
                                  mouseCursor: SystemMouseCursors.click,
                                  onSelected: (_) =>
                                      setState(() => _universe = null),
                                ),
                                for (final stat in active)
                                  ChoiceChip(
                                    key: ValueKey(
                                      'completion_universe_'
                                      '${stat.subcategory.dbValue}',
                                    ),
                                    avatar: Icon(
                                      stat.subcategory.icon,
                                      size: 16,
                                      color: stat.subcategory.color,
                                    ),
                                    label: Text(stat.subcategory.label),
                                    selected: _universe == stat.subcategory,
                                    mouseCursor: SystemMouseCursors.click,
                                    onSelected: (_) => setState(
                                      () => _universe = stat.subcategory,
                                    ),
                                  ),
                              ],
                            ),
                            for (final stat in shown) ...[
                              const SizedBox(height: 14),
                              _UniverseHeader(
                                stat: stat,
                                onBrowse: () =>
                                    _openCatalogBrowser(stat.subcategory),
                              ),
                            ],
                            const SizedBox(height: 16),
                            _toolbar(context, shown),
                            const SizedBox(height: 10),
                            if (entries.isEmpty)
                              Padding(
                                padding: const EdgeInsets.all(16),
                                child: Text(
                                  'Aucun set dans ce filtre.',
                                  style: TextStyle(
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ),
                              )
                            else
                              _grid(entries),
                          ],
                          if (empty.isNotEmpty) ...[
                            const SizedBox(height: 16),
                            Material(
                              color: scheme.surfaceContainerLow,
                              borderRadius: BorderRadius.circular(12),
                              child: Column(
                                children: [
                                  ListTile(
                                    key: const ValueKey('completion_other_tcg'),
                                    mouseCursor: SystemMouseCursors.click,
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
                                        mouseCursor: SystemMouseCursors.click,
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

  Widget _toolbar(BuildContext context, List<TcgSubcategoryStats> shown) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      alignment: WrapAlignment.spaceBetween,
      children: [
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final (scope, label) in const [
              (_Scope.all, 'Tous les sets'),
              (_Scope.inProgress, 'En cours'),
              (_Scope.complete, 'Complets'),
            ])
              ChoiceChip(
                label: Text(label),
                selected: _scope == scope,
                visualDensity: VisualDensity.compact,
                mouseCursor: SystemMouseCursors.click,
                onSelected: (_) => setState(() => _scope = scope),
              ),
          ],
        ),
        PopupMenuButton<_Sort>(
          key: const ValueKey('completion_sort'),
          tooltip: 'Trier',
          initialValue: _sort,
          onSelected: (v) => setState(() => _sort = v),
          itemBuilder: (_) => [
            for (final sort in _Sort.values)
              PopupMenuItem(
                value: sort,
                mouseCursor: SystemMouseCursors.click,
                child: Text(sort.label),
              ),
          ],
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.sort_rounded, size: 18),
              const SizedBox(width: 6),
              Text(
                'Trier : ${_sort.label}',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _grid(List<_Entry> entries) {
    return LayoutBuilder(
      builder: (context, constraints) {
        const gap = 10.0;
        final w = constraints.maxWidth;
        final cols = w >= 980
            ? 3
            : w >= 620
                ? 2
                : 1;
        final width = (w - gap * (cols - 1)) / cols;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final entry in entries)
              SizedBox(
                width: width,
                child: _SetCard(
                  entry: entry,
                  onTap: () =>
                      _openSet(context, entry.subcategory, entry.row),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _Overview extends StatelessWidget {
  final List<(String, String)> keyFigures;

  const _Overview({required this.keyFigures});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      key: const ValueKey('completion_overview'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        color: scheme.surfaceContainerLow,
      ),
      child: Wrap(
        spacing: 28,
        runSpacing: 10,
        children: [
          for (final (figure, label) in keyFigures)
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  figure,
                  style: const TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 12,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

class _UniverseHeader extends StatelessWidget {
  final TcgSubcategoryStats stat;
  final VoidCallback onBrowse;

  const _UniverseHeader({required this.stat, required this.onBrowse});

  @override
  Widget build(BuildContext context) {
    final sub = stat.subcategory;
    final scheme = Theme.of(context).colorScheme;
    final sets = stat.topSets;
    final complete = sets.where((r) => r.isComplete).length;
    final known = sets.where((r) => r.hasCatalogTotal);
    final total = known.fold<int>(0, (t, r) => t + r.totalCards!);
    final have = known.fold<int>(0, (t, r) => t + r.owned.clamp(0, r.totalCards!));

    return Material(
      color: sub.color.withValues(alpha: 0.14),
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        key: ValueKey('completion_browse_${sub.dbValue}'),
        onTap: onBrowse,
        mouseCursor: SystemMouseCursors.click,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
          child: Row(
            children: [
              CircleAvatar(
                radius: 18,
                backgroundColor: sub.color.withValues(alpha: 0.25),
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
                        fontWeight: FontWeight.w800,
                        fontSize: 16,
                      ),
                    ),
                    Text(
                      '${stat.ownedLabel} · ${sets.length} set'
                      '${sets.length > 1 ? 's' : ''}'
                      '${complete > 0 ? ' · $complete complet${complete > 1 ? 's' : ''}' : ''}',
                      style: TextStyle(
                        fontSize: 12,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    if (total > 0) ...[
                      const SizedBox(height: 6),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(99),
                        child: LinearProgressIndicator(
                          value: have / total,
                          minHeight: 6,
                          color: sub.color,
                          backgroundColor: sub.color.withValues(alpha: 0.2),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Text(
                'Parcourir',
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: scheme.onSurface,
                ),
              ),
              Icon(Icons.chevron_right, color: scheme.onSurfaceVariant),
            ],
          ),
        ),
      ),
    );
  }
}

class _SetCard extends StatelessWidget {
  final _Entry entry;
  final VoidCallback onTap;

  const _SetCard({required this.entry, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final row = entry.row;
    final sub = entry.subcategory;
    final accent = sub.color;
    final missing = row.hasCatalogTotal
        ? (row.totalCards! - row.owned).clamp(0, row.totalCards!)
        : null;
    final code = row.setCode;
    final showCode = code != null &&
        code.isNotEmpty &&
        code.toLowerCase() != row.displayName.toLowerCase();

    return Material(
      color: scheme.surfaceContainerLow,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        key: ValueKey('completion_set_${sub.dbValue}_${row.setKey}'),
        onTap: onTap,
        mouseCursor: SystemMouseCursors.click,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  if (row.imageUrl != null) ...[
                    SizedBox(
                      width: 84,
                      height: 64,
                      child: TcgSetLogo.forSet(
                        subcategory: sub,
                        set: TcgSetInfo(
                          id: row.catalogId ?? row.setKey,
                          name: row.displayName,
                          code: row.setCode,
                          seriesName: '',
                          imageUrl: row.imageUrl,
                        ),
                        fallbackColor: accent,
                      ),
                    ),
                    const SizedBox(width: 10),
                  ] else ...[
                    Icon(sub.icon, color: accent),
                    const SizedBox(width: 10),
                  ],
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          row.displayName,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                        Text(
                          [
                            sub.label,
                            if (showCode) code,
                          ].join(' · '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (row.isComplete)
                    const Icon(Icons.check_circle, color: Colors.greenAccent),
                ],
              ),
              const SizedBox(height: 8),
              if (row.hasCatalogTotal) ...[
                ClipRRect(
                  borderRadius: BorderRadius.circular(99),
                  child: LinearProgressIndicator(
                    value: row.ratio,
                    minHeight: 7,
                    color: row.isComplete
                        ? Colors.greenAccent.shade400
                        : Color.lerp(accent, Colors.white, 0.2),
                    backgroundColor: accent.withValues(alpha: 0.2),
                  ),
                ),
                const SizedBox(height: 6),
              ],
              Text(
                row.hasCatalogTotal
                    ? '${row.owned} / ${row.totalCards} · ${row.percentLabel}'
                        '${row.isComplete ? ' · complet' : ' · il en manque $missing'}'
                    : '${row.owned} carte${row.owned > 1 ? 's' : ''} · total inconnu',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: scheme.onSurface,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
