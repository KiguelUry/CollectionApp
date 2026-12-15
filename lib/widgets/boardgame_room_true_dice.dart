import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Orientations cibles : face [1..6] bien face caméra.
class DiceFacePose {
  const DiceFacePose(this.rx, this.ry);
  final double rx;
  final double ry;

  static const map = <int, DiceFacePose>{
    1: DiceFacePose(0.15, 0.20),
    2: DiceFacePose(-math.pi / 2 + 0.12, 0.18),
    3: DiceFacePose(0.12, math.pi / 2 + 0.12),
    4: DiceFacePose(0.12, -math.pi / 2 + 0.12),
    5: DiceFacePose(math.pi / 2 + 0.12, 0.18),
    6: DiceFacePose(math.pi - 0.15, 0.20),
  };

  static DiceFacePose forFace(int face) => map[face.clamp(1, 6)]!;
}

/// Cube 3D à 6 faces avec vrai backface culling.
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

    final verts = <Offset3>[
      for (final x in [-1.0, 1.0])
        for (final y in [-1.0, 1.0])
          for (final z in [-1.0, 1.0]) Offset3(x * half, y * half, z * half),
    ];

    Offset3 rotate(Offset3 v) {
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

    // Local normals before rotation (outward)
    final faceDefs = <(List<int>, int, Offset3)>[
      ([1, 5, 7, 3], 1, const Offset3(0, 0, 1)),
      ([0, 2, 6, 4], 6, const Offset3(0, 0, -1)),
      ([2, 3, 7, 6], 2, const Offset3(0, 1, 0)),
      ([0, 4, 5, 1], 5, const Offset3(0, -1, 0)),
      ([4, 6, 7, 5], 3, const Offset3(1, 0, 0)),
      ([0, 1, 3, 2], 4, const Offset3(-1, 0, 0)),
    ];

    final projected = rotated
        .map(
          (v) => Offset(
            cx + v.x * (1 + v.z * 0.0018),
            cy + v.y * (1 + v.z * 0.0018),
          ),
        )
        .toList();

    final faceData = <({double z, List<Offset> pts, int pip, double facing})>[];
    for (final (idx, pip, localN) in faceDefs) {
      final n = rotate(localN);
      // Vrai backface culling : normale vers +Z caméra
      if (n.z <= 0.02) continue;
      final pts = [for (final i in idx) projected[i]];
      final zAvg = (rotated[idx[0]].z +
              rotated[idx[1]].z +
              rotated[idx[2]].z +
              rotated[idx[3]].z) /
          4;
      faceData.add((z: zAvg, pts: pts, pip: pip, facing: n.z));
    }
    faceData.sort((a, b) => a.z.compareTo(b.z));

    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(cx, cy + half * 1.35),
        width: half * 2.2,
        height: half * 0.55,
      ),
      Paint()
        ..color = Colors.black.withValues(alpha: 0.35)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
    );

    for (final f in faceData) {
      final path = Path()..addPolygon(f.pts, true);
      final shade = (0.55 + 0.45 * f.facing).clamp(0.55, 1.0);
      final base = Color.lerp(
        const Color(0xFF1A1A20),
        const Color(0xFF2E2E38),
        shade,
      )!;
      canvas.drawPath(path, Paint()..color = base);
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4
          ..color = const Color(0xFFF59E0B).withValues(alpha: 0.55),
      );

      final center = Offset(
        (f.pts[0].dx + f.pts[1].dx + f.pts[2].dx + f.pts[3].dx) / 4,
        (f.pts[0].dy + f.pts[1].dy + f.pts[2].dy + f.pts[3].dy) / 4,
      );
      for (final pip in _pips[f.pip] ?? const <Offset>[]) {
        final right = Offset(
          (f.pts[1].dx - f.pts[0].dx + f.pts[2].dx - f.pts[3].dx) / 4,
          (f.pts[1].dy - f.pts[0].dy + f.pts[2].dy - f.pts[3].dy) / 4,
        );
        final up = Offset(
          (f.pts[3].dx - f.pts[0].dx + f.pts[2].dx - f.pts[1].dx) / 4,
          (f.pts[3].dy - f.pts[0].dy + f.pts[2].dy - f.pts[1].dy) / 4,
        );
        final p = center + right * pip.dx * 1.6 + up * pip.dy * 1.6;
        canvas.drawCircle(
          p,
          half * 0.12,
          Paint()
            ..color = const Color(0xFFF59E0B).withValues(alpha: 0.35)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2),
        );
        canvas.drawCircle(
          p,
          half * 0.09,
          Paint()..color = const Color(0xFFFBBF24),
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant BoardgameTrueDice3DPainter old) =>
      old.rotX != rotX || old.rotY != rotY || old.sizeFactor != sizeFactor;
}

class Offset3 {
  const Offset3(this.x, this.y, this.z);
  final double x, y, z;
}

/// Widget dé 3D : spin puis pose sur la face tirée.
class BoardgameTrueDice3D extends StatelessWidget {
  const BoardgameTrueDice3D({
    super.key,
    required this.animation,
    required this.holdProgress,
    required this.face,
    required this.onTap,
    required this.onLongPressStart,
    required this.onLongPressEnd,
  });

  final Animation<double> animation;
  final double holdProgress;
  final int face;
  final VoidCallback onTap;
  final VoidCallback onLongPressStart;
  final VoidCallback onLongPressEnd;

  @override
  Widget build(BuildContext context) {
    final pose = DiceFacePose.forFace(face);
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
                final spinX = t * math.pi * 4.2;
                final spinY = t * math.pi * 5.1;
                final bounce = math.sin(t * math.pi) * -18;
                // Blend spin → target pose
                final useRx = (1 - t) * (0.55 + spinX) + t * pose.rx;
                final useRy = (1 - t) * (0.70 + spinY) + t * pose.ry;
                final idle = animation.value == 0;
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
                          backgroundColor:
                              Colors.white.withValues(alpha: 0.12),
                        ),
                      ),
                    Transform.translate(
                      offset: Offset(0, bounce),
                      child: CustomPaint(
                        size: const Size(68, 68),
                        painter: BoardgameTrueDice3DPainter(
                          rotX: idle ? pose.rx : useRx,
                          rotY: idle ? pose.ry : useRy,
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
