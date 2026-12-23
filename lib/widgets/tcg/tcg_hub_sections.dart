import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/material.dart';

import '../../models/collection_item.dart';
import '../../utils/stats_dashboard.dart';
import '../../utils/tcg_card_display.dart';
import '../../utils/tcg_hub_home.dart';
import '../bgg_network_image.dart';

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
            style: Theme.of(context)
                .textTheme
                .titleMedium
                ?.copyWith(fontWeight: FontWeight.w800),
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
    final scheme = Theme.of(context).colorScheme;
    final value = stats.estimatedValue;
    return Container(
      key: const ValueKey('hub_stats_banner'),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        gradient: LinearGradient(
          colors: [
            const Color(0xFFE65100).withValues(alpha: 0.22),
            scheme.surfaceContainerLow,
          ],
        ),
      ),
      child: Wrap(
        spacing: 16,
        runSpacing: 6,
        alignment: WrapAlignment.spaceBetween,
        children: [
          Text(
            stats.summary,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          if (value != null)
            Text(
              'Valeur estimée ≈ ${formatEuroAmount(value)}',
              style: TextStyle(
                fontWeight: FontWeight.w800,
                color: scheme.primary,
              ),
            ),
        ],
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
          behavior: ScrollConfiguration.of(context).copyWith(
            dragDevices: PointerDeviceKind.values.toSet(),
          ),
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
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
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
