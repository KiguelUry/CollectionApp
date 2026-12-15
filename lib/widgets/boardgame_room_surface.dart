import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum TableSurfaceTheme {
  greenFelt,
  blueNeoprene,
  rawWood,
  burgundyVelvet,
  obsidianMat;

  String get label => switch (this) {
        TableSurfaceTheme.greenFelt => 'Feutrine verte',
        TableSurfaceTheme.blueNeoprene => 'Néoprène bleu',
        TableSurfaceTheme.rawWood => 'Bois brut',
        TableSurfaceTheme.burgundyVelvet => 'Velours bordeaux',
        TableSurfaceTheme.obsidianMat => 'Néoprène noir',
      };

  Color get previewColor => switch (this) {
        TableSurfaceTheme.greenFelt => const Color(0xFF14532D),
        TableSurfaceTheme.blueNeoprene => const Color(0xFF1E3A5F),
        TableSurfaceTheme.rawWood => const Color(0xFF6B4423),
        TableSurfaceTheme.burgundyVelvet => const Color(0xFF4A1528),
        TableSurfaceTheme.obsidianMat => const Color(0xFF1C1C22),
      };

  static const prefsKey = 'bg_table_surface_v1';

  static Future<TableSurfaceTheme> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(prefsKey);
      return TableSurfaceTheme.values.firstWhere(
        (e) => e.name == raw,
        orElse: () => TableSurfaceTheme.greenFelt,
      );
    } catch (_) {
      return TableSurfaceTheme.greenFelt;
    }
  }

  Future<void> save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(prefsKey, name);
  }
}

class RoomDecorSettings {
  RoomDecorSettings({
    this.hangingPlant = true,
    this.warmMug = true,
    this.woodMeeples = true,
    this.amberCandle = true,
    this.diceTray = true,
    this.showLampshade = true,
  });

  bool hangingPlant;
  bool warmMug;
  bool woodMeeples;
  bool amberCandle;
  bool diceTray;
  bool showLampshade;

  static const prefsKey = 'bg_room_decor_v1';

  RoomDecorSettings copyWith({
    bool? hangingPlant,
    bool? warmMug,
    bool? woodMeeples,
    bool? amberCandle,
    bool? diceTray,
    bool? showLampshade,
  }) =>
      RoomDecorSettings(
        hangingPlant: hangingPlant ?? this.hangingPlant,
        warmMug: warmMug ?? this.warmMug,
        woodMeeples: woodMeeples ?? this.woodMeeples,
        amberCandle: amberCandle ?? this.amberCandle,
        diceTray: diceTray ?? this.diceTray,
        showLampshade: showLampshade ?? this.showLampshade,
      );

  Map<String, dynamic> toJson() => {
        'hangingPlant': hangingPlant,
        'warmMug': warmMug,
        'woodMeeples': woodMeeples,
        'amberCandle': amberCandle,
        'diceTray': diceTray,
        'showLampshade': showLampshade,
      };

  factory RoomDecorSettings.fromJson(Map<String, dynamic> j) {
    // Migration douce depuis les anciennes clés.
    final mug = j['warmMug'] as bool? ?? j['mugCoaster'] as bool? ?? true;
    final candle =
        j['amberCandle'] as bool? ?? j['vintageLantern'] as bool? ?? true;
    return RoomDecorSettings(
      hangingPlant: j['hangingPlant'] as bool? ?? true,
      warmMug: mug,
      woodMeeples: j['woodMeeples'] as bool? ?? true,
      amberCandle: candle,
      diceTray: j['diceTray'] as bool? ?? true,
      showLampshade: j['showLampshade'] as bool? ?? true,
    );
  }

  static Future<RoomDecorSettings> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(prefsKey);
      if (raw == null || raw.isEmpty) return RoomDecorSettings();
      return RoomDecorSettings.fromJson(
        jsonDecode(raw) as Map<String, dynamic>,
      );
    } catch (_) {
      return RoomDecorSettings();
    }
  }

  Future<void> save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(prefsKey, jsonEncode(toJson()));
  }
}

/// Dessine le plateau + surface selon [TableSurfaceTheme].
class TableSurfacePainter extends CustomPainter {
  TableSurfacePainter({
    required this.lampOn,
    required this.glowColor,
    required this.flicker,
    required this.frameLight,
    required this.frameDark,
    required this.surface,
    required this.highlightDrop,
    this.softShadows = true,
  });

  final bool lampOn;
  final Color glowColor;
  final double flicker;
  final Color frameLight;
  final Color frameDark;
  final TableSurfaceTheme surface;
  final bool highlightDrop;
  final bool softShadows;

  @override
  void paint(Canvas canvas, Size size) {
    final topInset = size.width * 0.11;
    final outer = Path()
      ..moveTo(topInset, 14)
      ..lineTo(size.width - topInset, 14)
      ..lineTo(size.width - 6, size.height - 14)
      ..lineTo(6, size.height - 14)
      ..close();

    // Soft contact shadow — RadialGradient on mobile (no MaskFilter.offscreen).
    if (softShadows) {
      canvas.drawPath(
        outer.shift(const Offset(0, 12)),
        Paint()
          ..color = Colors.black.withValues(alpha: 0.65)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 18),
      );
    } else {
      final shadowRect = Rect.fromLTWH(
        6,
        size.height * 0.55,
        size.width - 12,
        size.height * 0.4,
      );
      canvas.drawOval(
        shadowRect,
        Paint()
          ..shader = RadialGradient(
            colors: [
              Colors.black.withValues(alpha: 0.45),
              Colors.transparent,
            ],
          ).createShader(shadowRect),
      );
    }

    final frontEdge = Path()
      ..moveTo(6, size.height - 14)
      ..lineTo(size.width - 6, size.height - 14)
      ..lineTo(size.width - 14, size.height)
      ..lineTo(14, size.height)
      ..close();
    canvas.drawPath(frontEdge, Paint()..color = frameDark);

    canvas.drawPath(
      outer,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [frameLight, frameDark],
        ).createShader(Offset.zero & size),
    );

    final felt = Path()
      ..moveTo(topInset + 18, 28)
      ..lineTo(size.width - topInset - 18, 28)
      ..lineTo(size.width - 26, size.height - 28)
      ..lineTo(26, size.height - 28)
      ..close();

    canvas.save();
    canvas.clipPath(felt);

    switch (surface) {
      case TableSurfaceTheme.greenFelt:
        _paintMat(
          canvas,
          size,
          felt,
          base: const Color(0xFF123528),
          deep: const Color(0xFF0C2118),
        );
        _paintGrain(canvas, size, felt, const Color(0xFF1A4A34), 0.045);
        _paintInnerStitch(
          canvas,
          felt,
          const Color(0xFFD4A017).withValues(alpha: 0.35),
        );
      case TableSurfaceTheme.blueNeoprene:
        _paintMat(
          canvas,
          size,
          felt,
          base: const Color(0xFF152536),
          deep: const Color(0xFF0D1722),
        );
        _paintGrid(canvas, size, felt, const Color(0xFF8BB8D9), 0.04);
        _paintInnerStitch(
          canvas,
          felt,
          const Color(0xFF7EB6D9).withValues(alpha: 0.4),
        );
      case TableSurfaceTheme.rawWood:
        _paintWoodBoards(canvas, size, felt, frameLight, frameDark);
      case TableSurfaceTheme.burgundyVelvet:
        _paintMat(
          canvas,
          size,
          felt,
          base: const Color(0xFF3A1220),
          deep: const Color(0xFF220A14),
        );
        _paintGrain(canvas, size, felt, const Color(0xFF5C1E32), 0.035);
      case TableSurfaceTheme.obsidianMat:
        _paintMat(
          canvas,
          size,
          felt,
          base: const Color(0xFF1A1A20),
          deep: const Color(0xFF101014),
        );
        canvas.drawPath(
          felt,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.2
            ..color = Colors.white.withValues(alpha: 0.08),
        );
    }

    if (lampOn) {
      canvas.drawPath(
        felt,
        Paint()
          ..shader = RadialGradient(
            center: const Alignment(0, -0.15),
            radius: 0.72,
            colors: [
              glowColor.withValues(alpha: 0.12 * flicker),
              Colors.transparent,
            ],
          ).createShader(Offset.zero & size),
      );
    }
    canvas.restore();

    canvas.drawPath(
      felt,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = highlightDrop ? 2.5 : 1.1
        ..color = highlightDrop
            ? const Color(0xFFF59E0B)
            : Colors.white.withValues(alpha: 0.10),
    );
  }

  void _paintMat(
    Canvas canvas,
    Size size,
    Path felt, {
    required Color base,
    required Color deep,
  }) {
    canvas.drawPath(
      felt,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(0, -0.2),
          radius: 0.95,
          colors: [base, deep],
        ).createShader(Offset.zero & size),
    );
  }

  void _paintGrain(
    Canvas canvas,
    Size size,
    Path felt,
    Color color,
    double opacity,
  ) {
    final rng = math.Random(42);
    final paint = Paint()..color = color.withValues(alpha: opacity);
    final bounds = felt.getBounds();
    for (var i = 0; i < 380; i++) {
      final x = bounds.left + rng.nextDouble() * bounds.width;
      final y = bounds.top + rng.nextDouble() * bounds.height;
      canvas.drawCircle(Offset(x, y), 0.6 + rng.nextDouble() * 0.7, paint);
    }
  }

  void _paintGrid(
    Canvas canvas,
    Size size,
    Path felt,
    Color color,
    double opacity,
  ) {
    final paint = Paint()
      ..color = color.withValues(alpha: opacity)
      ..strokeWidth = 0.6;
    final bounds = felt.getBounds();
    const step = 10.0;
    for (var x = bounds.left; x < bounds.right; x += step) {
      canvas.drawLine(Offset(x, bounds.top), Offset(x, bounds.bottom), paint);
    }
    for (var y = bounds.top; y < bounds.bottom; y += step) {
      canvas.drawLine(Offset(bounds.left, y), Offset(bounds.right, y), paint);
    }
  }

  void _paintInnerStitch(Canvas canvas, Path felt, Color color) {
    final metrics = felt.computeMetrics().toList();
    if (metrics.isEmpty) return;
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.1
      ..style = PaintingStyle.stroke;
    for (final m in metrics) {
      final inset = Path();
      for (var d = 0.0; d < m.length; d += 6) {
        final t = m.getTangentForOffset(d);
        if (t == null) continue;
        if (d == 0) {
          inset.moveTo(t.position.dx, t.position.dy);
        } else {
          inset.lineTo(t.position.dx, t.position.dy);
        }
      }
      canvas.drawPath(inset, paint);
    }
  }

  void _paintWoodBoards(
    Canvas canvas,
    Size size,
    Path felt,
    Color light,
    Color dark,
  ) {
    final bounds = felt.getBounds();
    canvas.drawPath(
      felt,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.lerp(light, dark, 0.15)!,
            dark,
          ],
        ).createShader(bounds),
    );
    final line = Paint()
      ..color = Colors.black.withValues(alpha: 0.18)
      ..strokeWidth = 1;
    final vein = Paint()
      ..color = Colors.white.withValues(alpha: 0.04)
      ..strokeWidth = 0.8;
    const boards = 5;
    for (var i = 1; i < boards; i++) {
      final t = i / boards;
      final y = bounds.top + bounds.height * t;
      canvas.drawLine(
        Offset(bounds.left + 4, y),
        Offset(bounds.right - 4, y),
        line,
      );
    }
    final rng = math.Random(7);
    for (var i = 0; i < 18; i++) {
      final y = bounds.top + rng.nextDouble() * bounds.height;
      canvas.drawLine(
        Offset(bounds.left + 8, y),
        Offset(bounds.right - 8, y + (rng.nextDouble() - 0.5) * 6),
        vein,
      );
    }
  }

  @override
  bool shouldRepaint(covariant TableSurfacePainter old) =>
      old.lampOn != lampOn ||
      old.flicker != flicker ||
      old.surface != surface ||
      old.highlightDrop != highlightDrop ||
      old.frameLight != frameLight ||
      old.frameDark != frameDark ||
      old.softShadows != softShadows;
}

/// Décor cosy vectoriel (plante, tasse, meeples, photophore) — zéro blur lourd.
class RoomDecorPainter extends CustomPainter {
  RoomDecorPainter({
    required this.settings,
    required this.lampOn,
    required this.tavern,
    required this.candleTime,
    required this.isShelfView,
    required this.mugPuff,
    this.compact = false,
  });

  final RoomDecorSettings settings;
  final bool lampOn;
  final bool tavern;
  final double candleTime;
  final bool isShelfView;
  final double mugPuff;
  final bool compact;

  @override
  void paint(Canvas canvas, Size size) {
    if (settings.hangingPlant) _paintPlant(canvas, size);
    if (settings.woodMeeples) _paintMeeples(canvas, size);
    if (settings.amberCandle) _paintCandle(canvas, size);
    if (settings.warmMug && !isShelfView) _paintMug(canvas, size);
  }

  void _paintPlant(Canvas canvas, Size size) {
    final s = compact ? 0.78 : 1.0;
    final origin = Offset(
      size.width * (isShelfView ? 0.045 : 0.06),
      size.height * 0.028,
    );
    final sway = math.sin(candleTime * 0.55) * 1.4 * s;
    final vine = Paint()
      ..color = const Color(0xFF1A3A28).withValues(alpha: 0.88)
      ..strokeWidth = 1.6 * s
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    for (var stem = 0; stem < 2; stem++) {
      final ox = origin.dx + stem * 9 * s;
      final path = Path()
        ..moveTo(ox, origin.dy)
        ..cubicTo(
          ox + sway,
          origin.dy + 22 * s,
          ox - 6 * s + sway,
          origin.dy + 44 * s,
          ox - 3 * s + sway * 0.4,
          origin.dy + 62 * s,
        );
      canvas.drawPath(path, vine);

      for (var leaf = 0; leaf < 4; leaf++) {
        final t = (leaf + 1) / 5.0;
        final ly = origin.dy + (18 + leaf * 11) * s;
        final lx = ox - 2 * s + sway * t + (stem == 0 ? -1 : 2) * s;
        final leafPath = Path()
          ..moveTo(lx, ly)
          ..quadraticBezierTo(
            lx + (stem == 0 ? -7 : 7) * s,
            ly + 3 * s,
            lx + (stem == 0 ? -1 : 1) * s,
            ly + 9 * s,
          )
          ..quadraticBezierTo(lx + (stem == 0 ? -4 : 4) * s, ly + 4 * s, lx, ly);
        canvas.drawPath(
          leafPath,
          Paint()
            ..color = Color.lerp(
              const Color(0xFF2F6B45),
              const Color(0xFF1E4A30),
              leaf / 4,
            )!
                .withValues(alpha: 0.82),
        );
      }
    }
  }

  void _paintMug(Canvas canvas, Size size) {
    final s = compact ? 0.82 : 1.0;
    // Coin haut-droit du tapis (Vue Table).
    final c = Offset(size.width * 0.86, size.height * (compact ? 0.20 : 0.24));
    canvas.drawOval(
      Rect.fromCenter(
        center: c.translate(0, 11 * s),
        width: 26 * s,
        height: 9 * s,
      ),
      Paint()..color = const Color(0xFFA67C52).withValues(alpha: 0.7),
    );
    final mug = RRect.fromRectAndRadius(
      Rect.fromCenter(center: c, width: 15 * s, height: 16 * s),
      Radius.circular(3 * s),
    );
    canvas.drawRRect(mug, Paint()..color = const Color(0xFF2C2420));
    canvas.drawOval(
      Rect.fromCenter(center: c.translate(0, -4 * s), width: 11 * s, height: 5 * s),
      Paint()..color = const Color(0xFF6B3E1F),
    );
    canvas.drawArc(
      Rect.fromCenter(center: c.translate(10 * s, 0), width: 9 * s, height: 11 * s),
      -math.pi / 2,
      math.pi,
      false,
      Paint()
        ..color = const Color(0xFF2C2420)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2 * s,
    );
    final steamA = 0.22 + 0.12 * math.sin(candleTime * 2.1) + mugPuff * 0.4;
    final steam = Paint()
      ..color = Colors.white.withValues(alpha: steamA.clamp(0.0, 0.6))
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.15 * s
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < 2; i++) {
      final path = Path()
        ..moveTo(c.dx - 3 * s + i * 5.5 * s, c.dy - 11 * s)
        ..cubicTo(
          c.dx - 5 * s + i * 7 * s,
          c.dy - 20 * s - mugPuff * 8,
          c.dx + 1 * s + i * 3 * s,
          c.dy - 26 * s - mugPuff * 12,
          c.dx - 1 * s + i * 4 * s,
          c.dy - 34 * s - mugPuff * 16,
        );
      canvas.drawPath(path, steam);
    }
  }

  void _paintMeeples(Canvas canvas, Size size) {
    final s = compact ? 0.75 : 1.0;
    final baseY = isShelfView
        ? size.height * 0.955
        : size.height * (compact ? 0.72 : 0.78);
    final startX = size.width * (isShelfView ? 0.38 : 0.42);
    const colors = [
      Color(0xFFD97706), // ambre
      Color(0xFF0D9488), // turquoise
      Color(0xFFB45309), // rouge brique
    ];
    for (var i = 0; i < 3; i++) {
      _drawMeeple(
        canvas,
        Offset(startX + i * 16 * s, baseY),
        colors[i],
        16 * s,
      );
    }
  }

  void _drawMeeple(Canvas canvas, Offset feet, Color color, double h) {
    final w = h * 0.55;
    final path = Path()
      ..moveTo(feet.dx, feet.dy)
      ..lineTo(feet.dx - w * 0.55, feet.dy)
      ..lineTo(feet.dx - w * 0.42, feet.dy - h * 0.28)
      ..lineTo(feet.dx - w * 0.55, feet.dy - h * 0.55)
      ..lineTo(feet.dx - w * 0.18, feet.dy - h * 0.58)
      ..quadraticBezierTo(
        feet.dx,
        feet.dy - h * 0.92,
        feet.dx + w * 0.18,
        feet.dy - h * 0.58,
      )
      ..lineTo(feet.dx + w * 0.55, feet.dy - h * 0.55)
      ..lineTo(feet.dx + w * 0.42, feet.dy - h * 0.28)
      ..lineTo(feet.dx + w * 0.55, feet.dy)
      ..close();
    canvas.drawPath(path, Paint()..color = color.withValues(alpha: 0.92));
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.7
        ..color = Colors.black.withValues(alpha: 0.25),
    );
  }

  void _paintCandle(Canvas canvas, Size size) {
    final s = compact ? 0.8 : 1.0;
    final base = Offset(
      size.width * (isShelfView ? 0.92 : 0.90),
      isShelfView ? size.height * 0.07 : size.height * (compact ? 0.18 : 0.22),
    );
    // Photophore ambré.
    final glass = RRect.fromRectAndRadius(
      Rect.fromCenter(center: base, width: 14 * s, height: 18 * s),
      Radius.circular(3 * s),
    );
    canvas.drawRRect(
      glass,
      Paint()..color = const Color(0xFFB45309).withValues(alpha: 0.35),
    );
    canvas.drawRRect(
      glass,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.1 * s
        ..color = const Color(0xFFD97706).withValues(alpha: 0.75),
    );
    canvas.drawOval(
      Rect.fromCenter(
        center: base.translate(0, 7 * s),
        width: 12 * s,
        height: 4 * s,
      ),
      Paint()..color = const Color(0xFF78350F).withValues(alpha: 0.55),
    );
    if (lampOn) {
      final flicker =
          0.72 + 0.28 * math.sin(candleTime * (tavern ? 10.5 : 3.8));
      final flame = Path()
        ..moveTo(base.dx, base.dy - 14 * s * flicker)
        ..quadraticBezierTo(
          base.dx + 3.2 * s,
          base.dy - 6 * s,
          base.dx,
          base.dy - 2 * s,
        )
        ..quadraticBezierTo(
          base.dx - 3.2 * s,
          base.dy - 6 * s,
          base.dx,
          base.dy - 14 * s * flicker,
        );
      canvas.drawPath(
        flame,
        Paint()..color = const Color(0xFFFBBF24).withValues(alpha: 0.95 * flicker),
      );
      canvas.drawCircle(
        Offset(base.dx, base.dy - 5 * s),
        1.6 * s,
        Paint()..color = const Color(0xFFFFF7ED).withValues(alpha: flicker),
      );
    }
  }

  @override
  bool shouldRepaint(covariant RoomDecorPainter old) =>
      old.lampOn != lampOn ||
      old.tavern != tavern ||
      old.candleTime != candleTime ||
      old.isShelfView != isShelfView ||
      old.mugPuff != mugPuff ||
      old.compact != compact ||
      old.settings.hangingPlant != settings.hangingPlant ||
      old.settings.warmMug != settings.warmMug ||
      old.settings.woodMeeples != settings.woodMeeples ||
      old.settings.amberCandle != settings.amberCandle ||
      old.settings.diceTray != settings.diceTray;
}

/// Coupelle / piste à dés sous le dX.
class DiceTrayPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final r = RRect.fromRectAndRadius(
      Rect.fromLTWH(2, 8, size.width - 4, size.height - 10),
      const Radius.circular(10),
    );
    canvas.drawRRect(
      r,
      Paint()..color = const Color(0xFF2C1810),
    );
    canvas.drawRRect(
      r.deflate(3),
      Paint()..color = const Color(0xFF1A3A28).withValues(alpha: 0.85),
    );
    canvas.drawRRect(
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = const Color(0xFF5C3A24),
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Petite suspension discrète (max ~110×24 coupole) + fil + liseré doré.
class SuspendedLampshadePainter extends CustomPainter {
  SuspendedLampshadePainter({
    required this.lampOn,
    required this.sway,
    required this.flicker,
    this.glowColor = const Color(0xFFF59E0B),
    this.drawShade = true,
  });

  final bool lampOn;
  final double sway;
  final double flicker;
  final Color glowColor;
  final bool drawShade;

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width * 0.5;
    final shadeW = math.min(110.0, size.width * 0.85);
    final shadeH = 22.0;
    final shadeTop = 10.0;

    canvas.save();
    canvas.translate(cx, 0);
    canvas.rotate(sway * 0.55);
    canvas.translate(-cx, 0);

    // Thin ceiling wire
    canvas.drawLine(
      Offset(cx, 0),
      Offset(cx, shadeTop),
      Paint()
        ..color = const Color(0xFFA1A1AA).withValues(alpha: 0.8)
        ..strokeWidth = 1.1
        ..strokeCap = StrokeCap.round,
    );

    if (drawShade) {
      final topW = shadeW * 0.28;
      final path = Path()
        ..moveTo(cx - topW * 0.5, shadeTop)
        ..lineTo(cx + topW * 0.5, shadeTop)
        ..lineTo(cx + shadeW * 0.5, shadeTop + shadeH)
        ..quadraticBezierTo(
          cx,
          shadeTop + shadeH + 4,
          cx - shadeW * 0.5,
          shadeTop + shadeH,
        )
        ..close();

      canvas.drawPath(path, Paint()..color = const Color(0xFF1C1C22));
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.0
          ..color = const Color(0xFF3F3F46),
      );

      if (lampOn) {
        canvas.drawLine(
          Offset(cx - shadeW * 0.42, shadeTop + shadeH - 1),
          Offset(cx + shadeW * 0.42, shadeTop + shadeH - 1),
          Paint()
            ..color = glowColor.withValues(alpha: 0.8 * flicker)
            ..strokeWidth = 1.6
            ..strokeCap = StrokeCap.round
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.5),
        );
      }
    }

    // Soft warm cone (always when lamp on — even without shade body)
    if (lampOn) {
      final coneTop = drawShade ? shadeTop + shadeH : shadeTop + 6;
      final cone = Path()
        ..moveTo(cx - 8, coneTop)
        ..lineTo(cx + 8, coneTop)
        ..lineTo(cx + shadeW * 0.7, size.height)
        ..lineTo(cx - shadeW * 0.7, size.height)
        ..close();
      canvas.drawPath(
        cone,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              glowColor.withValues(alpha: 0.18 * flicker),
              glowColor.withValues(alpha: 0.0),
            ],
          ).createShader(
            Rect.fromLTRB(cx - shadeW, coneTop, cx + shadeW, size.height),
          ),
      );
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant SuspendedLampshadePainter old) =>
      old.lampOn != lampOn ||
      old.sway != sway ||
      old.flicker != flicker ||
      old.glowColor != glowColor ||
      old.drawShade != drawShade;
}
