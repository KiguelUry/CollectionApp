import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Cube 3D à 6 faces (projection + tri Z), points dorés, jamais écrasé.
class BoardgameTrueDice3DPainter extends CustomPainter {
  BoardgameTrueDice3DPainter({
    required this.rotX,
    required this.rotY,
    this.sizeFactor = 1,
  });

  final double rotX;
  final double rotY;
  final double sizeFactor;

  static const _pips = <int, List<Offset>>{
    1: [Offset(0, 0)],
    2: [Offset(-0.45, -0.45), Offset(0.45, 0.45)],
    3: [Offset(-0.45, -0.45), Offset(0, 0), Offset(0.45, 0.45)],
    4: [
      Offset(-0.45, -0.45),
      Offset(0.45, -0.45),
      Offset(-0.45, 0.45),
      Offset(0.45, 0.45),
    ],
    5: [
      Offset(-0.45, -0.45),
      Offset(0.45, -0.45),
      Offset(0, 0),
      Offset(-0.45, 0.45),
      Offset(0.45, 0.45),
    ],
    6: [
      Offset(-0.45, -0.55),
      Offset(0.45, -0.55),
      Offset(-0.45, 0),
      Offset(0.45, 0),
      Offset(-0.45, 0.55),
      Offset(0.45, 0.55),
    ],
  };

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;
    final half = math.min(size.width, size.height) * 0.32 * sizeFactor;

    // Vertices of a cube centered at origin
    final verts = <Offset3>[
      for (final x in [-1.0, 1.0])
        for (final y in [-1.0, 1.0])
          for (final z in [-1.0, 1.0]) Offset3(x * half, y * half, z * half),
    ];

    Offset3 rotate(Offset3 v) {
      // rotX then rotY
      final cosX = math.cos(rotX);
      final sinX = math.sin(rotX);
      final y1 = v.y * cosX - v.z * sinX;
      final z1 = v.y * sinX + v.z * cosX;
      final cosY = math.cos(rotY);
      final sinY = math.sin(rotY);
      final x2 = v.x * cosY + z1 * sinY;
      final z2 = -v.x * sinY + z1 * cosY;
      return Offset3(x2, y1, z2);
    }

    final rotated = verts.map(rotate).toList();

    // Faces: (indices into verts, pip face number 1-6)
    // +Z=1, -Z=6, +Y=2, -Y=5, +X=3, -X=4 (standard opposite sum 7)
    const faces = <(List<int>, int)>[
      ([1, 5, 7, 3], 1), // +Z
      ([0, 2, 6, 4], 6), // -Z
      ([2, 3, 7, 6], 2), // +Y
      ([0, 4, 5, 1], 5), // -Y
      ([4, 6, 7, 5], 3), // +X
      ([0, 1, 3, 2], 4), // -X
    ];

    final projected = rotated
        .map((v) => Offset(cx + v.x * (1 + v.z * 0.0018), cy + v.y * (1 + v.z * 0.0018)))
        .toList();

    final faceData = <({double z, List<Offset> pts, int pip, Offset3 n})>[];
    for (final (idx, pip) in faces) {
      final pts = [for (final i in idx) projected[i]];
      final zAvg =
          (rotated[idx[0]].z + rotated[idx[1]].z + rotated[idx[2]].z + rotated[idx[3]].z) /
              4;
      // Face normal approx from first triangle
      final a = rotated[idx[0]];
      final b = rotated[idx[1]];
      final c = rotated[idx[2]];
      final n = _cross(_sub(b, a), _sub(c, a));
      faceData.add((z: zAvg, pts: pts, pip: pip, n: n));
    }
    faceData.sort((a, b) => a.z.compareTo(b.z));

    // Soft ground shadow
    canvas.drawOval(
      Rect.fromCenter(center: Offset(cx, cy + half * 1.35), width: half * 2.2, height: half * 0.55),
      Paint()
        ..color = Colors.black.withValues(alpha: 0.35)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
    );

    for (final f in faceData) {
      // Back-face cull: if normal.z roughly points away, still draw darker for volume
      final facing = f.n.z;
      final path = Path()..addPolygon(f.pts, true);
      final shade = facing > 0 ? 1.0 : 0.55;
      final base = Color.lerp(
            const Color(0xFF1A1A20),
            const Color(0xFF2A2A32),
            shade.clamp(0.0, 1.0),
          )!;
      canvas.drawPath(path, Paint()..color = base);
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4
          ..color = const Color(0xFFF59E0B).withValues(alpha: 0.55),
      );

      // Bevel highlight on facing faces
      if (facing > 0.05) {
        final center = Offset(
          (f.pts[0].dx + f.pts[1].dx + f.pts[2].dx + f.pts[3].dx) / 4,
          (f.pts[0].dy + f.pts[1].dy + f.pts[2].dy + f.pts[3].dy) / 4,
        );
        for (final pip in _pips[f.pip] ?? const <Offset>[]) {
          // Map local face UV roughly using edges
          final u = pip.dx;
          final v = pip.dy;
          final right = Offset(
            (f.pts[1].dx - f.pts[0].dx + f.pts[2].dx - f.pts[3].dx) / 4,
            (f.pts[1].dy - f.pts[0].dy + f.pts[2].dy - f.pts[3].dy) / 4,
          );
          final up = Offset(
            (f.pts[3].dx - f.pts[0].dx + f.pts[2].dx - f.pts[1].dx) / 4,
            (f.pts[3].dy - f.pts[0].dy + f.pts[2].dy - f.pts[1].dy) / 4,
          );
          final p = center + right * u * 1.6 + up * v * 1.6;
          canvas.drawCircle(
            p,
            half * 0.12,
            Paint()
              ..color = const Color(0xFFF59E0B).withValues(alpha: 0.35)
              ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2),
          );
          canvas.drawCircle(p, half * 0.09, Paint()..color = const Color(0xFFFBBF24));
        }
      }
    }
  }

  static Offset3 _sub(Offset3 a, Offset3 b) => Offset3(a.x - b.x, a.y - b.y, a.z - b.z);
  static Offset3 _cross(Offset3 a, Offset3 b) => Offset3(
        a.y * b.z - a.z * b.y,
        a.z * b.x - a.x * b.z,
        a.x * b.y - a.y * b.x,
      );

  @override
  bool shouldRepaint(covariant BoardgameTrueDice3DPainter old) =>
      old.rotX != rotX || old.rotY != rotY || old.sizeFactor != sizeFactor;
}

class Offset3 {
  const Offset3(this.x, this.y, this.z);
  final double x, y, z;
}

/// Widget dé 3D avec lancer en volume + rebond.
class BoardgameTrueDice3D extends StatelessWidget {
  const BoardgameTrueDice3D({
    super.key,
    required this.animation,
    required this.holdProgress,
    required this.onTap,
    required this.onLongPressStart,
    required this.onLongPressEnd,
  });

  final Animation<double> animation;
  final double holdProgress;
  final VoidCallback onTap;
  final VoidCallback onLongPressStart;
  final VoidCallback onLongPressEnd;

  @override
  Widget build(BuildContext context) {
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
                final rotX = t * math.pi * 4.2 + 0.45;
                final rotY = t * math.pi * 5.1 + 0.65;
                final bounce = math.sin(t * math.pi) * -18;
                // Settle near isometric when idle
                final idleX = 0.55;
                final idleY = 0.70;
                final useRx = animation.value == 0 ? idleX : rotX;
                final useRy = animation.value == 0 ? idleY : rotY;
                return Stack(
                  alignment: Alignment.center,
                  children: [
                    if (holdProgress > 0)
                      SizedBox(
                        width: 78,
                        height: 78,
                        child: CircularProgressIndicator(
                          value: holdProgress,
                          strokeWidth: 3.5,
                          color: const Color(0xFFF59E0B),
                          backgroundColor: Colors.white.withValues(alpha: 0.12),
                        ),
                      ),
                    Transform.translate(
                      offset: Offset(0, bounce),
                      child: CustomPaint(
                        size: const Size(68, 68),
                        painter: BoardgameTrueDice3DPainter(
                          rotX: useRx,
                          rotY: useRy,
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
            const SizedBox(height: 6),
            const Text(
              'Tirage 3D',
              style: TextStyle(
                color: Color(0xFFA1A1AA),
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
