import 'package:flutter/material.dart';

import '../../constants/book_accent.dart';
import 'books_hub_common.dart';
import 'books_hub_data.dart';

/// Grille compacte : autant de colonnes que la largeur le permet.
class _Tiles extends StatelessWidget {
  const _Tiles({required this.count, required this.builder});

  final int count;
  final Widget Function(int index) builder;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        const gap = 10.0;
        final columns = (constraints.maxWidth / 300).floor().clamp(1, 4);
        final width =
            (constraints.maxWidth - gap * (columns - 1)) / columns - 0.1;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (var i = 0; i < count; i++)
              SizedBox(width: width, child: builder(i)),
          ],
        );
      },
    );
  }
}

class _BookTile extends StatelessWidget {
  const _BookTile({
    super.key,
    required this.series,
    required this.number,
    required this.coverUrl,
    required this.tag,
    required this.tagColor,
    required this.tagIcon,
    required this.onTap,
  });

  final BooksHubSeries series;
  final int number;
  final String? coverUrl;
  final String tag;
  final Color tagColor;
  final IconData tagIcon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return BooksHubTappable(
      onTap: onTap,
      radius: 12,
      child: Ink(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            BooksHubCover(
              url: coverUrl,
              title: series.title,
              colorKey: series.id,
              width: 46,
              height: 68,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Tome $number',
                    style: const TextStyle(
                      fontWeight: FontWeight.w900,
                      fontSize: 15,
                    ),
                  ),
                  Text(
                    series.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: theme.colorScheme.onSurfaceVariant,
                      fontSize: 12,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Icon(tagIcon, size: 13, color: tagColor),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          tag,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: tagColor,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// « Prochain tome à trouver », un par série.
class BooksHubToFind extends StatelessWidget {
  const BooksHubToFind({super.key, required this.data, required this.actions});

  final BooksHubData data;
  final BooksHubActions actions;

  @override
  Widget build(BuildContext context) {
    final list = data.toFind.take(8).toList();
    return Column(
      key: const ValueKey('books_hub_to_find'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        BooksHubSectionTitle(
          'Prochain tome à trouver',
          icon: Icons.manage_search_rounded,
          trailing: BooksHubLink(
            label: 'Tous les trous',
            onTap: () => actions.open(BooksHubDestination.holes),
          ),
        ),
        _Tiles(
          count: list.length,
          builder: (i) {
            final s = list[i];
            final v = s.nextToFind!;
            final wished = v.slot == BooksHubSlot.wishlist;
            return _BookTile(
              key: ValueKey('books_find_${s.id}'),
              series: s,
              number: v.number,
              coverUrl: v.coverUrl ?? s.series.coverUrl,
              tag: s.nextToFindIsGap
                  ? (wished ? 'Trou dans la série · wishlist' : 'Trou dans la série')
                  : wished
                      ? 'La suite · en wishlist'
                      : 'La suite',
              tagColor: s.nextToFindIsGap
                  ? const Color(0xFFEF6C45)
                  : wished
                      ? const Color(0xFFF472B6)
                      : BookAccent.primary,
              tagIcon: s.nextToFindIsGap
                  ? Icons.extension_rounded
                  : wished
                      ? Icons.favorite_rounded
                      : Icons.arrow_forward_rounded,
              onTap: () => actions.openSeries(s),
            );
          },
        ),
      ],
    );
  }
}

/// Sorties datées des séries suivies.
class BooksHubUpcoming extends StatelessWidget {
  const BooksHubUpcoming({
    super.key,
    required this.data,
    required this.actions,
  });

  final BooksHubData data;
  final BooksHubActions actions;

  static String _date(DateTime? d) {
    if (d == null) return 'À paraître';
    String two(int n) => n.toString().padLeft(2, '0');
    return 'Sortie le ${two(d.day)}/${two(d.month)}/${d.year}';
  }

  @override
  Widget build(BuildContext context) {
    final list = data.upcoming.take(4).toList();
    return Column(
      key: const ValueKey('books_hub_upcoming'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        BooksHubSectionTitle(
          'Bientôt en librairie',
          icon: Icons.event_rounded,
          trailing: BooksHubLink(
            label: 'Découvrir',
            onTap: () => actions.open(BooksHubDestination.discover),
          ),
        ),
        _Tiles(
          count: list.length,
          builder: (i) {
            final release = list[i];
            final s = release.series;
            final v = release.volume;
            return _BookTile(
              key: ValueKey('books_upcoming_${s.id}_${v.number}'),
              series: s,
              number: v.number,
              coverUrl: v.coverUrl ?? s.series.coverUrl,
              tag: _date(v.releaseDate),
              tagColor: const Color(0xFFA78BFA),
              tagIcon: Icons.hourglass_top_rounded,
              onTap: () => actions.openSeries(s),
            );
          },
        ),
      ],
    );
  }
}

/// Derniers livres rangés, posés de face sur une planche.
class BooksHubRecentShelf extends StatelessWidget {
  const BooksHubRecentShelf({
    super.key,
    required this.data,
    required this.actions,
  });

  final BooksHubData data;
  final BooksHubActions actions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      key: const ValueKey('books_hub_recent'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const BooksHubSectionTitle(
          'Ajoutés récemment',
          icon: Icons.new_releases_outlined,
        ),
        LayoutBuilder(
          builder: (context, constraints) {
            const gap = 12.0;
            final columns =
                ((constraints.maxWidth + gap) / (96 + gap)).floor().clamp(3, 12);
            final width =
                (constraints.maxWidth - gap * (columns - 1)) / columns - 0.1;
            final coverWidth = width.clamp(0.0, 110.0);
            final list = data.recent.take(columns).toList();
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    for (var i = 0; i < list.length; i++) ...[
                      if (i > 0) const SizedBox(width: gap),
                      SizedBox(
                        width: width,
                        child: Center(
                          child: BooksHubTappable(
                            key: ValueKey('books_recent_${list[i].item.id}'),
                            onTap: () => actions.openSeries(list[i].series),
                            tooltip: list[i].item.title,
                            radius: 5,
                            child: BooksHubCover(
                              url: list[i].coverUrl,
                              title: list[i].series.title,
                              colorKey: list[i].series.id,
                              width: coverWidth,
                              height: coverWidth * 1.48,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                const BooksHubPlank(),
                const SizedBox(height: 6),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (var i = 0; i < list.length; i++) ...[
                      if (i > 0) const SizedBox(width: gap),
                      SizedBox(
                        width: width,
                        child: Text(
                          list[i].number == null || list[i].series.isOneShot
                              ? list[i].series.title
                              : '${list[i].series.title} · T.${list[i].number}',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontSize: 11,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            );
          },
        ),
      ],
    );
  }
}

/// Première visite : une étagère vide et trois façons de la remplir.
class BooksHubEmpty extends StatelessWidget {
  const BooksHubEmpty({super.key, required this.data, required this.actions});

  final BooksHubData data;
  final BooksHubActions actions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final followed = data.followedWithoutVolume;
    ButtonStyle style() => FilledButton.styleFrom(
          enabledMouseCursor: SystemMouseCursors.click,
        );
    return Column(
      key: const ValueKey('books_hub_empty'),
      children: [
        const SizedBox(height: 8),
        ExcludeSemantics(
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (final h in const [96.0, 112.0, 104.0, 120.0, 90.0, 108.0])
                Container(
                  width: 26,
                  height: h,
                  margin: const EdgeInsets.symmetric(horizontal: 2),
                  decoration: BoxDecoration(
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(4),
                    ),
                    border: Border.all(
                      color: theme.colorScheme.outlineVariant,
                    ),
                  ),
                  child: Icon(
                    Icons.add_rounded,
                    size: 14,
                    color: theme.colorScheme.outline,
                  ),
                ),
            ],
          ),
        ),
        const BooksHubPlank(),
        const SizedBox(height: 18),
        Text(
          'Ton étagère attend son premier livre',
          textAlign: TextAlign.center,
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w900,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          followed > 0
              ? 'Tu suis déjà $followed série${followed > 1 ? 's' : ''}. '
                  'Marque un tome comme possédé pour le voir ici.'
              : 'Ajoute un manga, une BD, un comics ou un roman : tes séries, '
                  'ta pile à lire et les tomes manquants s’afficheront ici.',
          textAlign: TextAlign.center,
          style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
        ),
        const SizedBox(height: 16),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 10,
          runSpacing: 10,
          children: [
            FilledButton.icon(
              key: const ValueKey('books_empty_search'),
              style: style(),
              onPressed: () => actions.searchCatalog(null),
              icon: const Icon(Icons.search_rounded),
              label: const Text('Chercher un livre'),
            ),
            FilledButton.tonalIcon(
              key: const ValueKey('books_empty_scan'),
              style: style(),
              onPressed: actions.scanIsbn,
              icon: const Icon(Icons.qr_code_scanner_rounded),
              label: const Text('Scanner un ISBN'),
            ),
            FilledButton.tonalIcon(
              key: const ValueKey('books_empty_discover'),
              style: style(),
              onPressed: () => actions.open(BooksHubDestination.discover),
              icon: const Icon(Icons.explore_rounded),
              label: const Text('Découvrir'),
            ),
          ],
        ),
      ],
    );
  }
}
