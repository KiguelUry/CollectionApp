import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Petit sablier bois & verre — tap pour 60 s, retap pour reset.
class BoardgameTableHourglass extends StatefulWidget {
  const BoardgameTableHourglass({
    super.key,
    this.size = 44,
    this.soundEnabled = true,
    this.onDing,
  });

  final double size;
  final bool soundEnabled;
  final VoidCallback? onDing;

  @override
  State<BoardgameTableHourglass> createState() =>
      _BoardgameTableHourglassState();
}

class _BoardgameTableHourglassState extends State<BoardgameTableHourglass>
    with SingleTickerProviderStateMixin {
  static const _durationSecs = 60;

  late final AnimationController _flipCtrl;
  Timer? _tick;
  int _remaining = 0;
  bool _running = false;
  bool _flipped = false;
  double _sand = 1.0; // 1 = plein en haut

  @override
  void initState() {
    super.initState();
    _flipCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 420),
    );
  }

  @override
  void dispose() {
    _tick?.cancel();
    _flipCtrl.dispose();
    super.dispose();
  }

  void _toggle() {
    HapticFeedback.selectionClick();
    if (_running) {
      _stop(reset: true);
      return;
    }
    setState(() {
      _running = true;
      _remaining = _durationSecs;
      _sand = 1.0;
      _flipped = !_flipped;
    });
    _flipCtrl.forward(from: 0);
    _tick?.cancel();
    _tick = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      setState(() {
        _remaining = (_remaining - 1).clamp(0, _durationSecs);
        _sand = _remaining / _durationSecs;
      });
      if (_remaining <= 0) {
        t.cancel();
        _running = false;
        if (widget.soundEnabled) {
          HapticFeedback.mediumImpact();
          widget.onDing?.call();
        }
      }
    });
  }

  void _stop({required bool reset}) {
    _tick?.cancel();
    setState(() {
      _running = false;
      if (reset) {
        _remaining = 0;
        _sand = 1.0;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _toggle,
      child: SizedBox(
        width: widget.size + 8,
        height: widget.size + (_running ? 16 : 4),
        child: Stack(
          alignment: Alignment.topCenter,
          clipBehavior: Clip.none,
          children: [
            AnimatedBuilder(
              animation: _flipCtrl,
              builder: (context, _) {
                final flipT = Curves.easeInOutCubic.transform(_flipCtrl.value);
                final double angle = (_flipped ? math.pi : 0.0) +
                    (_flipCtrl.isAnimating
                        ? (_flipped ? -1.0 : 1.0) * (1 - flipT) * math.pi
                        : 0.0);
                return Transform.rotate(
                  angle: angle,
                  child: CustomPaint(
                    size: Size(widget.size, widget.size),
                    painter: HourglassPainter(
                      sandTop: _flipped ? (1 - _sand) : _sand,
                      sandBottom: _flipped ? _sand : (1 - _sand),
                      running: _running,
                    ),
                  ),
                );
              },
            ),
            if (_running)
              Positioned(
                bottom: 0,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.55),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: const Color(0xFFF59E0B).withValues(alpha: 0.45),
                    ),
                  ),
                  child: Text(
                    '${_remaining}s',
                    style: const TextStyle(
                      color: Color(0xFFF59E0B),
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class HourglassPainter extends CustomPainter {
  HourglassPainter({
    required this.sandTop,
    required this.sandBottom,
    required this.running,
  });

  final double sandTop;
  final double sandBottom;
  final bool running;

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;
    final w = size.width * 0.42;
    final h = size.height * 0.38;

    // Cadre bois haut/bas.
    final wood = Paint()..color = const Color(0xFF8B5A2B);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(cx, cy - h - 2), width: w * 2.1, height: 5),
        const Radius.circular(2),
      ),
      wood,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(cx, cy + h + 2), width: w * 2.1, height: 5),
        const Radius.circular(2),
      ),
      wood,
    );

    // Ampoules verre.
    final glass = Path()
      ..moveTo(cx - w, cy - h)
      ..lineTo(cx + w, cy - h)
      ..lineTo(cx + 3, cy)
      ..lineTo(cx + w, cy + h)
      ..lineTo(cx - w, cy + h)
      ..lineTo(cx - 3, cy)
      ..close();
    canvas.drawPath(
      glass,
      Paint()..color = const Color(0xFF88C0D0).withValues(alpha: 0.22),
    );
    canvas.drawPath(
      glass,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4
        ..color = const Color(0xFFD4C4A8),
    );

    // Sable haut.
    final topFill = sandTop.clamp(0.0, 1.0);
    if (topFill > 0.01) {
      final topSand = Path()
        ..moveTo(cx - w * topFill, cy - h + (1 - topFill) * h * 0.85)
        ..lineTo(cx + w * topFill, cy - h + (1 - topFill) * h * 0.85)
        ..lineTo(cx + 2, cy - 1)
        ..lineTo(cx - 2, cy - 1)
        ..close();
      canvas.drawPath(topSand, Paint()..color = const Color(0xFFE8C468));
    }

    // Sable bas.
    final botFill = sandBottom.clamp(0.0, 1.0);
    if (botFill > 0.01) {
      final botSand = Path()
        ..moveTo(cx - 2, cy + 1)
        ..lineTo(cx + 2, cy + 1)
        ..lineTo(cx + w * botFill, cy + h - (1 - botFill) * h * 0.2)
        ..lineTo(cx - w * botFill, cy + h - (1 - botFill) * h * 0.2)
        ..close();
      canvas.drawPath(botSand, Paint()..color = const Color(0xFFE8C468));
    }

    // Filet de sable.
    if (running && sandTop > 0.02) {
      canvas.drawLine(
        Offset(cx, cy - 2),
        Offset(cx, cy + 6),
        Paint()
          ..color = const Color(0xFFE8C468).withValues(alpha: 0.85)
          ..strokeWidth = 1.2
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  @override
  bool shouldRepaint(covariant HourglassPainter old) =>
      old.sandTop != sandTop ||
      old.sandBottom != sandBottom ||
      old.running != running;
}
