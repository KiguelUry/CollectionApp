import 'package:flutter/material.dart';

import '../../constants/book_accent.dart';
import 'books_hub_common.dart';
import 'books_hub_data.dart';

/// Bandeau d'accueil : compteurs, recherche rapide et scan.
class BooksHubHero extends StatelessWidget {
  const BooksHubHero({super.key, required this.data, required this.actions});

  /// `null` tant que la collection n'est pas chargée.
  final BooksHubData? data;
  final BooksHubActions actions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final d = data;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            BookAccent.primary.withValues(alpha: 0.26),
            theme.colorScheme.surfaceContainerLow,
          ],
        ),
        border: Border.all(
          color: BookAccent.primary.withValues(alpha: 0.3),
        ),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final search = BooksHubSearch(data: d, actions: actions);
          if (d == null || !d.hasOwned) return search;
          final stats = _Stats(data: d);
          if (constraints.maxWidth < 860) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [stats, const SizedBox(height: 12), search],
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(flex: 5, child: stats),
              const SizedBox(width: 18),
              Expanded(flex: 4, child: search),
            ],
          );
        },
      ),
    );
  }
}

class _Stats extends StatelessWidget {
  const _Stats({required this.data});

  final BooksHubData data;

  @override
  Widget build(BuildContext context) {
    final values = [
      ('tomes', data.ownedVolumes, data.ownedVolumes > 1 ? 'Tomes' : 'Tome'),
      ('series', data.seriesCount, data.seriesCount > 1 ? 'Séries' : 'Série'),
      (
        'complete',
        data.completeCount,
        data.completeCount > 1 ? 'Complètes' : 'Complète',
      ),
      ('read', data.readVolumes, data.readVolumes > 1 ? 'Lus' : 'Lu'),
    ];
    final theme = Theme.of(context);
    return Row(
      key: const ValueKey('books_hub_stats'),
      children: [
        for (final (key, value, label) in values)
          Expanded(
            child: Column(
              key: ValueKey('books_stat_$key'),
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    '$value',
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// Recherche dans ses séries, avec relais vers le catalogue en ligne.
class BooksHubSearch extends StatefulWidget {
  const BooksHubSearch({super.key, required this.data, required this.actions});

  final BooksHubData? data;
  final BooksHubActions actions;

  @override
  State<BooksHubSearch> createState() => _BooksHubSearchState();
}

class _BooksHubSearchState extends State<BooksHubSearch> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _searchOnline() {
    final q = _controller.text.trim();
    widget.actions.searchCatalog(q.isEmpty ? null : q);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final query = _controller.text.trim();
    final matches = widget.data?.search(query) ?? const <BooksHubSeries>[];
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: TextField(
                key: const ValueKey('books_hub_search'),
                controller: _controller,
                textInputAction: TextInputAction.search,
                onChanged: (_) => setState(() {}),
                onSubmitted: (_) => _searchOnline(),
                decoration: InputDecoration(
                  hintText: 'Titre, série, auteur…',
                  isDense: true,
                  filled: true,
                  fillColor: theme.colorScheme.surface.withValues(alpha: 0.7),
                  prefixIcon: const Icon(Icons.search_rounded),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide.none,
                  ),
                  suffixIcon: query.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'Effacer',
                          mouseCursor: SystemMouseCursors.click,
                          icon: const Icon(Icons.close_rounded, size: 18),
                          onPressed: () => setState(_controller.clear),
                        ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            IconButton.filled(
              key: const ValueKey('books_hub_scan'),
              tooltip: 'Scanner ISBN',
              mouseCursor: SystemMouseCursors.click,
              style: IconButton.styleFrom(
                backgroundColor: BookAccent.primary,
                foregroundColor: Colors.white,
              ),
              onPressed: widget.actions.scanIsbn,
              icon: const Icon(Icons.qr_code_scanner_rounded),
            ),
          ],
        ),
        if (query.isNotEmpty)
          Material(
            type: MaterialType.transparency,
            child: Column(
              children: [
                for (final s in matches.take(5))
                  ListTile(
                    key: ValueKey('books_search_hit_${s.id}'),
                    dense: true,
                    mouseCursor: SystemMouseCursors.click,
                    leading: BooksHubCover(
                      url: s.series.coverUrl,
                      title: s.title,
                      colorKey: s.id,
                      width: 30,
                      height: 44,
                    ),
                    title: Text(
                      s.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(
                      [
                        ?s.author,
                        s.stats.ownedCount == 0
                            ? 'Suivie, aucun tome'
                            : '${s.stats.ownedLabel} possédé(s)',
                      ].join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    onTap: () => widget.actions.openSeries(s),
                  ),
                ListTile(
                  key: const ValueKey('books_search_online'),
                  dense: true,
                  mouseCursor: SystemMouseCursors.click,
                  leading: const Icon(Icons.travel_explore_rounded),
                  title: Text(
                    'Chercher « $query » dans le catalogue',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  onTap: _searchOnline,
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// Accès à toutes les pages Livres.
class BooksHubDestinations extends StatelessWidget {
  const BooksHubDestinations({
    super.key,
    required this.data,
    required this.actions,
  });

  final BooksHubData? data;
  final BooksHubActions actions;

  @override
  Widget build(BuildContext context) {
    final d = data;
    String? badge(int? n) => n == null || n == 0 ? null : '$n';
    final entries = [
      (
        BooksHubDestination.collection,
        'Ma collection',
        Icons.auto_stories_rounded,
        BookAccent.primary,
        badge(d == null ? null : d.seriesCount + d.oneShots.length),
      ),
      (
        BooksHubDestination.wishlist,
        'Wishlist',
        Icons.favorite_rounded,
        const Color(0xFFEC4899),
        null,
      ),
      (
        BooksHubDestination.readingPile,
        'Pile à lire',
        Icons.bookmarks_rounded,
        const Color(0xFFF59E0B),
        badge(d?.pile.length),
      ),
      (
        BooksHubDestination.holes,
        'Trous',
        Icons.extension_rounded,
        const Color(0xFFEF6C45),
        badge(d?.gapCount),
      ),
      (
        BooksHubDestination.discover,
        'Découvrir',
        Icons.explore_rounded,
        const Color(0xFF8B5CF6),
        null,
      ),
      (
        BooksHubDestination.readingHub,
        'Hub Lecture',
        Icons.local_library_rounded,
        const Color(0xFF3B82F6),
        null,
      ),
      (
        BooksHubDestination.lists,
        'Mes listes',
        Icons.format_list_bulleted_rounded,
        const Color(0xFF14B8A6),
        null,
      ),
      (
        BooksHubDestination.history,
        'Modifs',
        Icons.restore_rounded,
        const Color(0xFF94A3B8),
        null,
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        const gap = 8.0;
        final columns = constraints.maxWidth >= 1000 ? 8 : 4;
        final width =
            (constraints.maxWidth - gap * (columns - 1)) / columns - 0.1;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final (destination, label, icon, color, count) in entries)
              SizedBox(
                width: width,
                child: _DestinationTile(
                  key: ValueKey('books_dest_${destination.name}'),
                  label: label,
                  icon: icon,
                  color: color,
                  badge: count,
                  onTap: () => actions.open(destination),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _DestinationTile extends StatelessWidget {
  const _DestinationTile({
    super.key,
    required this.label,
    required this.icon,
    required this.color,
    required this.badge,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final Color color;
  final String? badge;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    Widget glyph = Icon(icon, color: color, size: 24);
    if (badge != null) {
      glyph = Badge(
        label: Text(badge!),
        backgroundColor: color,
        textColor: Colors.white,
        offset: const Offset(10, -6),
        child: glyph,
      );
    }
    return BooksHubTappable(
      onTap: onTap,
      radius: 14,
      child: Ink(
        padding: const EdgeInsets.fromLTRB(4, 12, 4, 8),
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(14),
          border: Border(
            bottom: BorderSide(color: color.withValues(alpha: 0.8), width: 3),
          ),
        ),
        child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    glyph,
                    const SizedBox(height: 6),
                    SizedBox(
                      width: double.infinity,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          label,
                          maxLines: 1,
                          textAlign: TextAlign.center,
                          style: theme.textTheme.labelMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                            fontSize: 11.5,
                          ),
                        ),
                      ),
                    ),
                  ],
        ),
      ),
    );
  }
}
