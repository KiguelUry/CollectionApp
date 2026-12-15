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
    this.warmMug = true,
    this.amberCandle = true,
    this.diceTray = true,
    this.showLampshade = true,
  });

  bool warmMug;
  bool amberCandle;
  bool diceTray;
  bool showLampshade;

  static const prefsKey = 'bg_room_decor_v1';

  RoomDecorSettings copyWith({
    bool? warmMug,
    bool? amberCandle,
    bool? diceTray,
    bool? showLampshade,
  }) =>
      RoomDecorSettings(
        warmMug: warmMug ?? this.warmMug,
        amberCandle: amberCandle ?? this.amberCandle,
        diceTray: diceTray ?? this.diceTray,
        showLampshade: showLampshade ?? this.showLampshade,
      );

  Map<String, dynamic> toJson() => {
        'warmMug': warmMug,
        'amberCandle': amberCandle,
        'diceTray': diceTray,
        'showLampshade': showLampshade,
      };

  factory RoomDecorSettings.fromJson(Map<String, dynamic> j) {
    final mug = j['warmMug'] as bool? ?? j['mugCoaster'] as bool? ?? true;
    final candle =
        j['amberCandle'] as bool? ?? j['vintageLantern'] as bool? ?? true;
    return RoomDecorSettings(
      warmMug: mug,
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

/// Tasse + bougie ancrées sur le tapis (coordonnées du plateau uniquement).
class TableCornerDecorPainter extends CustomPainter {
  TableCornerDecorPainter({
    required this.showMug,
    required this.showCandle,
    required this.lampOn,
    required this.tavern,
    required this.steamTime,
    required this.mugPuff,
    this.compact = false,
  });

  final bool showMug;
  final bool showCandle;
  final bool lampOn;
  final bool tavern;
  final double steamTime;
  final double mugPuff;
  final bool compact;

  @override
  void paint(Canvas canvas, Size size) {
    // Intérieur du tapis (hors bordure bois ~11% / 14px).
    final felt = Rect.fromLTRB(
      size.width * 0.13,
      22,
      size.width * 0.87,
      size.height * 0.42,
    );
    if (showCandle) _paintCandle(canvas, felt);
    if (showMug) _paintMug(canvas, felt);
  }

  void _paintMug(Canvas canvas, Rect felt) {
    final s = compact ? 0.88 : 1.0;
    final c = Offset(felt.right - 28 * s, felt.top + 28 * s);

    // Ombre douce sur le tapis.
    canvas.drawOval(
      Rect.fromCenter(center: c.translate(1, 16 * s), width: 36 * s, height: 12 * s),
      Paint()..color = Colors.black.withValues(alpha: 0.22),
    );
    // Sous-verre liège.
    canvas.drawOval(
      Rect.fromCenter(center: c.translate(0, 14 * s), width: 34 * s, height: 12 * s),
      Paint()..color = const Color(0xFFB8956A),
    );
    canvas.drawOval(
      Rect.fromCenter(center: c.translate(0, 14 * s), width: 28 * s, height: 9 * s),
      Paint()..color = const Color(0xFF9A7349),
    );
    // Corps céramique.
    final body = RRect.fromRectAndRadius(
      Rect.fromCenter(center: c, width: 22 * s, height: 24 * s),
      Radius.circular(5 * s),
    );
    canvas.drawRRect(body, Paint()..color = const Color(0xFF2A221E));
    canvas.drawRRect(
      body,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2 * s
        ..color = const Color(0xFF4A3A32),
    );
    // Café.
    canvas.drawOval(
      Rect.fromCenter(center: c.translate(0, -5 * s), width: 15 * s, height: 7 * s),
      Paint()..color = const Color(0xFF5C2E12),
    );
    canvas.drawOval(
      Rect.fromCenter(center: c.translate(-2 * s, -6 * s), width: 6 * s, height: 2.5 * s),
      Paint()..color = const Color(0xFF8B5A2B).withValues(alpha: 0.55),
    );
    // Anse.
    canvas.drawArc(
      Rect.fromCenter(center: c.translate(14 * s, 0), width: 12 * s, height: 14 * s),
      -math.pi / 2,
      math.pi,
      false,
      Paint()
        ..color = const Color(0xFF2A221E)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.6 * s
        ..strokeCap = StrokeCap.round,
    );
    // Vapeur.
    final steamA = 0.25 + 0.12 * math.sin(steamTime * 2.2) + mugPuff * 0.4;
    final steam = Paint()
      ..color = Colors.white.withValues(alpha: steamA.clamp(0.0, 0.65))
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.35 * s
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < 2; i++) {
      final path = Path()
        ..moveTo(c.dx - 4 * s + i * 7 * s, c.dy - 14 * s)
        ..cubicTo(
          c.dx - 7 * s + i * 9 * s,
          c.dy - 24 * s - mugPuff * 10,
          c.dx + 2 * s + i * 4 * s,
          c.dy - 32 * s - mugPuff * 14,
          c.dx - 1 * s + i * 5 * s,
          c.dy - 42 * s - mugPuff * 18,
        );
      canvas.drawPath(path, steam);
    }
  }

  void _paintCandle(Canvas canvas, Rect felt) {
    final s = compact ? 0.88 : 1.0;
    final base = Offset(felt.left + 24 * s, felt.top + 30 * s);

    canvas.drawOval(
      Rect.fromCenter(center: base.translate(0, 12 * s), width: 28 * s, height: 10 * s),
      Paint()..color = Colors.black.withValues(alpha: 0.2),
    );
    // Socle sombre.
    canvas.drawOval(
      Rect.fromCenter(center: base.translate(0, 10 * s), width: 26 * s, height: 9 * s),
      Paint()..color = const Color(0xFF1C1410),
    );
    // Photophore / cire.
    final jar = RRect.fromRectAndRadius(
      Rect.fromCenter(center: base, width: 18 * s, height: 22 * s),
      Radius.circular(4 * s),
    );
    canvas.drawRRect(
      jar,
      Paint()..color = const Color(0xFFF5E6C8).withValues(alpha: 0.92),
    );
    canvas.drawRRect(
      jar,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2 * s
        ..color = const Color(0xFFD97706).withValues(alpha: 0.65),
    );
    if (lampOn) {
      final flicker =
          0.75 + 0.25 * math.sin(steamTime * (tavern ? 10.5 : 3.6));
      canvas.drawCircle(
        base,
        16 * s,
        Paint()..color = const Color(0xFFF59E0B).withValues(alpha: 0.14 * flicker),
      );
      final flame = Path()
        ..moveTo(base.dx, base.dy - 16 * s * flicker)
        ..quadraticBezierTo(
          base.dx + 4 * s,
          base.dy - 6 * s,
          base.dx,
          base.dy - 1 * s,
        )
        ..quadraticBezierTo(
          base.dx - 4 * s,
          base.dy - 6 * s,
          base.dx,
          base.dy - 16 * s * flicker,
        );
      canvas.drawPath(
        flame,
        Paint()..color = const Color(0xFFFBBF24).withValues(alpha: 0.95 * flicker),
      );
      canvas.drawCircle(
        Offset(base.dx, base.dy - 5 * s),
        2 * s,
        Paint()..color = const Color(0xFFFFF7ED).withValues(alpha: flicker),
      );
    } else {
      // Mèche éteinte.
      canvas.drawLine(
        Offset(base.dx, base.dy - 2 * s),
        Offset(base.dx, base.dy - 8 * s),
        Paint()
          ..color = const Color(0xFF44403C)
          ..strokeWidth = 1.2 * s
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  @override
  bool shouldRepaint(covariant TableCornerDecorPainter old) =>
      old.showMug != showMug ||
      old.showCandle != showCandle ||
      old.lampOn != lampOn ||
      old.tavern != tavern ||
      old.steamTime != steamTime ||
      old.mugPuff != mugPuff ||
      old.compact != compact;
}

/// Conservé pour compat (no-op hors table — décos sur [TableCornerDecorPainter]).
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
  void paint(Canvas canvas, Size size) {}

  @override
  bool shouldRepaint(covariant RoomDecorPainter old) => false;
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
