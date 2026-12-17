import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Petit sablier bois & verre posé sur la table.
/// Tap : lance 60 s / stop. Idle prolongé → se casse (sable répandu)
/// jusqu’au prochain tap qui le répare et relance.
class BoardgameTableHourglass extends StatefulWidget {
  const BoardgameTableHourglass({
    super.key,
    this.size = 44,
    this.soundEnabled = true,
    this.enableBreak = true,
    this.onDing,
  });

  final double size;
  final bool soundEnabled;
  final bool enableBreak;
  final VoidCallback? onDing;

  @override
  State<BoardgameTableHourglass> createState() =>
      _BoardgameTableHourglassState();
}

class _BoardgameTableHourglassState extends State<BoardgameTableHourglass>
    with TickerProviderStateMixin {
  static const _durationSecs = 60;

  late final AnimationController _flipCtrl;
  late final AnimationController _sandCtrl;
  Timer? _breakTimer;
  final _rng = math.Random();

  bool _running = false;
  bool _flipped = false;
  bool _broken = false;
  double _spill = 0;

  @override
  void initState() {
    super.initState();
    _flipCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 420),
    );
    _sandCtrl = AnimationController(
      vsync: this,
      duration: const Duration(seconds: _durationSecs),
    )..addStatusListener((s) {
        if (s == AnimationStatus.completed && mounted) {
          setState(() => _running = false);
          if (widget.soundEnabled) {
            HapticFeedback.mediumImpact();
            widget.onDing?.call();
          }
          _scheduleBreak();
        }
      });
    _scheduleBreak();
  }

  @override
  void dispose() {
    _breakTimer?.cancel();
    _flipCtrl.dispose();
    _sandCtrl.dispose();
    super.dispose();
  }

  void _scheduleBreak() {
    _breakTimer?.cancel();
    if (!widget.enableBreak || _broken || _running) return;
    final secs = 35 + _rng.nextInt(41);
    _breakTimer = Timer(Duration(seconds: secs), () {
      if (!mounted || _running || _broken) return;
      HapticFeedback.lightImpact();
      setState(() {
        _broken = true;
        _spill = 0.15;
      });
      Future.doWhile(() async {
        await Future<void>.delayed(const Duration(milliseconds: 80));
        if (!mounted || !_broken) return false;
        setState(() => _spill = (_spill + 0.04).clamp(0.0, 1.0));
        return _spill < 0.92;
      });
    });
  }

  void _toggle() {
    HapticFeedback.selectionClick();
    _breakTimer?.cancel();

    if (_broken) {
      setState(() {
        _broken = false;
        _spill = 0;
        _running = true;
        _flipped = !_flipped;
      });
      _flipCtrl.forward(from: 0);
      _sandCtrl.forward(from: 0);
      return;
    }

    if (_running) {
      _sandCtrl.stop();
      setState(() {
        _running = false;
        _sandCtrl.value = 0;
      });
      _scheduleBreak();
      return;
    }

    setState(() {
      _running = true;
      _flipped = !_flipped;
    });
    _flipCtrl.forward(from: 0);
    _sandCtrl.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    final remaining =
        (_durationSecs * (1.0 - _sandCtrl.value)).ceil().clamp(0, _durationSecs);

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _toggle,
      child: SizedBox(
        width: widget.size + 20,
        height: widget.size + (_running ? 18 : 8) + (_broken ? 12 : 0),
        child: AnimatedBuilder(
          animation: Listenable.merge([_flipCtrl, _sandCtrl]),
          builder: (context, _) {
            final flipT = Curves.easeInOutCubic.transform(_flipCtrl.value);
            final double angle = (_flipped ? math.pi : 0.0) +
                (_flipCtrl.isAnimating
                    ? (_flipped ? -1.0 : 1.0) * (1 - flipT) * math.pi
                    : 0.0);
            // value 0 → plein en haut ; value 1 → tout en bas.
            final top = _broken ? 0.0 : (1.0 - _sandCtrl.value);
            final bottom = _broken ? 0.05 : _sandCtrl.value;

            return Stack(
              alignment: Alignment.topCenter,
              clipBehavior: Clip.none,
              children: [
                if (_broken || _spill > 0)
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    height: 16,
                    child: CustomPaint(
                      painter: _SandSpillPainter(amount: _spill),
                    ),
                  ),
                Transform.rotate(
                  angle: _broken ? 0.55 + _spill * 0.25 : angle,
                  child: CustomPaint(
                    size: Size(widget.size, widget.size),
                    painter: HourglassPainter(
                      sandTop: top,
                      sandBottom: bottom,
                      running: _running && !_broken,
                      broken: _broken,
                    ),
                  ),
                ),
                if (_running && !_broken)
                  Positioned(
                    bottom: 0,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.55),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color:
                              const Color(0xFFF59E0B).withValues(alpha: 0.45),
                        ),
                      ),
                      child: Text(
                        '${remaining}s',
                        style: const TextStyle(
                          color: Color(0xFFF59E0B),
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _SandSpillPainter extends CustomPainter {
  _SandSpillPainter({required this.amount});

  final double amount;

  @override
  void paint(Canvas canvas, Size size) {
    if (amount <= 0.01) return;
    final paint =
        Paint()..color = const Color(0xFFE8C468).withValues(alpha: 0.85);
    final cx = size.width * 0.55;
    final cy = size.height * 0.55;
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(cx, cy),
        width: 28 * amount + 10,
        height: 8 * amount + 4,
      ),
      paint,
    );
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(cx + 10 * amount, cy + 2),
        width: 14 * amount,
        height: 5 * amount,
      ),
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant _SandSpillPainter old) => old.amount != amount;
}

class HourglassPainter extends CustomPainter {
  HourglassPainter({
    required this.sandTop,
    required this.sandBottom,
    required this.running,
    this.broken = false,
  });

  final double sandTop;
  final double sandBottom;
  final bool running;
  final bool broken;

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;
    final w = size.width * 0.36;
    final h = size.height * 0.34;

    final wood = Paint()..color = const Color(0xFF8B5A2B);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(cx, cy - h - 2),
          width: w * 2.2,
          height: 5,
        ),
        const Radius.circular(2),
      ),
      wood,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(cx, cy + h + 2),
          width: w * 2.2,
          height: 5,
        ),
        const Radius.circular(2),
      ),
      wood,
    );
    final post = Paint()
      ..color = const Color(0xFF6B4423)
      ..strokeWidth = 2.2
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(cx - w * 1.08, cy - h), Offset(cx - w * 1.08, cy + h), post);
    canvas.drawLine(Offset(cx + w * 1.08, cy - h), Offset(cx + w * 1.08, cy + h), post);

    // Ampoules (triangles).
    final upper = Path()
      ..moveTo(cx - w, cy - h)
      ..lineTo(cx + w, cy - h)
      ..lineTo(cx, cy)
      ..close();
    final lower = Path()
      ..moveTo(cx, cy)
      ..lineTo(cx + w, cy + h)
      ..lineTo(cx - w, cy + h)
      ..close();

    canvas.drawPath(
      upper,
      Paint()..color = const Color(0xFF88C0D0).withValues(alpha: 0.18),
    );
    canvas.drawPath(
      lower,
      Paint()..color = const Color(0xFF88C0D0).withValues(alpha: 0.18),
    );

    final sandPaint = Paint()..color = const Color(0xFFE8C468);

    // Sable haut : remplit le triangle depuis le col vers le haut (clip).
    final topFill = sandTop.clamp(0.0, 1.0);
    if (topFill > 0.01) {
      canvas.save();
      canvas.clipPath(upper);
      // Niveau : 1.0 = plein (haut du verre), 0 = vide (col).
      final yTop = cy - h;
      final levelY = yTop + (1.0 - topFill) * h;
      canvas.drawRect(
        Rect.fromLTRB(cx - w - 1, levelY, cx + w + 1, cy + 1),
        sandPaint,
      );
      canvas.restore();
    }

    // Sable bas : s’accumule depuis le fond du verre jusqu’au col.
    final botFill = sandBottom.clamp(0.0, 1.0);
    if (botFill > 0.01) {
      canvas.save();
      canvas.clipPath(lower);
      final yBot = cy + h;
      final pileTop = yBot - botFill * h;
      canvas.drawRect(
        Rect.fromLTRB(cx - w - 1, pileTop, cx + w + 1, yBot + 1),
        sandPaint,
      );
      canvas.restore();
    }

    // Contour verre.
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..color = broken ? const Color(0xFF9CA3AF) : const Color(0xFFD4C4A8);
    canvas.drawPath(upper, stroke);
    canvas.drawPath(lower, stroke);

    if (broken) {
      final crack = Paint()
        ..color = const Color(0xFF374151)
        ..strokeWidth = 1.1
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(
        Offset(cx - 4, cy - h * 0.35),
        Offset(cx + 6, cy + 2),
        crack,
      );
      canvas.drawLine(
        Offset(cx + 2, cy - 1),
        Offset(cx - 7, cy + h * 0.5),
        crack,
      );
    }

    // Filet + goutte.
    if (running && topFill > 0.04) {
      canvas.drawLine(
        Offset(cx, cy - 1),
        Offset(cx, cy + 6),
        Paint()
          ..color = const Color(0xFFE8C468).withValues(alpha: 0.95)
          ..strokeWidth = 1.5
          ..strokeCap = StrokeCap.round,
      );
      canvas.drawCircle(
        Offset(cx, cy + 8),
        1.3,
        sandPaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant HourglassPainter old) =>
      old.sandTop != sandTop ||
      old.sandBottom != sandBottom ||
      old.running != running ||
      old.broken != broken;
}
