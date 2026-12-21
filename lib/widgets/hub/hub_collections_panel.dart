import 'package:flutter/material.dart';

import '../../models/collection_category.dart';
import '../../utils/category_hub_order.dart';
import '../../utils/collection_grid_layout.dart';
import '../../utils/hub_home_sections.dart';

import 'hub_category_tile.dart';

/// Grille d’accueil : « Mes collections » + tiroir « Explorer d’autres collections ».
class HubCollectionsPanel extends StatefulWidget {
  final List<HubTileEntry> tiles;
  final Map<CollectionCategory, int> ownedCounts;
  final Map<CollectionCategory, int> wishlistCounts;
  final Map<CollectionCategory, int> duplicateCounts;
  final Map<String, int> customCounts;
  final int boardgameExpansionCount;
  final void Function(HubTileEntry entry) onOpen;
  final VoidCallback onManage;
  final void Function(int from, int to)? onReorderPopulated;

  const HubCollectionsPanel({
    super.key,
    required this.tiles,
    required this.ownedCounts,
    required this.wishlistCounts,
    this.duplicateCounts = const {},
    this.customCounts = const {},
    this.boardgameExpansionCount = 0,
    required this.onOpen,
    required this.onManage,
    this.onReorderPopulated,
  });

  @override
  State<HubCollectionsPanel> createState() => _HubCollectionsPanelState();
}

class _HubCollectionsPanelState extends State<HubCollectionsPanel> {
  bool _explorerOpen = false;

  @override
  Widget build(BuildContext context) {
    final sections = splitHubHomeTiles(
      tiles: widget.tiles,
      ownedCounts: widget.ownedCounts,
      wishlistCounts: widget.wishlistCounts,
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final cols = CollectionGridLayout.hubColumnsForWidth(
          constraints.maxWidth,
        );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _sectionHeader(
              title: 'Mes collections',
              trailing: TextButton.icon(
                key: const Key('hub-manage-collections'),
                onPressed: widget.onManage,
                icon: const Icon(Icons.tune_rounded, size: 18),
                label: const Text('Gérer'),
                style: TextButton.styleFrom(
                  foregroundColor: Colors.white70,
                  visualDensity: VisualDensity.compact,
                ),
              ),
            ),
            const SizedBox(height: 10),
            if (sections.populated.isEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 8, 4, 16),
                child: Text(
                  'Aucune collection peuplée pour l’instant. '
                  'Ouvre « Explorer d’autres collections » pour commencer.',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.55),
                    fontSize: 13,
                    height: 1.35,
                  ),
                ),
              )
            else
              _grid(
                entries: sections.populated,
                cols: cols,
                compact: false,
                reorderable: widget.onReorderPopulated != null,
              ),
            if (sections.empty.isNotEmpty) ...[
              const SizedBox(height: 18),
              Material(
                color: const Color(0xFF16161B),
                borderRadius: BorderRadius.circular(14),
                child: InkWell(
                  key: const Key('hub-explorer-toggle'),
                  borderRadius: BorderRadius.circular(14),
                  onTap: () => setState(() => _explorerOpen = !_explorerOpen),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Explorer d’autres collections (${sections.empty.length})',
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w700,
                              fontSize: 14,
                            ),
                          ),
                        ),
                        Icon(
                          _explorerOpen
                              ? Icons.expand_less_rounded
                              : Icons.expand_more_rounded,
                          color: Colors.white70,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              if (_explorerOpen) ...[
                const SizedBox(height: 10),
                _grid(
                  entries: sections.empty,
                  cols: cols,
                  compact: true,
                  reorderable: false,
                ),
              ],
            ],
          ],
        );
      },
    );
  }

  Widget _sectionHeader({required String title, required Widget trailing}) {
    return Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w800,
              fontSize: 16,
            ),
          ),
        ),
        trailing,
      ],
    );
  }

  Widget _grid({
    required List<HubTileEntry> entries,
    required int cols,
    required bool compact,
    required bool reorderable,
  }) {
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      addAutomaticKeepAlives: false,
      itemCount: entries.length,
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: cols,
        crossAxisSpacing: compact ? 10 : 14,
        mainAxisSpacing: compact ? 10 : 14,
        childAspectRatio: compact ? 1.18 : 0.88,
      ),
      itemBuilder: (context, index) {
        final tile = _tileFor(
          entries[index],
          compact: compact,
          shortExtra: compact || cols <= 2,
        );
        if (!reorderable) return tile;
        return _wrapDraggable(index, tile);
      },
    );
  }

  Widget _wrapDraggable(int index, Widget child) {
    return LongPressDraggable<int>(
      data: index,
      delay: const Duration(milliseconds: 220),
      feedback: Material(
        elevation: 8,
        color: Colors.transparent,
        child: SizedBox(width: 148, height: 152, child: child),
      ),
      childWhenDragging: Opacity(opacity: 0.35, child: child),
      child: DragTarget<int>(
        onWillAcceptWithDetails: (d) => d.data != index,
        onAcceptWithDetails: (d) =>
            widget.onReorderPopulated?.call(d.data, index),
        builder: (context, candidate, rejected) {
          return AnimatedContainer(
            duration: const Duration(milliseconds: 120),
            decoration: candidate.isNotEmpty
                ? BoxDecoration(
                    border: Border.all(color: Colors.white54, width: 2),
                    borderRadius: BorderRadius.circular(20),
                  )
                : null,
            child: child,
          );
        },
      ),
    );
  }

  Widget _tileFor(
    HubTileEntry entry, {
    required bool compact,
    bool shortExtra = false,
  }) {
    if (entry.customType != null) {
      final type = entry.customType!;
      final count = widget.customCounts[type.id] ?? 0;
      final countLabel = count == 0
          ? 'Vide'
          : (count == 1 ? '1 objet' : '$count objets');
      return HubCategoryTile(
        label: type.name,
        icon: type.icon,
        color: type.color,
        countLabel: countLabel,
        compact: compact,
        onTap: () => widget.onOpen(entry),
      );
    }

    final category = entry.category!;
    final count = widget.ownedCounts[category] ?? 0;
    final wishCount = widget.wishlistCounts[category] ?? 0;
    final dup = widget.duplicateCounts[category] ?? 0;
    final countLabel = category.countSummary(count);
    final wishLabel = wishCount > 0 ? '♥ $wishCount en wishlist' : null;
    final expansionCount = category == CollectionCategory.boardgame
        ? widget.boardgameExpansionCount
        : 0;
    final extra = hubCategoryExtraParts(
      duplicates: dup,
      expansions: expansionCount,
      compact: shortExtra,
    );

    return HubCategoryTile(
      label: category.label,
      icon: category.icon,
      color: category.color,
      countLabel: countLabel,
      wishLabel: wishLabel,
      extraLabel: extra.isEmpty ? null : extra.join(' · '),
      compact: compact,
      onTap: () => widget.onOpen(entry),
    );
  }
}
