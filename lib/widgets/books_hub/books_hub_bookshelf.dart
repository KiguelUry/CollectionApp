import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../constants/book_accent.dart';
import '../../models/book_subcategory.dart';
import 'books_hub_common.dart';
import 'books_hub_data.dart';

/// Fenêtre de tomes visibles quand une série ne tient pas sur un rayon.
({int start, int end}) booksShelfWindow({
  required int total,
  required int capacity,
  required int focus,
}) {
  if (total <= capacity) return (start: 1, end: total);
  final size = math.max(1, capacity);
  final start = (focus - size ~/ 2).clamp(1, total - size + 1);
  return (start: start, end: start + size - 1);
}

class _Metrics {
  const _Metrics({
    required this.spineWidth,
    required this.spineHeight,
    required this.coverWidth,
    required this.gap,
    required this.blockGap,
    required this.minBlock,
  });

  final double spineWidth;
  final double spineHeight;
  final double coverWidth;
  final double gap;
  final double blockGap;
  final double minBlock;

  double get endWidth => spineWidth + 8;
  double get oneShotWidth => spineWidth + 8;

  static const phone = _Metrics(
    spineWidth: 22,
    spineHeight: 108,
    coverWidth: 58,
    gap: 2,
    blockGap: 12,
    minBlock: 136,
  );
  static const wide = _Metrics(
    spineWidth: 30,
    spineHeight: 142,
    coverWidth: 92,
    gap: 3,
    blockGap: 26,
    minBlock: 170,
  );
}

/// Un bloc posé sur un rayon : ses livres et son étiquette.
class _Block {
  const _Block({required this.width, required this.books, required this.plate});

  final double width;
  final Widget books;
  final Widget plate;
}

/// Bibliothèque en bois : une tranche par tome, un vide par tome manquant.
class BooksHubBookshelf extends StatefulWidget {
  const BooksHubBookshelf({
    super.key,
    required this.data,
    required this.actions,
  });

  final BooksHubData data;
  final BooksHubActions actions;

  @override
  State<BooksHubBookshelf> createState() => _BooksHubBookshelfState();
}

class _BooksHubBookshelfState extends State<BooksHubBookshelf> {
  static const _collapsedRows = 4;

  BookSubcategory? _subcategory;
  bool _onlyIncomplete = false;
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final data = widget.data;
    final present = <BookSubcategory>{
      for (final s in data.shelf) s.series.subcategory,
      for (final s in data.oneShots) s.series.subcategory,
    };
    final subcategory = present.contains(_subcategory) ? _subcategory : null;
    bool keep(BooksHubSeries s) =>
        subcategory == null || s.series.subcategory == subcategory;
    final series = [
      for (final s in data.shelf)
        if (keep(s) && (!_onlyIncomplete || s.missingCount > 0)) s,
    ];
    final oneShots = _onlyIncomplete
        ? const <BooksHubSeries>[]
        : data.oneShots.where(keep).toList();
    final hasIncomplete = data.shelf.any((s) => s.missingCount > 0);
    final dark = Theme.of(context).brightness == Brightness.dark;

    return Column(
      key: const ValueKey('books_hub_bookshelf'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        BooksHubSectionTitle(
          'Mon étagère',
          icon: Icons.shelves,
          caption:
              'Pointillés = trou dans la série · + T.n = prochain tome',
          trailing: BooksHubLink(
            label: 'Tout voir',
            onTap: () => widget.actions.open(BooksHubDestination.collection),
          ),
        ),
        if (present.length > 1 || hasIncomplete)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                _chip('Tout', subcategory == null && !_onlyIncomplete, () {
                  _subcategory = null;
                  _onlyIncomplete = false;
                }),
                if (present.length > 1)
                  for (final sub in BookSubcategory.values)
                    if (present.contains(sub))
                      _chip(sub.label, subcategory == sub, () {
                        _subcategory = subcategory == sub ? null : sub;
                      }),
                if (hasIncomplete)
                  _chip('À compléter', _onlyIncomplete, () {
                    _onlyIncomplete = !_onlyIncomplete;
                  }),
              ],
            ),
          ),
        LayoutBuilder(
          builder: (context, constraints) {
            final phone = constraints.maxWidth < 600;
            final m = phone ? _Metrics.phone : _Metrics.wide;
            final side = phone ? 10.0 : 20.0;
            // Cadre (3 px) et marges intérieures.
            final rowWidth = constraints.maxWidth - side * 2 - 6;
            final rows = _pack(
              [
                for (final s in series) _seriesBlock(context, s, m, rowWidth),
                if (oneShots.isNotEmpty)
                  _oneShotBlock(context, oneShots, m, rowWidth),
              ],
              rowWidth,
              m.blockGap,
            );
            final visible =
                _expanded ? rows : rows.take(_collapsedRows).toList();
            final hidden = rows.length - visible.length;
            return Container(
              padding: EdgeInsets.fromLTRB(side, 6, side, 12),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: dark
                      ? const [Color(0xFF2B1D14), Color(0xFF1F1510)]
                      : const [Color(0xFFEBD3B0), Color(0xFFD9BA91)],
                ),
                border: Border.all(
                  width: 3,
                  color:
                      dark ? const Color(0xFF5A3D27) : const Color(0xFFAD7C4D),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (rows.isEmpty)
                    const Padding(
                      padding: EdgeInsets.all(24),
                      child: Text(
                        'Aucune série dans cette sélection.',
                        textAlign: TextAlign.center,
                      ),
                    ),
                  for (final row in visible) _shelfRow(row, m),
                  if (hidden > 0 || (_expanded && rows.length > _collapsedRows))
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Center(
                        child: FilledButton.tonalIcon(
                          key: const ValueKey('books_shelf_expand'),
                          style: FilledButton.styleFrom(
                            enabledMouseCursor: SystemMouseCursors.click,
                          ),
                          onPressed: () =>
                              setState(() => _expanded = !_expanded),
                          icon: Icon(
                            _expanded
                                ? Icons.expand_less_rounded
                                : Icons.expand_more_rounded,
                          ),
                          label: Text(
                            _expanded
                                ? 'Replier l’étagère'
                                : 'Voir $hidden rayon${hidden > 1 ? 's' : ''} '
                                    'de plus',
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            );
          },
        ),
      ],
    );
  }

  Widget _chip(String label, bool selected, VoidCallback change) {
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      showCheckmark: false,
      mouseCursor: SystemMouseCursors.click,
      selectedColor: BookAccent.primary.withValues(alpha: 0.35),
      onSelected: (_) => setState(change),
    );
  }

  static List<List<_Block>> _pack(
    List<_Block> blocks,
    double rowWidth,
    double gap,
  ) {
    final rows = <List<_Block>>[];
    var used = 0.0;
    for (final block in blocks) {
      if (rows.isEmpty || used + gap + block.width > rowWidth + 0.5) {
        rows.add([block]);
        used = block.width;
      } else {
        rows.last.add(block);
        used += gap + block.width;
      }
    }
    return rows;
  }

  Widget _shelfRow(List<_Block> row, _Metrics m) {
    List<Widget> spaced(Widget Function(_Block) pick) => [
          for (var i = 0; i < row.length; i++) ...[
            if (i > 0) SizedBox(width: m.blockGap),
            SizedBox(width: row[i].width, child: pick(row[i])),
          ],
        ];
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: spaced((b) => b.books),
          ),
          const BooksHubPlank(),
          const SizedBox(height: 6),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: spaced((b) => b.plate),
          ),
        ],
      ),
    );
  }

  _Block _seriesBlock(
    BuildContext context,
    BooksHubSeries s,
    _Metrics m,
    double rowWidth,
  ) {
    final strip = booksShelfStrip(s);
    final core = strip.core;
    final total = core.length;
    final pitch = m.spineWidth + m.gap;
    final lead = m.coverWidth + 8;
    final nextW = strip.next != null ? m.spineWidth + m.gap : 0.0;
    final restW = strip.remaining > 0 ? m.endWidth + m.gap : 0.0;
    var capacity =
        math.max(1, ((rowWidth - lead - nextW - restW) / pitch).floor());
    if (total > capacity) {
      capacity = math.max(
        1,
        ((rowWidth - lead - nextW - restW - 2 * (m.endWidth + m.gap)) / pitch)
            .floor(),
      );
    }
    final focus = s.nextToFind?.number ?? s.highestOwned;
    final window = booksShelfWindow(
      total: math.max(1, total),
      capacity: capacity,
      focus: focus,
    );
    final before = total == 0 ? 0 : window.start - 1;
    final after = total == 0 ? 0 : total - window.end;
    final shown = total == 0 ? 0 : window.end - window.start + 1;
    final booksWidth = lead +
        shown * pitch +
        nextW +
        restW +
        (before > 0 ? m.endWidth + m.gap : 0) +
        (after > 0 ? m.endWidth + m.gap : 0);
    final width = math.min(rowWidth, math.max(m.minBlock, booksWidth));

    void open() => widget.actions.openSeries(s);
    Widget end(int hidden, {required bool leading}) => Padding(
          padding: EdgeInsets.only(right: m.gap),
          child: _EndTile(
            key: ValueKey('books_${leading ? 'before' : 'after'}_${s.id}'),
            count: hidden,
            missing: core
                .where(
                  (v) =>
                      !v.owned &&
                      (leading
                          ? v.number < window.start
                          : v.number > window.end),
                )
                .length,
            width: m.endWidth,
            height: m.spineHeight,
            onTap: open,
          ),
        );

    final books = Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        BooksHubTappable(
          key: ValueKey('books_shelf_${s.id}'),
          onTap: open,
          tooltip: s.title,
          radius: 5,
          child: BooksHubCover(
            url: s.series.coverUrl,
            title: s.title,
            colorKey: s.id,
            width: m.coverWidth,
            height: m.spineHeight - 6,
          ),
        ),
        const SizedBox(width: 8),
        if (before > 0) end(before, leading: true),
        for (var n = window.start; n <= window.end && n <= core.length; n++)
          Padding(
            padding: EdgeInsets.only(right: m.gap),
            child: _Spine(
              series: s,
              volume: core[n - 1],
              metrics: m,
              onTap: open,
            ),
          ),
        if (after > 0) end(after, leading: false),
        if (strip.next != null && after == 0)
          Padding(
            padding: EdgeInsets.only(right: m.gap),
            child: _NextSlot(
              series: s,
              volume: strip.next!,
              metrics: m,
              onTap: open,
            ),
          ),
        if (strip.remaining > 0 && after == 0)
          _EndTile(
            key: ValueKey('books_rest_${s.id}'),
            count: strip.remaining,
            missing: strip.remaining,
            width: m.endWidth,
            height: m.spineHeight,
            onTap: open,
            label: '+${strip.remaining}',
          ),
      ],
    );

    return _Block(
      width: width,
      books: books,
      plate: _Plate(
        title: s.title,
        detail: s.stats.isComplete
            ? '${s.stats.ownedLabel} · complète'
            : s.stats.holeCount > 0
                ? '${s.stats.ownedLabel} · ${s.stats.holeCount} '
                    'trou${s.stats.holeCount > 1 ? 's' : ''}'
                : '${s.stats.ownedLabel} possédés',
        accent: s.stats.isComplete
            ? const Color(0xFF34D399)
            : s.stats.holeCount > 0
                ? const Color(0xFFFF9F6E)
                : null,
        onTap: open,
      ),
    );
  }

  _Block _oneShotBlock(
    BuildContext context,
    List<BooksHubSeries> books,
    _Metrics m,
    double rowWidth,
  ) {
    final pitch = m.oneShotWidth + m.gap;
    var shown = math.max(1, (rowWidth / pitch).floor());
    if (books.length > shown) shown = math.max(1, shown - 1);
    shown = math.min(shown, books.length);
    final hidden = books.length - shown;
    final booksWidth = (shown + (hidden > 0 ? 1 : 0)) * pitch;
    final width = math.min(rowWidth, math.max(m.minBlock, booksWidth));
    void openCollection() =>
        widget.actions.open(BooksHubDestination.collection);
    return _Block(
      width: width,
      books: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (final s in books.take(shown))
            Padding(
              padding: EdgeInsets.only(right: m.gap),
              child: _OneShotSpine(
                series: s,
                metrics: m,
                onTap: () => widget.actions.openSeries(s),
              ),
            ),
          if (hidden > 0)
            _EndTile(
              count: hidden,
              missing: 0,
              width: m.endWidth,
              height: m.spineHeight,
              onTap: openCollection,
            ),
        ],
      ),
      plate: _Plate(
        title: 'Romans & one-shots',
        detail: '${books.length} livre${books.length > 1 ? 's' : ''}',
        onTap: openCollection,
      ),
    );
  }
}

class _Spine extends StatelessWidget {
  const _Spine({
    required this.series,
    required this.volume,
    required this.metrics,
    required this.onTap,
  });

  final BooksHubSeries series;
  final BooksHubVolume volume;
  final _Metrics metrics;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final n = volume.number;
    final state = switch (volume.slot) {
      BooksHubSlot.owned => volume.read ? 'lu' : 'à lire',
      BooksHubSlot.missing => 'manquant',
      BooksHubSlot.wishlist => 'en wishlist',
      BooksHubSlot.upcoming => 'à paraître',
    };
    final dark = Theme.of(context).brightness == Brightness.dark;
    final Widget body;
    if (volume.owned) {
      final base = BooksHubPalette.cloth(series.id);
      // Une légère variation d'un tome à l'autre fait vivre la rangée.
      final color = n.isEven ? base : Color.lerp(base, Colors.white, 0.07)!;
      body = Ink(
        width: metrics.spineWidth,
        height: metrics.spineHeight - (n % 3) * 2,
        decoration: BoxDecoration(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
          gradient: LinearGradient(
            colors: [
              Color.lerp(color, Colors.black, 0.35)!,
              Color.lerp(color, Colors.white, 0.1)!,
              color,
              Color.lerp(color, Colors.black, 0.28)!,
            ],
            stops: const [0.0, 0.3, 0.7, 1.0],
          ),
        ),
        child: Column(
          children: [
            const SizedBox(height: 7),
            Container(height: 2, color: BooksHubPalette.gold),
            Expanded(
              child: Center(
                child: RotatedBox(
                  quarterTurns: 3,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Text(
                      series.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textScaler: TextScaler.noScaling,
                      style: TextStyle(
                        color: BooksHubPalette.paper,
                        fontSize: metrics.spineWidth < 26 ? 8.5 : 10,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            if (volume.read)
              Icon(
                Icons.check_rounded,
                size: metrics.spineWidth * 0.45,
                color: BooksHubPalette.gold,
              ),
            _number(BooksHubPalette.paper),
            const SizedBox(height: 4),
          ],
        ),
      );
    } else {
      final color = switch (volume.slot) {
        BooksHubSlot.wishlist => const Color(0xFFF472B6),
        BooksHubSlot.upcoming => const Color(0xFFA78BFA),
        _ => dark ? const Color(0xFFD9B48C) : const Color(0xFF6B4527),
      };
      body = CustomPaint(
        key: ValueKey('books_gap_${series.id}_$n'),
        painter: _DashedSlotPainter(color.withValues(alpha: 0.75)),
        child: SizedBox(
          width: metrics.spineWidth,
          height: metrics.spineHeight - 8,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              Icon(
                switch (volume.slot) {
                  BooksHubSlot.wishlist => Icons.favorite_rounded,
                  BooksHubSlot.upcoming => Icons.hourglass_top_rounded,
                  _ => Icons.add_rounded,
                },
                size: metrics.spineWidth * 0.5,
                color: color,
              ),
              const SizedBox(height: 6),
              _number(color),
              const SizedBox(height: 4),
            ],
          ),
        ),
      );
    }
    return BooksHubTappable(
      onTap: onTap,
      tooltip: '${series.title} · Tome $n · $state',
      lift: const Offset(0, -8),
      radius: 4,
      child: body,
    );
  }

  Widget _number(Color color) => SizedBox(
        width: metrics.spineWidth - 4,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            '${volume.number}',
            textScaler: TextScaler.noScaling,
            style: TextStyle(
              color: color,
              fontSize: 11,
              fontWeight: FontWeight.w900,
            ),
          ),
        ),
      );
}

/// Case discrète pour le tome qui suit le dernier possédé.
class _NextSlot extends StatelessWidget {
  const _NextSlot({
    required this.series,
    required this.volume,
    required this.metrics,
    required this.onTap,
  });

  final BooksHubSeries series;
  final BooksHubVolume volume;
  final _Metrics metrics;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final color = dark ? const Color(0xFFD9B48C) : const Color(0xFF6B4527);
    return BooksHubTappable(
      onTap: onTap,
      tooltip: '${series.title} · prochain T.${volume.number}',
      lift: const Offset(0, -8),
      radius: 4,
      child: CustomPaint(
        key: ValueKey('books_next_${series.id}'),
        painter: _DashedSlotPainter(color.withValues(alpha: 0.55)),
        child: SizedBox(
          width: metrics.spineWidth,
          height: metrics.spineHeight - 8,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  '+T.${volume.number}',
                  textAlign: TextAlign.center,
                  textScaler: TextScaler.noScaling,
                  style: TextStyle(
                    color: color,
                    fontSize: 8,
                    fontWeight: FontWeight.w800,
                    height: 1.05,
                  ),
                ),
              ),
              const SizedBox(height: 4),
            ],
          ),
        ),
      ),
    );
  }
}

class _OneShotSpine extends StatelessWidget {
  const _OneShotSpine({
    required this.series,
    required this.metrics,
    required this.onTap,
  });

  final BooksHubSeries series;
  final _Metrics metrics;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = BooksHubPalette.cloth(series.id);
    final hash = BooksHubPalette.hash(series.id);
    final read = series.volumes.any((v) => v.owned && v.read);
    return BooksHubTappable(
      key: ValueKey('books_oneshot_${series.id}'),
      onTap: onTap,
      tooltip: [series.title, ?series.author].join(' · '),
      lift: const Offset(0, -8),
      radius: 4,
      child: Ink(
        width: metrics.oneShotWidth,
        height: metrics.spineHeight - hash % 18,
        decoration: BoxDecoration(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
          gradient: LinearGradient(
            colors: [
              Color.lerp(color, Colors.black, 0.32)!,
              color,
              Color.lerp(color, Colors.black, 0.22)!,
            ],
          ),
        ),
        child: Column(
          children: [
            const SizedBox(height: 8),
            Container(height: 2, color: BooksHubPalette.gold),
            Expanded(
              child: RotatedBox(
                quarterTurns: 3,
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 5),
                    child: Text(
                      series.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textScaler: TextScaler.noScaling,
                      style: const TextStyle(
                        color: BooksHubPalette.paper,
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Icon(
              read ? Icons.check_rounded : Icons.circle,
              size: read ? 13 : 5,
              color: BooksHubPalette.gold,
            ),
            const SizedBox(height: 6),
          ],
        ),
      ),
    );
  }
}

/// « +N » quand la série dépasse la largeur d'un rayon.
class _EndTile extends StatelessWidget {
  const _EndTile({
    super.key,
    required this.count,
    required this.missing,
    required this.width,
    required this.height,
    required this.onTap,
    this.label,
  });

  final int count;
  final int missing;
  final double width;
  final double height;
  final VoidCallback onTap;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.onSurface;
    return BooksHubTappable(
      onTap: onTap,
      tooltip: missing > 0
          ? '$count tomes de plus, dont $missing manquant(s)'
          : '$count de plus',
      radius: 6,
      child: Ink(
        width: width,
        height: height - 8,
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Center(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              label ?? '+$count',
              textScaler: TextScaler.noScaling,
              style: TextStyle(
                color: color,
                fontSize: 11,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Étiquette sous la planche.
class _Plate extends StatelessWidget {
  const _Plate({
    required this.title,
    required this.detail,
    required this.onTap,
    this.accent,
  });

  final String title;
  final String detail;
  final VoidCallback onTap;
  final Color? accent;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    return BooksHubTappable(
      onTap: onTap,
      lift: Offset.zero,
      radius: 6,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12),
            ),
            Text(
              detail,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: (dark ? accent : null) ??
                    theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DashedSlotPainter extends CustomPainter {
  const _DashedSlotPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final shape = RRect.fromRectAndRadius(
      (Offset.zero & size).deflate(0.7),
      const Radius.circular(4),
    );
    canvas.drawRRect(shape, Paint()..color = const Color(0x40000000));
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.3;
    for (final metric in (Path()..addRRect(shape)).computeMetrics()) {
      for (var d = 0.0; d < metric.length; d += 8) {
        canvas.drawPath(metric.extractPath(d, d + 4.5), stroke);
      }
    }
  }

  @override
  bool shouldRepaint(_DashedSlotPainter oldDelegate) =>
      oldDelegate.color != color;
}
