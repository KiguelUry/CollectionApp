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
    this.diceTray = true,
    this.showLampshade = true,
    this.hangingPlant = true,
  });

  bool warmMug;
  bool diceTray;
  bool showLampshade;
  bool hangingPlant;

  static const prefsKey = 'bg_room_decor_v1';

  RoomDecorSettings copyWith({
    bool? warmMug,
    bool? diceTray,
    bool? showLampshade,
    bool? hangingPlant,
  }) =>
      RoomDecorSettings(
        warmMug: warmMug ?? this.warmMug,
        diceTray: diceTray ?? this.diceTray,
        showLampshade: showLampshade ?? this.showLampshade,
        hangingPlant: hangingPlant ?? this.hangingPlant,
      );

  Map<String, dynamic> toJson() => {
        'warmMug': warmMug,
        'diceTray': diceTray,
        'showLampshade': showLampshade,
        'hangingPlant': hangingPlant,
      };

  factory RoomDecorSettings.fromJson(Map<String, dynamic> j) {
    final mug = j['warmMug'] as bool? ?? j['mugCoaster'] as bool? ?? true;
    return RoomDecorSettings(
      warmMug: mug,
      diceTray: j['diceTray'] as bool? ?? true,
      showLampshade: j['showLampshade'] as bool? ?? true,
      hangingPlant: j['hangingPlant'] as bool? ?? true,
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

/// Tasse ancrée sur le tapis (coin haut-droit) — taille lisible + vapeur.
class TableCornerDecorPainter extends CustomPainter {
  TableCornerDecorPainter({
    required this.showMug,
    required this.steamTime,
    required this.mugPuff,
    required this.mugLift,
    required this.mugEmpty,
    this.compact = false,
  });

  final bool showMug;
  final double steamTime;
  final double mugPuff;
  final double mugLift;
  final bool mugEmpty;
  final bool compact;

  @override
  void paint(Canvas canvas, Size size) {
    if (!showMug) return;
    final felt = Rect.fromLTRB(
      size.width * 0.13,
      22,
      size.width * 0.87,
      size.height * 0.55,
    );
    _paintMug(canvas, felt);
  }

  void _paintMug(Canvas canvas, Rect felt) {
    final s = (compact ? 1.55 : 1.85);
    final lift = mugLift * 14 * s;
    final c = Offset(
      felt.right - 42 * s,
      felt.top + 46 * s - lift,
    );

    // Ombre (s'étire légèrement quand on soulève).
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(c.dx + 2, c.dy + 22 * s + lift * 0.35),
        width: (48 - mugLift * 8) * s,
        height: (16 - mugLift * 4) * s,
      ),
      Paint()..color = Colors.black.withValues(alpha: 0.28 - mugLift * 0.1),
    );
    // Sous-verre liège.
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(c.dx, c.dy + 20 * s + lift * 0.2),
        width: 52 * s,
        height: 18 * s,
      ),
      Paint()..color = const Color(0xFFC4A574),
    );
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(c.dx, c.dy + 20 * s + lift * 0.2),
        width: 42 * s,
        height: 13 * s,
      ),
      Paint()..color = const Color(0xFFA67C52),
    );

    // Corps.
    final body = RRect.fromRectAndRadius(
      Rect.fromCenter(center: c, width: 36 * s, height: 40 * s),
      Radius.circular(8 * s),
    );
    canvas.drawRRect(body, Paint()..color = const Color(0xFF3D2E28));
    canvas.drawRRect(
      body.deflate(2.2 * s),
      Paint()..color = const Color(0xFF2A1F1B),
    );
    canvas.drawRRect(
      body,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6 * s
        ..color = const Color(0xFF5C4A42),
    );

    // Intérieur / café ou vide.
    final rim = Rect.fromCenter(
      center: c.translate(0, -10 * s),
      width: 26 * s,
      height: 12 * s,
    );
    canvas.drawOval(rim, Paint()..color = const Color(0xFF1A1210));
    if (!mugEmpty) {
      canvas.drawOval(
        Rect.fromCenter(
          center: c.translate(0, -9 * s),
          width: 22 * s,
          height: 9 * s,
        ),
        Paint()..color = const Color(0xFF6B3A1A),
      );
      canvas.drawOval(
        Rect.fromCenter(
          center: c.translate(-3 * s, -10 * s),
          width: 9 * s,
          height: 3.5 * s,
        ),
        Paint()..color = const Color(0xFFA0673A).withValues(alpha: 0.55),
      );
    }

    // Anse.
    canvas.drawArc(
      Rect.fromCenter(center: c.translate(22 * s, 0), width: 18 * s, height: 22 * s),
      -math.pi / 2,
      math.pi,
      false,
      Paint()
        ..color = const Color(0xFF3D2E28)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4.2 * s
        ..strokeCap = StrokeCap.round,
    );

    // Vapeur animée (uniquement si remplie).
    if (!mugEmpty) {
      final steamA =
          0.28 + 0.16 * math.sin(steamTime * 2.4) + mugPuff * 0.45;
      final steam = Paint()
        ..color = Colors.white.withValues(alpha: steamA.clamp(0.0, 0.72))
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8 * s
        ..strokeCap = StrokeCap.round;
      for (var i = 0; i < 3; i++) {
        final phase = steamTime * (1.8 + i * 0.35) + i * 1.1;
        final path = Path()
          ..moveTo(c.dx - 6 * s + i * 7 * s, c.dy - 22 * s)
          ..cubicTo(
            c.dx - 10 * s + i * 9 * s + math.sin(phase) * 4 * s,
            c.dy - 36 * s - mugPuff * 12 - lift * 0.3,
            c.dx + 2 * s + i * 5 * s - math.sin(phase) * 3 * s,
            c.dy - 50 * s - mugPuff * 16 - lift * 0.4,
            c.dx - 2 * s + i * 6 * s,
            c.dy - 64 * s - mugPuff * 22 - lift * 0.5,
          );
        canvas.drawPath(path, steam);
      }
    }
  }

  @override
  bool shouldRepaint(covariant TableCornerDecorPainter old) =>
      old.showMug != showMug ||
      old.steamTime != steamTime ||
      old.mugPuff != mugPuff ||
      old.mugLift != mugLift ||
      old.mugEmpty != mugEmpty ||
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

/// Plante carnivore suspendue au plafond (balancement + mâchoire).
class HangingCarnivorousPlantPainter extends CustomPainter {
  HangingCarnivorousPlantPainter({
    required this.sway,
    required this.bite,
  });

  final double sway;
  final double bite;

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width * 0.5;
    final top = 2.0;
    final swing = math.sin(sway * 1.4) * 0.12;
    canvas.save();
    canvas.translate(cx, top);
    canvas.rotate(swing);

    // Fil
    canvas.drawLine(
      Offset.zero,
      Offset(0, 18),
      Paint()
        ..color = const Color(0xFF8B7355)
        ..strokeWidth = 1.6
        ..strokeCap = StrokeCap.round,
    );

    // Pot / base
    final pot = RRect.fromRectAndRadius(
      const Rect.fromLTWH(-10, 16, 20, 10),
      const Radius.circular(2),
    );
    canvas.drawRRect(pot, Paint()..color = const Color(0xFF5C4033));

    // Tige
    canvas.drawLine(
      const Offset(0, 26),
      const Offset(0, 38),
      Paint()
        ..color = const Color(0xFF2F6B3A)
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round,
    );

    // Mâchoires (s'ouvrent / se ferment avec bite)
    final open = 0.55 + bite * 0.7;
    final jawPaint = Paint()..color = const Color(0xFF3FA34D);
    final mouthPaint = Paint()..color = const Color(0xFF8B1E1E);

    void jaw(bool upper) {
      final y = upper ? 38.0 : 52.0;
      final sign = upper ? -1.0 : 1.0;
      final path = Path()
        ..moveTo(-14, y)
        ..quadraticBezierTo(0, y + sign * 10 * open, 14, y)
        ..quadraticBezierTo(0, y + sign * 4, -14, y)
        ..close();
      canvas.drawPath(path, jawPaint);
      // Dents
      for (var i = -2; i <= 2; i++) {
        final tx = i * 5.0;
        canvas.drawPath(
          Path()
            ..moveTo(tx - 2, y)
            ..lineTo(tx, y + sign * 5 * open)
            ..lineTo(tx + 2, y),
          Paint()..color = const Color(0xFFE8E0D0),
        );
      }
      if (!upper) {
        canvas.drawOval(
          Rect.fromCenter(
            center: Offset(0, y - 2 * open),
            width: 10,
            height: 5 * open,
          ),
          mouthPaint,
        );
      }
    }

    jaw(true);
    jaw(false);

    // Œil
    canvas.drawCircle(
      Offset(-6, 44 - bite * 2),
      2.2,
      Paint()..color = const Color(0xFFF5F5F4),
    );
    canvas.drawCircle(
      Offset(-6, 44 - bite * 2),
      1.1,
      Paint()..color = const Color(0xFF111111),
    );

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant HangingCarnivorousPlantPainter old) =>
      old.sway != sway || old.bite != bite;
}
