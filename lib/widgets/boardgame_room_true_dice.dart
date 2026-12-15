import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Dé polyédrique noir & or (silhouette facettée type d20) + chiffre central.
class BoardgamePolyDicePainter extends CustomPainter {
  BoardgamePolyDicePainter({
    required this.sides,
    required this.value,
    required this.spin,
    this.glow = 0,
  });

  final int sides;
  final int value;
  final double spin;
  final double glow;

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;
    final r = math.min(size.width, size.height) * 0.42;

    // Soft contact shadow (no MaskFilter — mobile-friendly)
    final shadowRect = Rect.fromCenter(
      center: Offset(cx, cy + r * 0.95),
      width: r * 1.7,
      height: r * 0.42,
    );
    canvas.drawOval(
      shadowRect,
      Paint()
        ..shader = RadialGradient(
          colors: [
            Colors.black.withValues(alpha: 0.4),
            Colors.transparent,
          ],
        ).createShader(shadowRect),
    );

    final facets = sides.clamp(6, 20);
    final rot = spin * math.pi * 2;
    final path = Path();
    for (var i = 0; i < facets; i++) {
      final a1 = rot + (i / facets) * math.pi * 2 - math.pi / 2;
      final a2 = rot + ((i + 0.5) / facets) * math.pi * 2 - math.pi / 2;
      final outer = Offset(cx + math.cos(a1) * r, cy + math.sin(a1) * r * 0.92);
      final dent = Offset(
        cx + math.cos(a2) * r * 0.78,
        cy + math.sin(a2) * r * 0.72,
      );
      if (i == 0) {
        path.moveTo(outer.dx, outer.dy);
      } else {
        path.lineTo(outer.dx, outer.dy);
      }
      path.lineTo(dent.dx, dent.dy);
    }
    path.close();

    // Body
    canvas.drawPath(
      path,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF2A2A32), Color(0xFF121216), Color(0xFF0A0A0C)],
        ).createShader(Rect.fromCircle(center: Offset(cx, cy), radius: r)),
    );

    // Gold rim
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8
        ..color = const Color(0xFFF59E0B).withValues(alpha: 0.75 + glow * 0.2),
    );

    // Inner facet lines
    final facetPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.7
      ..color = const Color(0xFFFBBF24).withValues(alpha: 0.22);
    for (var i = 0; i < facets; i++) {
      final a = rot + (i / facets) * math.pi * 2 - math.pi / 2;
      canvas.drawLine(
        Offset(cx, cy),
        Offset(cx + math.cos(a) * r * 0.88, cy + math.sin(a) * r * 0.8),
        facetPaint,
      );
    }

    // Top highlight facet
    final hi = Path()
      ..moveTo(cx, cy - r * 0.15)
      ..lineTo(cx - r * 0.32, cy - r * 0.55)
      ..lineTo(cx + r * 0.28, cy - r * 0.58)
      ..close();
    canvas.drawPath(
      hi,
      Paint()..color = Colors.white.withValues(alpha: 0.1 + glow * 0.08),
    );

    // Central gold number / dX label
    final label = value > 0 ? '$value' : 'd$sides';
    final tp = TextPainter(
      text: TextSpan(
        text: label,
        style: TextStyle(
          color: const Color(0xFFFBBF24),
          fontSize: label.length >= 3 ? 16 : (label.length == 2 ? 20 : 24),
          fontWeight: FontWeight.w900,
          letterSpacing: -0.5,
          shadows: [
            Shadow(
              color: const Color(0xFFF59E0B).withValues(alpha: 0.55),
              blurRadius: 8,
            ),
          ],
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, Offset(cx - tp.width / 2, cy - tp.height / 2));
  }

  @override
  bool shouldRepaint(covariant BoardgamePolyDicePainter old) =>
      old.sides != sides ||
      old.value != value ||
      old.spin != spin ||
      old.glow != glow;
}

/// Widget dé polyédrique : spin puis résultat.
class BoardgameTrueDice3D extends StatelessWidget {
  const BoardgameTrueDice3D({
    super.key,
    required this.animation,
    required this.holdProgress,
    required this.sides,
    required this.face,
    required this.onTap,
    required this.onLongPressStart,
    required this.onLongPressEnd,
    this.rollingFace,
    this.dieSize = 68,
  });

  final Animation<double> animation;
  final double holdProgress;
  final int sides;
  final int face; // 0 = show dX at rest before first roll
  final int? rollingFace;
  final VoidCallback onTap;
  final VoidCallback onLongPressStart;
  final VoidCallback onLongPressEnd;
  final double dieSize;

  @override
  Widget build(BuildContext context) {
    final holdBox = dieSize + 10;
    return GestureDetector(
      onTap: onTap,
      onLongPressStart: (_) => onLongPressStart(),
      onLongPressEnd: (_) => onLongPressEnd(),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AnimatedBuilder(
              animation: animation,
              builder: (context, _) {
                final t = Curves.easeOutCubic.transform(animation.value);
                final spinning = animation.value > 0 && animation.value < 1;
                final display = spinning
                    ? (rollingFace ??
                        (1 +
                            ((t * sides * 3.7).floor() %
                                math.max(sides, 1))))
                    : face;
                final bounce = math.sin(t * math.pi) * -(dieSize * 0.2);
                return Stack(
                  alignment: Alignment.center,
                  children: [
                    if (holdProgress > 0)
                      SizedBox(
                        width: holdBox,
                        height: holdBox,
                        child: CircularProgressIndicator(
                          value: holdProgress,
                          strokeWidth: 3.5,
                          color: const Color(0xFFF59E0B),
                          backgroundColor:
                              Colors.white.withValues(alpha: 0.12),
                        ),
                      ),
                    Transform.translate(
                      offset: Offset(0, bounce),
                      child: CustomPaint(
                        size: Size(dieSize, dieSize),
                        painter: BoardgamePolyDicePainter(
                          sides: math.max(sides, 2),
                          value: display,
                          spin: spinning ? t * 1.8 : 0.08,
                          glow: spinning ? 0.4 : 0.15,
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
            const SizedBox(height: 4),
            Text(
              face > 0 ? 'd$sides · $face' : 'd$sides',
              style: TextStyle(
                color: const Color(0xFFFBBF24).withValues(alpha: 0.9),
                fontSize: dieSize < 50 ? 10 : 11,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
