import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'bgg_network_image.dart';

/// Header fiche album : pochette + disque qui sort / tourne un peu.
class MediaSleeveHeader extends StatefulWidget {
  final String? imageUrl;
  final String title;
  final Color accent;
  final String heroTag;
  final VoidCallback? onCoverTap;

  const MediaSleeveHeader({
    super.key,
    required this.imageUrl,
    required this.title,
    required this.accent,
    required this.heroTag,
    this.onCoverTap,
  });

  @override
  State<MediaSleeveHeader> createState() => _MediaSleeveHeaderState();
}

class _MediaSleeveHeaderState extends State<MediaSleeveHeader>
    with TickerProviderStateMixin {
  late final AnimationController _slide;
  late final AnimationController _spin;
  late final Animation<double> _slideAnim;

  @override
  void initState() {
    super.initState();
    _slide = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    _spin = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 12),
    );
    _slideAnim = CurvedAnimation(parent: _slide, curve: Curves.easeOutCubic);
    _slide.forward().then((_) {
      if (mounted) _spin.repeat();
    });
  }

  @override
  void dispose() {
    _slide.dispose();
    _spin.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final url = widget.imageUrl;
    return ColoredBox(
      color: Colors.black,
      child: Stack(
        fit: StackFit.expand,
        children: [
          // Disque derrière / qui glisse hors de la pochette.
          AnimatedBuilder(
            animation: Listenable.merge([_slideAnim, _spin]),
            builder: (context, _) {
              final t = _slideAnim.value;
              return Align(
                alignment: Alignment(0.15 + 0.55 * t, 0),
                child: Transform.rotate(
                  angle: _spin.value * 2 * math.pi * 0.35,
                  child: _DiscFace(
                    size: 200,
                    imageUrl: url,
                    accent: widget.accent,
                  ),
                ),
              );
            },
          ),
          // Pochette (devant, légèrement décalée).
          Align(
            alignment: const Alignment(-0.35, 0),
            child: GestureDetector(
              onTap: widget.onCoverTap,
              child: Hero(
                tag: widget.heroTag,
                child: Material(
                  elevation: 8,
                  borderRadius: BorderRadius.circular(6),
                  clipBehavior: Clip.antiAlias,
                  child: SizedBox(
                    width: 200,
                    height: 200,
                    child: url != null && url.isNotEmpty
                        ? BggNetworkImage(
                            url: url,
                            width: 200,
                            height: 200,
                            fit: BoxFit.cover,
                            largeSource: true,
                          )
                        : ColoredBox(
                            color: widget.accent.withValues(alpha: 0.35),
                            child: Icon(
                              Icons.album_rounded,
                              size: 64,
                              color: widget.accent,
                            ),
                          ),
                  ),
                ),
              ),
            ),
          ),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Colors.transparent, Colors.black54],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DiscFace extends StatelessWidget {
  final double size;
  final String? imageUrl;
  final Color accent;

  const _DiscFace({
    required this.size,
    required this.imageUrl,
    required this.accent,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: ClipOval(
        child: Stack(
          fit: StackFit.expand,
          children: [
            ColoredBox(color: const Color(0xFF121212)),
            if (imageUrl != null && imageUrl!.isNotEmpty)
              Opacity(
                opacity: 0.88,
                child: BggNetworkImage(
                  url: imageUrl!,
                  width: size,
                  height: size,
                  fit: BoxFit.cover,
                  largeSource: true,
                ),
              ),
            CustomPaint(painter: _GroovePainter(accent: accent)),
            Center(
              child: Container(
                width: size * 0.22,
                height: size * 0.22,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: accent.withValues(alpha: 0.9),
                  border: Border.all(color: Colors.black54, width: 2),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _GroovePainter extends CustomPainter {
  final Color accent;

  _GroovePainter({required this.accent});

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2);
    final r = size.width / 2;
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5
      ..color = accent.withValues(alpha: 0.45);
    canvas.drawCircle(c, r - 1.5, ring);
    final groove = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = Colors.white.withValues(alpha: 0.07);
    for (var i = 4; i < 12; i++) {
      canvas.drawCircle(c, r * (i / 14), groove);
    }
  }

  @override
  bool shouldRepaint(covariant _GroovePainter oldDelegate) =>
      oldDelegate.accent != accent;
}
