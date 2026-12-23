import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../constants/book_accent.dart';
import 'books_hub_common.dart';
import 'books_hub_data.dart';

/// « En cours de lecture » : la reprise de chaque série, marque-page compris.
class BooksHubReading extends StatelessWidget {
  const BooksHubReading({
    super.key,
    required this.data,
    required this.actions,
  });

  final BooksHubData data;
  final BooksHubActions actions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final reading = data.reading.take(3).toList();
    return Column(
      key: const ValueKey('books_hub_reading'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const BooksHubSectionTitle(
          'En cours de lecture',
          icon: Icons.bookmark_rounded,
        ),
        if (reading.isEmpty)
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerLow,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Text(
              'Aucun marque-page pour l’instant. Marque un tome comme lu et '
              'la suite de la série apparaîtra ici.',
              style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
            ),
          )
        else
          for (final s in reading)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _ReadingCard(series: s, actions: actions),
            ),
      ],
    );
  }
}

class _ReadingCard extends StatelessWidget {
  const _ReadingCard({required this.series, required this.actions});

  final BooksHubSeries series;
  final BooksHubActions actions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final next = series.stats.nextOwnedUnread;
    final total = series.stats.totalSlots;
    final read = math.min(series.stats.readCount, total);
    final cover = (next == null ? null : series.volume(next)?.coverUrl) ??
        series.series.coverUrl;
    return BooksHubTappable(
      key: ValueKey('books_reading_${series.id}'),
      onTap: () => actions.openSeries(series),
      radius: 14,
      child: Ink(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                BooksHubCover(
                  url: cover,
                  title: series.title,
                  colorKey: series.id,
                  width: 62,
                  height: 92,
                ),
                const Positioned(top: -12, right: 7, child: _Bookmark()),
              ],
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    series.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 15,
                    ),
                  ),
                  if (next != null)
                    Text(
                      'Reprendre au tome $next',
                      style: const TextStyle(
                        color: BookAccent.primary,
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                      ),
                    ),
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(3),
                    child: LinearProgressIndicator(
                      value: total > 0 ? read / total : 0,
                      minHeight: 5,
                      color: BookAccent.primary,
                      backgroundColor:
                          theme.colorScheme.surfaceContainerHighest,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    alignment: WrapAlignment.spaceBetween,
                    children: [
                      Text(
                        '$read lu${read > 1 ? 's' : ''} sur $total',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      if (next != null)
                        TextButton.icon(
                          key: ValueKey('books_mark_read_${series.id}'),
                          style: TextButton.styleFrom(
                            enabledMouseCursor: SystemMouseCursors.click,
                            visualDensity: VisualDensity.compact,
                          ),
                          onPressed: () => actions.markRead(series, next),
                          icon: const Icon(Icons.check_rounded, size: 16),
                          label: Text('T.$next lu'),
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

class _Bookmark extends StatelessWidget {
  const _Bookmark();

  @override
  Widget build(BuildContext context) {
    return const CustomPaint(
      size: Size(13, 38),
      painter: _BookmarkPainter(),
    );
  }
}

class _BookmarkPainter extends CustomPainter {
  const _BookmarkPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final ribbon = Path()
      ..moveTo(0, 0)
      ..lineTo(size.width, 0)
      ..lineTo(size.width, size.height)
      ..lineTo(size.width / 2, size.height - 7)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawShadow(ribbon, Colors.black, 3, false);
    canvas.drawPath(ribbon, Paint()..color = const Color(0xFFE0454B));
  }

  @override
  bool shouldRepaint(_BookmarkPainter oldDelegate) => false;
}

/// « Pile à lire » : des livres réellement empilés, à plat.
class BooksHubPile extends StatelessWidget {
  const BooksHubPile({
    super.key,
    required this.data,
    required this.actions,
    this.random,
  });

  final BooksHubData data;
  final BooksHubActions actions;
  final math.Random? random;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final pile = data.pile.take(6).toList();
    final unread = data.unreadCount;
    return Column(
      key: const ValueKey('books_hub_pile'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        BooksHubSectionTitle(
          'Pile à lire',
          icon: Icons.layers_rounded,
          caption: unread == 0
              ? null
              : '$unread tome${unread > 1 ? 's' : ''} en attente',
          trailing: BooksHubLink(
            label: 'Toute la pile',
            onTap: () => actions.open(BooksHubDestination.readingPile),
          ),
        ),
        if (pile.isEmpty)
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerLow,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Text(
              'Rien ne t’attend : tous tes tomes possédés sont lus.',
              style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
            ),
          )
        else ...[
          // La pile se lit de bas en haut : le prochain livre est au sommet.
          for (var i = 0; i < pile.length; i++)
            _FlatBook(series: pile[i], actions: actions),
          const BooksHubPlank(),
          const SizedBox(height: 12),
          Center(
            child: FilledButton.tonalIcon(
              key: const ValueKey('books_hub_pick'),
              style: FilledButton.styleFrom(
                enabledMouseCursor: SystemMouseCursors.click,
              ),
              onPressed: () {
                final rng = random ?? math.Random();
                actions.openSeries(data.pile[rng.nextInt(data.pile.length)]);
              },
              icon: const Icon(Icons.casino_outlined, size: 18),
              label: const Text('Pioche pour moi'),
            ),
          ),
        ],
      ],
    );
  }
}

class _FlatBook extends StatelessWidget {
  const _FlatBook({required this.series, required this.actions});

  final BooksHubSeries series;
  final BooksHubActions actions;

  @override
  Widget build(BuildContext context) {
    final hash = BooksHubPalette.hash(series.id);
    final color = BooksHubPalette.cloth(series.id);
    final next = series.stats.nextOwnedUnread;
    final extra = series.unreadOwned - 1;
    final height = 30.0 + hash % 9;
    return LayoutBuilder(
      builder: (context, constraints) {
        final full = constraints.maxWidth;
        final width = full * (0.8 + (hash % 15) / 100);
        final left = (full - width) * ((hash >> 4) % 100) / 100;
        return Padding(
          padding: EdgeInsets.only(left: left, top: 1),
          child: Align(
            alignment: Alignment.centerLeft,
            child: SizedBox(
              width: width,
              height: math.max(
                height,
                MediaQuery.textScalerOf(context).scale(12) + 16,
              ),
              child: BooksHubTappable(
                key: ValueKey('books_pile_${series.id}'),
                onTap: () => actions.openSeries(series),
                lift: const Offset(6, 0),
                radius: 4,
                child: Ink(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(4),
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Color.lerp(color, Colors.white, 0.14)!,
                        color,
                        Color.lerp(color, Colors.black, 0.3)!,
                      ],
                    ),
                  ),
                  child: Row(
                    children: [
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          series.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: BooksHubPalette.paper,
                            fontWeight: FontWeight.w800,
                            fontSize: 12,
                          ),
                        ),
                      ),
                      if (next != null)
                        Text(
                          extra > 0 ? 'T.$next  +$extra' : 'T.$next',
                          style: const TextStyle(
                            color: BooksHubPalette.gold,
                            fontWeight: FontWeight.w800,
                            fontSize: 12,
                          ),
                        ),
                      const SizedBox(width: 8),
                      // Tranche des pages.
                      Container(
                        width: 7,
                        margin: const EdgeInsets.symmetric(vertical: 3),
                        color: BooksHubPalette.paper,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
