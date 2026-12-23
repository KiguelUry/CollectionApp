import 'dart:math' as math;
import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/material.dart';

import '../../models/card_subcategory.dart';
import '../../models/collection_item.dart';
import '../../models/tcg_set_info.dart';
import '../../utils/stats_dashboard.dart';
import '../../utils/tcg_card_display.dart';
import '../../utils/tcg_hub_home.dart';
import '../bgg_network_image.dart';
import 'tcg_set_logo.dart';

/// Sections de l'accueil Cartes : bandeau, vitrine, sets en cours.

class TcgHubSectionTitle extends StatelessWidget {
  final String label;
  final Widget? trailing;

  const TcgHubSectionTitle(this.label, {super.key, this.trailing});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: Theme.of(
              context,
            ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
          ),
        ),
        ?trailing,
      ],
    );
  }
}

class TcgHubStatsBanner extends StatelessWidget {
  final TcgHubStats stats;

  const TcgHubStatsBanner({super.key, required this.stats});

  @override
  Widget build(BuildContext context) {
    final value = stats.estimatedValue;
    final tiles = [
      ('${stats.cards}', stats.cards > 1 ? 'cartes' : 'carte'),
      ('${stats.binders}', stats.binders > 1 ? 'classeurs' : 'classeur'),
      ('${stats.sets}', stats.sets > 1 ? 'sets commencés' : 'set commencé'),
      if (value != null)
        ('≈ ${formatEuroAmount(value)}', 'valeur estimée')
      else
        ('${stats.wishlist}', 'en wishlist'),
    ];
    return LayoutBuilder(
      key: const ValueKey('hub_stats_banner'),
      builder: (context, constraints) {
        const gap = 8.0;
        final cols = constraints.maxWidth >= 560 ? tiles.length : 2;
        final width = (constraints.maxWidth - gap * (cols - 1)) / cols;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final (figure, label) in tiles)
              SizedBox(width: width, child: _tile(context, figure, label)),
          ],
        );
      },
    );
  }

  Widget _tile(BuildContext context, String figure, String label) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0x55E65100)),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [const Color(0x33E65100), scheme.surfaceContainerLow],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              figure,
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900),
            ),
          ),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}

/// Accès direct aux séries de chaque univers.
class TcgHubExtensions extends StatelessWidget {
  final List<CardSubcategory> universes;

  /// Sets commencés par univers.
  final Map<CardSubcategory, int> startedSets;
  final ValueChanged<CardSubcategory> onOpen;
  final VoidCallback onOpenAll;

  const TcgHubExtensions({
    super.key,
    required this.universes,
    required this.startedSets,
    required this.onOpen,
    required this.onOpenAll,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        const gap = 10.0;
        final w = constraints.maxWidth;
        final total = universes.length + 1;
        final cols = w >= 900
            ? math.min(total, 5)
            : w >= 560
            ? 3
            : 2;
        final width = (w - gap * (cols - 1)) / cols;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final sub in universes)
              SizedBox(
                width: width,
                child: _tile(
                  key: ValueKey('hub_series_${sub.dbValue}'),
                  icon: sub.icon,
                  color: sub.color,
                  title: sub.label,
                  subtitle: switch (startedSets[sub] ?? 0) {
                    0 => 'Voir les séries',
                    1 => '1 set commencé',
                    final n => '$n sets commencés',
                  },
                  onTap: () => onOpen(sub),
                ),
              ),
            SizedBox(
              width: width,
              child: _tile(
                key: const ValueKey('hub_extensions_series'),
                icon: Icons.grid_view_rounded,
                color: const Color(0xFF455A64),
                title: 'Tous les univers',
                subtitle: 'Choisir un TCG',
                onTap: onOpenAll,
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _tile({
    required Key key,
    required IconData icon,
    required Color color,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        key: key,
        onTap: onTap,
        mouseCursor: SystemMouseCursors.click,
        borderRadius: BorderRadius.circular(14),
        child: Ink(
          height: 96,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Color.lerp(color, Colors.white, 0.06)!,
                Color.lerp(color, Colors.black, 0.5)!,
              ],
            ),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: Stack(
              children: [
                Positioned(
                  right: -10,
                  bottom: -14,
                  child: Icon(
                    icon,
                    size: 84,
                    color: Colors.white.withValues(alpha: 0.14),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w900,
                          fontSize: 16,
                        ),
                      ),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              subtitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w600,
                                fontSize: 12,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          const Text(
                            '→',
                            style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w700,
                              fontSize: 14,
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
        ),
      ),
    );
  }
}

class TcgHubShowcase extends StatelessWidget {
  final List<CollectionItem> cards;
  final ValueChanged<CollectionItem> onOpen;

  const TcgHubShowcase({super.key, required this.cards, required this.onOpen});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        const gap = 12.0;
        final wide = constraints.maxWidth >= 640;
        // Six emplacements sur grand écran ; défilement horizontal sinon.
        final width = wide
            ? ((constraints.maxWidth - gap * 5) / 6).clamp(96.0, 180.0)
            : 124.0;
        return ScrollConfiguration(
          behavior: ScrollConfiguration.of(
            context,
          ).copyWith(dragDevices: PointerDeviceKind.values.toSet()),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var i = 0; i < cards.length; i++) ...[
                  if (i > 0) const SizedBox(width: gap),
                  SizedBox(
                    width: width.toDouble(),
                    child: _TopLoader(
                      key: ValueKey('showcase_${cards[i].id}'),
                      item: cards[i],
                      onTap: () => onOpen(cards[i]),
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Carte sous étui rigide, inclinaison et reflet au survol.
class _TopLoader extends StatefulWidget {
  final CollectionItem item;
  final VoidCallback onTap;

  const _TopLoader({super.key, required this.item, required this.onTap});

  @override
  State<_TopLoader> createState() => _TopLoaderState();
}

class _TopLoaderState extends State<_TopLoader> {
  /// Position du curseur dans l'étui, de -1 à 1 ; `null` hors survol.
  Offset? _pointer;

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final scheme = Theme.of(context).colorScheme;
    final dark = scheme.brightness == Brightness.dark;
    final animate = !MediaQuery.disableAnimationsOf(context);
    final p = animate ? (_pointer ?? Offset.zero) : Offset.zero;
    final hovered = animate && _pointer != null;
    final value = tcgCardValueLabel(item);

    final sleeve = Container(
      padding: const EdgeInsets.fromLTRB(7, 12, 7, 7),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(9),
        color: (dark ? Colors.white : Colors.black).withValues(alpha: 0.07),
        border: Border.all(
          color: (dark ? Colors.white : Colors.black).withValues(alpha: 0.24),
          width: 1.4,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: hovered ? 0.45 : 0.22),
            blurRadius: hovered ? 18 : 8,
            offset: Offset(-p.dx * 5, 5 - p.dy * 5),
          ),
        ],
      ),
      child: AspectRatio(
        aspectRatio: 63 / 88,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(5),
          child: Stack(
            fit: StackFit.expand,
            children: [
              BggNetworkImage(url: item.imageUrl!, fit: BoxFit.cover),
              if (hovered)
                IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment(p.dx - 1, p.dy - 1),
                        end: Alignment(p.dx + 1, p.dy + 1),
                        colors: [
                          Colors.white.withValues(alpha: 0),
                          Colors.white.withValues(alpha: 0.26),
                          Colors.white.withValues(alpha: 0),
                        ],
                        stops: const [0.3, 0.5, 0.7],
                      ),
                    ),
                  ),
                ),
              if (item.isFavorite)
                const Positioned(
                  right: 4,
                  top: 4,
                  child: CircleAvatar(
                    radius: 11,
                    backgroundColor: Color(0xCC000000),
                    child: Icon(
                      Icons.favorite,
                      size: 14,
                      color: Colors.redAccent,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MouseRegion(
          cursor: SystemMouseCursors.click,
          onHover: (event) {
            final box = context.findRenderObject() as RenderBox?;
            if (!animate || box == null || !box.hasSize) return;
            final w = box.size.width;
            final h = w * 88 / 63;
            setState(() {
              _pointer = Offset(
                (event.localPosition.dx / w * 2 - 1).clamp(-1.0, 1.0),
                (event.localPosition.dy / h * 2 - 1).clamp(-1.0, 1.0),
              );
            });
          },
          onExit: (_) => setState(() => _pointer = null),
          child: GestureDetector(
            onTap: widget.onTap,
            child: AnimatedContainer(
              duration: animate
                  ? const Duration(milliseconds: 120)
                  : Duration.zero,
              transformAlignment: Alignment.center,
              transform: Matrix4.identity()
                ..setEntry(3, 2, 0.0014)
                ..rotateX(p.dy * 0.12)
                ..rotateY(-p.dx * 0.12),
              child: sleeve,
            ),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          item.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
        ),
        if (value != null)
          Text(
            value,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant),
          ),
      ],
    );
  }
}

class TcgHubSetsInProgress extends StatelessWidget {
  final List<TcgHubSetProgress> sets;
  final ValueChanged<TcgHubSetProgress> onOpen;

  const TcgHubSetsInProgress({
    super.key,
    required this.sets,
    required this.onOpen,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        const gap = 10.0;
        final cols = constraints.maxWidth >= 980
            ? 4
            : constraints.maxWidth >= 600
            ? 2
            : 1;
        final width = (constraints.maxWidth - gap * (cols - 1)) / cols;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final entry in sets)
              SizedBox(width: width, child: _tile(context, entry)),
          ],
        );
      },
    );
  }

  Widget _tile(BuildContext context, TcgHubSetProgress entry) {
    final scheme = Theme.of(context).colorScheme;
    final row = entry.row;
    final accent = entry.subcategory.color;
    final progress = row.hasCatalogTotal
        ? '${row.owned} / ${row.totalCards} · ${row.percentLabel}'
        : '${row.owned} carte${row.owned > 1 ? 's' : ''}';
    return Material(
      color: scheme.surfaceContainerLow,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        key: ValueKey('hub_set_${entry.subcategory.dbValue}_${row.setKey}'),
        onTap: () => onOpen(entry),
        mouseCursor: SystemMouseCursors.click,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(entry.subcategory.icon, size: 16, color: accent),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      row.displayName,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                  if (row.imageUrl != null) ...[
                    const SizedBox(width: 8),
                    SizedBox(
                      width: 72,
                      height: 44,
                      child: TcgSetLogo.forSet(
                        subcategory: entry.subcategory,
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
                  ],
                ],
              ),
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(99),
                child: LinearProgressIndicator(
                  value: row.ratio ?? 0,
                  minHeight: 6,
                  color: Color.lerp(accent, Colors.white, 0.25),
                  backgroundColor: accent.withValues(alpha: 0.22),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                progress,
                style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
