import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Sablier posé sur la table — toujours droit.
/// Tap : lance / stoppe 60 s. Idle prolongé → casse (sable répandu) jusqu’au prochain tap.
class BoardgameTableHourglass extends StatefulWidget {
  const BoardgameTableHourglass({
    super.key,
    this.size = 48,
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

  /// 0 = plein en haut, 1 = tout en bas (écoulement).
  late final AnimationController _sandCtrl;
  /// Flip bref 0→1 (rotation 0→π) puis reset — le sablier reste droit ensuite.
  late final AnimationController _flipCtrl;
  /// Grains qui tombent dans le col pendant l’écoulement.
  late final AnimationController _fallCtrl;
  Timer? _breakTimer;
  final _rng = math.Random();

  bool _running = false;
  bool _broken = false;
  double _spill = 0;

  @override
  void initState() {
    super.initState();
    _sandCtrl = AnimationController(
      vsync: this,
      duration: const Duration(seconds: _durationSecs),
    )..addStatusListener((s) {
        if (s == AnimationStatus.completed && mounted) {
          _fallCtrl.stop();
          setState(() => _running = false);
          if (widget.soundEnabled) {
            HapticFeedback.mediumImpact();
            widget.onDing?.call();
          }
          _scheduleBreak();
        }
      });
    _flipCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 380),
    );
    _fallCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 700),
    );
    _scheduleBreak();
  }

  @override
  void dispose() {
    _breakTimer?.cancel();
    _sandCtrl.dispose();
    _flipCtrl.dispose();
    _fallCtrl.dispose();
    super.dispose();
  }

  void _scheduleBreak() {
    _breakTimer?.cancel();
    if (!widget.enableBreak || _broken || _running) return;
    final secs = 40 + _rng.nextInt(36);
    _breakTimer = Timer(Duration(seconds: secs), () {
      if (!mounted || _running || _broken) return;
      HapticFeedback.lightImpact();
      setState(() {
        _broken = true;
        _spill = 0.2;
      });
      Future.doWhile(() async {
        await Future<void>.delayed(const Duration(milliseconds: 70));
        if (!mounted || !_broken) return false;
        setState(() => _spill = (_spill + 0.05).clamp(0.0, 1.0));
        return _spill < 0.95;
      });
    });
  }

  Future<void> _startRun() async {
    _breakTimer?.cancel();
    setState(() {
      _broken = false;
      _spill = 0;
      _running = true;
    });
    // Flip rapide puis sablier droit + sable qui descend.
    await _flipCtrl.forward(from: 0);
    if (!mounted) return;
    _flipCtrl.value = 0;
    _fallCtrl.repeat();
    _sandCtrl.forward(from: 0);
  }

  void _stopRun({required bool resetSand}) {
    _sandCtrl.stop();
    _fallCtrl.stop();
    setState(() {
      _running = false;
      if (resetSand) _sandCtrl.value = 0;
    });
    _scheduleBreak();
  }

  void _toggle() {
    HapticFeedback.selectionClick();
    if (_broken) {
      _startRun();
      return;
    }
    if (_running) {
      _stopRun(resetSand: true);
      return;
    }
    _startRun();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _toggle,
      child: SizedBox(
        width: widget.size + 16,
        height: widget.size + (_running ? 20 : 10) + (_broken ? 14 : 0),
        child: AnimatedBuilder(
          animation: Listenable.merge([_sandCtrl, _flipCtrl, _fallCtrl]),
          builder: (context, _) {
            // IMPORTANT : remaining calculé ICI (sinon badge figé à 60s).
            final t = _sandCtrl.value.clamp(0.0, 1.0);
            final remaining =
                (_durationSecs * (1.0 - t)).ceil().clamp(0, _durationSecs);
            final flipT = Curves.easeInOutCubic.transform(_flipCtrl.value);
            // Pendant le flip seulement : 0 → π. Sinon toujours droit (0).
            final flipping = _flipCtrl.isAnimating ||
                (_flipCtrl.value > 0 && _flipCtrl.value < 1);
            final angle = flipping
                ? flipT * math.pi
                : (_broken ? 0.45 + _spill * 0.2 : 0.0);

            // Au repos, le sable est en bas : rien n’a encore été lancé.
            // Après le retournement, il passe en haut puis s’écoule.
            final draining = _running && !flipping && !_broken;
            final sandTop = _broken ? 0.0 : (draining ? (1.0 - t) : 0.0);
            final sandBottom = _broken ? 0.04 : (draining ? t : 1.0);

            return Stack(
              alignment: Alignment.topCenter,
              clipBehavior: Clip.none,
              children: [
                if (_broken || _spill > 0.05)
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
                  angle: angle,
                  child: CustomPaint(
                    size: Size(widget.size, widget.size),
                    painter: HourglassPainter(
                      sandTop: sandTop,
                      sandBottom: sandBottom,
                      running: draining && t < 0.98,
                      fall: _fallCtrl.value,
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
    final cx = size.width * 0.5;
    final cy = size.height * 0.6;
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(cx, cy),
        width: 26 * amount + 12,
        height: 7 * amount + 4,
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
    this.fall = 0,
    this.broken = false,
  });

  final double sandTop;
  final double sandBottom;
  final bool running;
  final double fall;
  final bool broken;

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;
    final w = size.width * 0.34;
    final h = size.height * 0.32;

    final wood = Paint()..color = const Color(0xFF8B5A2B);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(cx, cy - h - 2.5),
          width: w * 2.25,
          height: 5,
        ),
        const Radius.circular(2),
      ),
      wood,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(cx, cy + h + 2.5),
          width: w * 2.25,
          height: 5,
        ),
        const Radius.circular(2),
      ),
      wood,
    );
    final post = Paint()
      ..color = const Color(0xFF6B4423)
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(
      Offset(cx - w * 1.1, cy - h),
      Offset(cx - w * 1.1, cy + h),
      post,
    );
    canvas.drawLine(
      Offset(cx + w * 1.1, cy - h),
      Offset(cx + w * 1.1, cy + h),
      post,
    );

    // Ampoules : triangles pointes au col.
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
      Paint()..color = const Color(0xFF88C0D0).withValues(alpha: 0.16),
    );
    canvas.drawPath(
      lower,
      Paint()..color = const Color(0xFF88C0D0).withValues(alpha: 0.16),
    );

    final sandPaint = Paint()..color = const Color(0xFFE8C468);

    // Haut : le sable repose vers le col (bas du triangle supérieur).
    final topFill = sandTop.clamp(0.0, 1.0);
    if (topFill > 0.015) {
      canvas.save();
      canvas.clipPath(upper);
      // topFill=1 → surface près du haut ; topFill→0 → surface près du col.
      final freeH = (1.0 - topFill) * h;
      final surfaceY = (cy - h) + freeH;
      canvas.drawRect(
        Rect.fromLTRB(cx - w - 2, surfaceY, cx + w + 2, cy + 2),
        sandPaint,
      );
      canvas.restore();
    }

    // Bas : tas qui monte depuis le fond.
    final botFill = sandBottom.clamp(0.0, 1.0);
    if (botFill > 0.015) {
      canvas.save();
      canvas.clipPath(lower);
      final pileH = botFill * h;
      final surfaceY = (cy + h) - pileH;
      canvas.drawRect(
        Rect.fromLTRB(cx - w - 2, surfaceY, cx + w + 2, cy + h + 2),
        sandPaint,
      );
      canvas.restore();
    }

    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..color = broken ? const Color(0xFF9CA3AF) : const Color(0xFFD4C4A8);
    canvas.drawPath(upper, stroke);
    canvas.drawPath(lower, stroke);

    if (broken) {
      final crack = Paint()
        ..color = const Color(0xFF374151)
        ..strokeWidth = 1.2
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(
        Offset(cx - 5, cy - h * 0.4),
        Offset(cx + 5, cy + 3),
        crack,
      );
      canvas.drawLine(
        Offset(cx + 1, cy),
        Offset(cx - 6, cy + h * 0.55),
        crack,
      );
    }

    // Filet + grains qui descendent du col vers le tas.
    if (running && topFill > 0.02) {
      final stream = Paint()
        ..color = const Color(0xFFE8C468).withValues(alpha: 0.9)
        ..strokeWidth = 1.5
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(Offset(cx, cy - 1), Offset(cx, cy + h * 0.72), stream);
      final pileTop = (cy + h) - botFill * h;
      for (var i = 0; i < 4; i++) {
        final phase = (fall + i / 4) % 1.0;
        final y = cy + 1 + phase * math.max(6.0, pileTop - cy - 2);
        final wobble = math.sin((phase + i) * math.pi * 2) * 0.7;
        canvas.drawCircle(
          Offset(cx + wobble, y),
          1.35,
          sandPaint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant HourglassPainter old) =>
      old.sandTop != sandTop ||
      old.sandBottom != sandBottom ||
      old.running != running ||
      old.fall != fall ||
      old.broken != broken;
}
