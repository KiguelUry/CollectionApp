import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Petite Dionée en pot sur la corniche supérieure de la ludothèque.
/// Hitbox limitée au pot/tête — ne bloque pas les cases en dessous.
class BoardgameLedgePlant extends StatefulWidget {
  const BoardgameLedgePlant({
    super.key,
    required this.ledgeWidth,
    this.height = 64,
    this.plantWidth = 52,
    this.soundEnabled = true,
    this.onChomp,
    /// Si false : widget libre (à placer sur le bord de table). Sinon Positioned sur corniche.
    this.usePositioned = true,
    this.prefsKey = prefsKeyDefault,
    this.slideMin = 0,
    this.slideMax = 1,
    this.contactShadow = false,
  });

  final double ledgeWidth;
  final double height;
  final double plantWidth;
  final bool soundEnabled;
  final VoidCallback? onChomp;
  final bool usePositioned;
  final String prefsKey;
  /// Bornes relatives du glissement (0 = gauche, 1 = droite de la corniche).
  final double slideMin;
  final double slideMax;
  final bool contactShadow;

  static const prefsKeyDefault = 'bg_plant_ledge_x_v1';
  static const prefsKeyTable = 'bg_plant_table_x_v1';

  @override
  State<BoardgameLedgePlant> createState() => _BoardgameLedgePlantState();
}

class _BoardgameLedgePlantState extends State<BoardgameLedgePlant>
    with SingleTickerProviderStateMixin {
  /// Position relative sur la corniche (0 = gauche, 1 = droite).
  double _x = 0.78;
  bool _dragging = false;
  double _dragWiggle = 0;

  late final AnimationController _seqCtrl;
  Timer? _idleTimer;
  final _rng = math.Random();

  int _phase = 0;
  Offset _flyPos = Offset.zero;
  double _eyeLookX = 0;
  double _eyeLookY = 0;
  double _jaw = 0.15;
  double _stemStretch = 0;
  double _chew = 0;
  double _tongue = 0;
  bool _happy = false;
  bool _flyVisible = false;

  @override
  void initState() {
    super.initState();
    _seqCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 3500),
    )..addListener(_onSeqTick);
    _loadX();
    _scheduleIdleFly();
  }

  Future<void> _loadX() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final v = prefs.getDouble(widget.prefsKey);
      if (v != null && mounted) {
        setState(() => _x = v.clamp(widget.slideMin, widget.slideMax));
      }
    } catch (_) {}
  }

  Future<void> _saveX() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setDouble(widget.prefsKey, _x);
    } catch (_) {}
  }

  void _scheduleIdleFly() {
    _idleTimer?.cancel();
    final secs = 20 + _rng.nextInt(16); // 20–35 s
    _idleTimer = Timer(Duration(seconds: secs), () {
      if (!mounted || _seqCtrl.isAnimating || _dragging) {
        _scheduleIdleFly();
        return;
      }
      _startFlySequence();
    });
  }

  void _startFlySequence() {
    if (_seqCtrl.isAnimating) return;
    setState(() {
      _phase = 1;
      _flyVisible = true;
      _happy = false;
      _tongue = 0;
      _chew = 0;
      _stemStretch = 0;
      _jaw = 0.35;
      _flyPos = const Offset(-28, 8);
    });
    _seqCtrl.forward(from: 0).whenComplete(() {
      if (!mounted) return;
      setState(() {
        _phase = 0;
        _flyVisible = false;
        _happy = false;
        _tongue = 0;
        _chew = 0;
        _stemStretch = 0;
        _jaw = 0.15;
        _eyeLookX = 0;
        _eyeLookY = 0;
      });
      _scheduleIdleFly();
    });
  }

  void _onSeqTick() {
    final t = _seqCtrl.value;
    setState(() {
      if (t < 0.45) {
        _phase = 1;
        final p = t / 0.45;
        final plant = Offset(widget.plantWidth * 0.5, widget.height * 0.42);
        final start = Offset(-18, 6 + math.sin(p * math.pi) * 10);
        _flyPos = Offset.lerp(start, plant, Curves.easeInOut.transform(p))!;
        _eyeLookX = ((_flyPos.dx - plant.dx) / 24).clamp(-1.0, 1.0);
        _eyeLookY = ((_flyPos.dy - plant.dy) / 24).clamp(-1.0, 1.0);
        _jaw = 0.4 + 0.1 * math.sin(p * math.pi * 2);
        _flyVisible = true;
      } else if (t < 0.55) {
        _phase = 2;
        final p = (t - 0.45) / 0.1;
        _stemStretch = Curves.easeOut.transform(p) * 10;
        _jaw = 0.55 + p * 0.25;
        _flyVisible = true;
        _flyPos = Offset(widget.plantWidth * 0.5, widget.height * 0.38);
      } else if (t < 0.62) {
        if (_phase != 3) {
          _phase = 3;
          if (widget.soundEnabled) {
            HapticFeedback.lightImpact();
            widget.onChomp?.call();
          }
        }
        final p = (t - 0.55) / 0.07;
        _jaw = 0.85 * (1 - p);
        _stemStretch = 10 * (1 - p);
        _flyVisible = p < 0.5;
      } else if (t < 0.82) {
        _phase = 4;
        final p = (t - 0.62) / 0.2;
        _chew = math.sin(p * math.pi * 5) * 0.35;
        _jaw = 0.12 + _chew.abs() * 0.2;
        _flyVisible = false;
        _stemStretch = 0;
      } else {
        _phase = 5;
        final p = (t - 0.82) / 0.18;
        _happy = true;
        _chew = 0;
        _jaw = 0.08;
        _tongue = math.sin(p * math.pi) * (1 - (p - 0.5).abs() * 0.4);
        _eyeLookX = 0;
        _eyeLookY = -0.2;
        _flyVisible = false;
      }
    });
  }

  @override
  void dispose() {
    _idleTimer?.cancel();
    _seqCtrl.dispose();
    super.dispose();
  }

  double get _maxLeft =>
      math.max(0.0, widget.ledgeWidth - widget.plantWidth);

  @override
  Widget build(BuildContext context) {
    final left = _x * _maxLeft;
    final wiggle = _dragging
        ? math.sin(_dragWiggle) * 0.12
        : (_seqCtrl.isAnimating && _phase >= 2
            ? math.sin(_seqCtrl.value * 40) * 0.04
            : 0.0);

    final plant = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        // Tap = gober une mouche (même séquence que le timer / double-tap).
        if (_seqCtrl.isAnimating) return;
        HapticFeedback.selectionClick();
        _idleTimer?.cancel();
        _startFlySequence();
      },
      onDoubleTap: () {
        if (_seqCtrl.isAnimating) return;
        HapticFeedback.selectionClick();
        _idleTimer?.cancel();
        _startFlySequence();
      },
      onLongPressStart: (_) {
        HapticFeedback.mediumImpact();
        setState(() {
          _dragging = true;
          _dragWiggle = 0;
        });
      },
      onLongPressMoveUpdate: (d) {
        final dx = d.offsetFromOrigin.dx;
        setState(() {
          _x = ((left + dx) / math.max(_maxLeft, 1.0))
              .clamp(widget.slideMin, widget.slideMax);
          _dragWiggle += 0.35;
          _jaw = 0.2 + 0.15 * math.sin(_dragWiggle);
        });
      },
      onLongPressEnd: (_) {
        setState(() {
          _dragging = false;
          _jaw = 0.15;
        });
        _saveX();
      },
      child: AnimatedBuilder(
        animation: _seqCtrl,
        builder: (context, _) => CustomPaint(
          size: Size(widget.plantWidth, widget.height),
          painter: VenusFlytrapPainter(
            sway: wiggle,
            jawOpen: _jaw,
            stemStretch: _stemStretch,
            chew: _chew,
            tongue: _tongue,
            happy: _happy,
            eyeLookX: _eyeLookX,
            eyeLookY: _eyeLookY,
            flyVisible: _flyVisible,
            flyPos: _flyPos,
            flyWing: _seqCtrl.isAnimating
                ? math.sin(_seqCtrl.value * 80) * 0.5 + 0.5
                : 0,
          ),
        ),
      ),
    );

    if (!widget.usePositioned) {
      return SizedBox(
        width: widget.ledgeWidth,
        height: widget.height,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            if (widget.contactShadow)
              Positioned(
                left: left + widget.plantWidth * 0.18,
                bottom: 1,
                width: widget.plantWidth * 0.64,
                height: 7,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(999),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.42),
                        blurRadius: 5,
                        spreadRadius: 0.4,
                      ),
                    ],
                  ),
                ),
              ),
            Positioned(left: left, top: 0, child: plant),
          ],
        ),
      );
    }

    // Pot posé sur la corniche bois (légèrement au-dessus de la 1ʳᵉ rangée).
    return Positioned(
      top: -8,
      left: left,
      width: widget.plantWidth,
      height: widget.height,
      child: plant,
    );
  }
}

/// Dionée expressive en pot terre cuite + mouche optionnelle.
class VenusFlytrapPainter extends CustomPainter {
  VenusFlytrapPainter({
    required this.sway,
    required this.jawOpen,
    required this.stemStretch,
    required this.chew,
    required this.tongue,
    required this.happy,
    required this.eyeLookX,
    required this.eyeLookY,
    required this.flyVisible,
    required this.flyPos,
    required this.flyWing,
  });

  final double sway;
  final double jawOpen;
  final double stemStretch;
  final double chew;
  final double tongue;
  final bool happy;
  final double eyeLookX;
  final double eyeLookY;
  final bool flyVisible;
  final Offset flyPos;
  final double flyWing;

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width * 0.5;
    final potTop = size.height * 0.58;

    if (flyVisible) _paintFly(canvas, flyPos);

    canvas.save();
    canvas.translate(cx, potTop);
    canvas.rotate(sway);

    // Pot terre cuite arrondi avec rebord.
    final potW = size.width * 0.78;
    final potH = size.height * 0.36;
    final potBody = Path()
      ..moveTo(-potW * 0.38, 4)
      ..lineTo(potW * 0.38, 4)
      ..lineTo(potW * 0.30, potH)
      ..quadraticBezierTo(0, potH + 3, -potW * 0.30, potH)
      ..close();
    canvas.drawPath(potBody, Paint()..color = const Color(0xFFC47A4A));
    canvas.drawPath(
      potBody,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = const Color(0xFF8B4E2F),
    );
    // Rebord.
    final rim = RRect.fromRectAndRadius(
      Rect.fromCenter(center: const Offset(0, 3), width: potW * 0.86, height: 7),
      const Radius.circular(3),
    );
    canvas.drawRRect(rim, Paint()..color = const Color(0xFFD49264));
    canvas.drawRRect(
      rim,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = const Color(0xFF8B4E2F),
    );
    // Terre.
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(0, 5), width: potW * 0.55, height: 5),
      Paint()..color = const Color(0xFF3E2A1F),
    );

    // Tige souple + stretch.
    final headY = -22.0 - stemStretch + chew * 3;
    final stemPaint = Paint()
      ..color = const Color(0xFF3FA34D)
      ..strokeWidth = 3.2
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    canvas.drawLine(const Offset(0, 4), Offset(0, headY + 10), stemPaint);

    // Feuilles latérales.
    final leafPaint = Paint()..color = const Color(0xFF2F8A3C);
    canvas.drawPath(
      Path()
        ..moveTo(-2, -6)
        ..quadraticBezierTo(-14, -12, -16, -4)
        ..quadraticBezierTo(-8, -2, -2, -6),
      leafPaint,
    );
    canvas.drawPath(
      Path()
        ..moveTo(2, -8)
        ..quadraticBezierTo(13, -14, 15, -5)
        ..quadraticBezierTo(8, -3, 2, -8),
      leafPaint,
    );

    // Tête (mâchoires).
    final open = 4.0 + jawOpen * 10;
    final headScale = 1.0 + chew * 0.12;
    canvas.save();
    canvas.translate(0, headY);
    canvas.scale(headScale);

    final upper = Path()
      ..moveTo(-13, 0)
      ..quadraticBezierTo(0, -open - 2, 13, 0)
      ..quadraticBezierTo(0, -2, -13, 0)
      ..close();
    final lower = Path()
      ..moveTo(-13, 2)
      ..quadraticBezierTo(0, open + 4, 13, 2)
      ..quadraticBezierTo(0, 4, -13, 2)
      ..close();

    final green = Paint()..color = const Color(0xFF4CAF50);
    final lip = Paint()..color = const Color(0xFFE05A45);
    canvas.drawPath(upper, green);
    canvas.drawPath(lower, green);
    // Lèvres corail.
    canvas.drawPath(
      upper,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2
        ..color = const Color(0xFFE05A45),
    );
    canvas.drawPath(
      lower,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2
        ..color = lip.color,
    );

    // Dents blanches arrondies.
    final tooth = Paint()..color = const Color(0xFFF5F0E6);
    for (var i = -2; i <= 2; i++) {
      final tx = i * 4.5;
      canvas.drawOval(
        Rect.fromCenter(center: Offset(tx, -1.5), width: 2.4, height: 3.2),
        tooth,
      );
      canvas.drawOval(
        Rect.fromCenter(center: Offset(tx, 3.5), width: 2.4, height: 3.0),
        tooth,
      );
    }

    // Bouche intérieure.
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(0, 1),
        width: 10,
        height: open * 0.7,
      ),
      Paint()..color = const Color(0xFF7A1F1F),
    );

    // Langue (après chomp).
    if (tongue > 0.05) {
      final tonguePath = Path()
        ..moveTo(0, 2)
        ..quadraticBezierTo(8 * tongue, 6 + 4 * tongue, 2 * tongue, 10 * tongue);
      canvas.drawPath(
        tonguePath,
        Paint()
          ..color = const Color(0xFFFF8FA3)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.4
          ..strokeCap = StrokeCap.round,
      );
    }

    // Yeux.
    void eye(double ex) {
      final ey = -open * 0.35 - 2;
      if (happy) {
        // Sourire ^ ^
        canvas.drawArc(
          Rect.fromCenter(center: Offset(ex, ey), width: 5, height: 4),
          math.pi * 1.15,
          math.pi * 0.7,
          false,
          Paint()
            ..color = const Color(0xFF1A1A1F)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.4
            ..strokeCap = StrokeCap.round,
        );
      } else {
        canvas.drawCircle(
          Offset(ex, ey),
          2.4,
          Paint()..color = const Color(0xFFF8F8F7),
        );
        canvas.drawCircle(
          Offset(ex + eyeLookX * 1.1, ey + eyeLookY * 1.1),
          1.15,
          Paint()..color = const Color(0xFF111111),
        );
      }
    }

    eye(-5.5);
    eye(5.5);

    canvas.restore(); // head
    canvas.restore(); // pot pivot
  }

  void _paintFly(Canvas canvas, Offset c) {
    final wingA = 0.35 + flyWing * 0.55;
    final wingPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.55)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    canvas.drawOval(
      Rect.fromCenter(
        center: c.translate(-3, -1),
        width: 7,
        height: 3.5 * wingA,
      ),
      wingPaint,
    );
    canvas.drawOval(
      Rect.fromCenter(
        center: c.translate(3, -1),
        width: 7,
        height: 3.5 * wingA,
      ),
      wingPaint,
    );
    canvas.drawOval(
      Rect.fromCenter(center: c, width: 5.5, height: 3.2),
      Paint()..color = const Color(0xFF2A2A2E),
    );
    canvas.drawCircle(
      c.translate(-2.2, 0),
      1.3,
      Paint()..color = const Color(0xFF1A1A1F),
    );
  }

  @override
  bool shouldRepaint(covariant VenusFlytrapPainter old) =>
      old.sway != sway ||
      old.jawOpen != jawOpen ||
      old.stemStretch != stemStretch ||
      old.chew != chew ||
      old.tongue != tongue ||
      old.happy != happy ||
      old.eyeLookX != eyeLookX ||
      old.eyeLookY != eyeLookY ||
      old.flyVisible != flyVisible ||
      old.flyPos != flyPos ||
      old.flyWing != flyWing;
}
