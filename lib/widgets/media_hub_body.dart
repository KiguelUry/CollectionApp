import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models/category_metadata.dart';
import '../models/media_format_ui.dart';
import '../utils/app_haptics.dart';

/// Corps du hub musique : disque central + actions (une entrée chacune).
class MediaHubBody extends StatefulWidget {
  final Color accent;
  final VoidCallback onCollection;
  final VoidCallback onWishlist;
  final VoidCallback onDiscover;
  final VoidCallback onSearch;
  final ValueChanged<MediaFormat> onFormat;
  final VoidCallback onImport;
  final VoidCallback onHistory;

  const MediaHubBody({
    super.key,
    required this.accent,
    required this.onCollection,
    required this.onWishlist,
    required this.onDiscover,
    required this.onSearch,
    required this.onFormat,
    required this.onImport,
    required this.onHistory,
  });

  @override
  State<MediaHubBody> createState() => _MediaHubBodyState();
}

class _MediaHubBodyState extends State<MediaHubBody>
    with SingleTickerProviderStateMixin {
  late final AnimationController _spin;

  @override
  void initState() {
    super.initState();
    _spin = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 18),
    )..repeat();
  }

  @override
  void dispose() {
    _spin.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final narrow = MediaQuery.sizeOf(context).width < 600;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
      children: [
        Text(
          'Parcours Discogs, retrouve tes presses, ajoute en un tap.',
          style: TextStyle(
            fontSize: 13,
            height: 1.35,
            color: scheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 20),
        Center(
          child: _VinylHero(
            accent: widget.accent,
            spin: _spin,
            size: narrow ? 200.0 : 240.0,
            onTap: () {
              AppHaptics.selection();
              widget.onCollection();
            },
          ),
        ),
        const SizedBox(height: 8),
        Center(
          child: Text(
            'Ma collection',
            style: TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 16,
              color: widget.accent,
            ),
          ),
        ),
        const SizedBox(height: 4),
        Center(
          child: Text(
            'Touche le disque pour ouvrir la grille',
            style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
          ),
        ),
        const SizedBox(height: 22),
        _ActionGrid(
          children: [
            _HubAction(
              icon: Icons.favorite_rounded,
              label: 'Wishlist',
              color: Colors.pink.shade400,
              onTap: widget.onWishlist,
            ),
            _HubAction(
              icon: Icons.local_fire_department_rounded,
              label: 'Découvrir',
              color: Colors.red.shade600,
              onTap: widget.onDiscover,
            ),
            _HubAction(
              icon: Icons.qr_code_scanner_rounded,
              label: 'Chercher / scan',
              color: widget.accent,
              onTap: widget.onSearch,
            ),
            for (final f in MediaFormat.values)
              _HubAction(
                icon: f.icon,
                label: f.label,
                color: f.color,
                onTap: () => widget.onFormat(f),
              ),
            _HubAction(
              icon: Icons.download_rounded,
              label: 'Import Discogs',
              color: Colors.blueGrey.shade600,
              onTap: widget.onImport,
            ),
            _HubAction(
              icon: Icons.restore_rounded,
              label: 'Modifs',
              color: Colors.blueGrey.shade700,
              onTap: widget.onHistory,
            ),
          ],
        ),
      ],
    );
  }
}

class _VinylHero extends StatelessWidget {
  final Color accent;
  final Animation<double> spin;
  final double size;
  final VoidCallback onTap;

  const _VinylHero({
    required this.accent,
    required this.spin,
    required this.size,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onTap,
        child: SizedBox(
          width: size,
          height: size,
          child: AnimatedBuilder(
            animation: spin,
            builder: (context, child) {
              return Transform.rotate(
                angle: spin.value * 2 * math.pi,
                child: child,
              );
            },
            child: CustomPaint(
              painter: _VinylPainter(accent: accent),
              child: Center(
                child: Container(
                  width: size * 0.28,
                  height: size * 0.28,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(
                      colors: [
                        accent.withValues(alpha: 0.95),
                        accent.withValues(alpha: 0.55),
                      ],
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: accent.withValues(alpha: 0.35),
                        blurRadius: 12,
                      ),
                    ],
                  ),
                  child: const Icon(
                    Icons.library_music_rounded,
                    color: Colors.white,
                    size: 28,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _VinylPainter extends CustomPainter {
  final Color accent;

  _VinylPainter({required this.accent});

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2);
    final r = size.width / 2;

    final disc = Paint()
      ..shader = RadialGradient(
        colors: const [
          Color(0xFF2A2A2A),
          Color(0xFF111111),
          Color(0xFF1C1C1C),
        ],
        stops: const [0.15, 0.55, 1],
      ).createShader(Rect.fromCircle(center: c, radius: r));
    canvas.drawCircle(c, r, disc);

    final groove = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = Colors.white.withValues(alpha: 0.06);
    for (var i = 3; i < 14; i++) {
      canvas.drawCircle(c, r * (i / 16), groove);
    }

    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..color = accent.withValues(alpha: 0.55);
    canvas.drawCircle(c, r - 2, ring);

    final gloss = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Colors.white.withValues(alpha: 0.14),
          Colors.transparent,
        ],
      ).createShader(Rect.fromCircle(center: c, radius: r));
    canvas.drawCircle(c, r, gloss);
  }

  @override
  bool shouldRepaint(covariant _VinylPainter oldDelegate) =>
      oldDelegate.accent != accent;
}

class _ActionGrid extends StatelessWidget {
  final List<_HubAction> children;

  const _ActionGrid({required this.children});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final cols = constraints.maxWidth >= 720
            ? 4
            : constraints.maxWidth >= 420
                ? 3
                : 2;
        return GridView.count(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          crossAxisCount: cols,
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          childAspectRatio: 1.15,
          children: children,
        );
      },
    );
  }
}

class _HubAction extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  const _HubAction({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surfaceContainerLowest,
      elevation: 1,
      shadowColor: color.withValues(alpha: 0.2),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: color.withValues(alpha: 0.35)),
      ),
      child: InkWell(
        onTap: () {
          AppHaptics.selection();
          onTap();
        },
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, color: color, size: 28),
              const SizedBox(height: 8),
              Text(
                label,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
