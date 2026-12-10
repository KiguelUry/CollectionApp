import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models/category_metadata.dart';
import '../models/media_format_ui.dart';
import '../utils/app_haptics.dart';

/// Corps du hub musique : disque central + actions compactes.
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
    final actions = <_HubActionData>[
      _HubActionData(
        Icons.favorite_rounded,
        'Wishlist',
        Colors.pink.shade400,
        widget.onWishlist,
      ),
      _HubActionData(
        Icons.local_fire_department_rounded,
        'Découvrir',
        Colors.red.shade600,
        widget.onDiscover,
      ),
      _HubActionData(
        Icons.qr_code_scanner_rounded,
        'Chercher / scan',
        widget.accent,
        widget.onSearch,
      ),
      for (final f in MediaFormat.values)
        _HubActionData(f.icon, f.label, f.color, () => widget.onFormat(f)),
      _HubActionData(
        Icons.download_rounded,
        'Import Discogs',
        Colors.blueGrey.shade600,
        widget.onImport,
      ),
      _HubActionData(
        Icons.restore_rounded,
        'Modifs',
        Colors.blueGrey.shade700,
        widget.onHistory,
      ),
    ];

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
      children: [
        Text(
          'Parcours Discogs, retrouve tes presses, ajoute en un tap.',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 13,
            height: 1.35,
            color: scheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 16),
        Center(
          child: _VinylHero(
            accent: widget.accent,
            spin: _spin,
            size: narrow ? 168.0 : 188.0,
            onTap: () {
              AppHaptics.selection();
              widget.onCollection();
            },
          ),
        ),
        const SizedBox(height: 10),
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
        const SizedBox(height: 2),
        Center(
          child: Text(
            'Touche le disque pour ouvrir la grille',
            style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
          ),
        ),
        const SizedBox(height: 18),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          alignment: WrapAlignment.center,
          children: [
            for (final a in actions)
              _CompactActionChip(
                icon: a.icon,
                label: a.label,
                color: a.color,
                onTap: a.onTap,
              ),
          ],
        ),
      ],
    );
  }
}

class _HubActionData {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  const _HubActionData(this.icon, this.label, this.color, this.onTap);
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
              // Tour complet 0→2π : pas de saut visible au loop.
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
                    size: 26,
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

class _CompactActionChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  const _CompactActionChip({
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
      shape: StadiumBorder(
        side: BorderSide(color: color.withValues(alpha: 0.4)),
      ),
      child: InkWell(
        onTap: () {
          AppHaptics.selection();
          onTap();
        },
        customBorder: const StadiumBorder(),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 18, color: color),
              const SizedBox(width: 6),
              Text(
                label,
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 12.5,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
