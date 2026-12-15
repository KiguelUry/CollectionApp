import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

/// Cordelette de lampe : tirage ON/OFF + balancement pendule + easter egg taverne.
class BoardgameLampCord extends StatefulWidget {
  final bool lampOn;
  final bool tavern;
  final ValueChanged<bool> onLampChanged;
  final VoidCallback onTavernToggle;

  const BoardgameLampCord({
    super.key,
    required this.lampOn,
    required this.tavern,
    required this.onLampChanged,
    required this.onTavernToggle,
  });

  @override
  State<BoardgameLampCord> createState() => _BoardgameLampCordState();
}

class _BoardgameLampCordState extends State<BoardgameLampCord>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  Duration _lastTick = Duration.zero;

  double _angle = 0; // radians
  double _angularVel = 0;
  double _pull = 0; // 0–1 stretch
  bool _dragging = false;

  final List<DateTime> _pullTimes = [];

  static const _restLen = 72.0;
  static const _maxPull = 36.0;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_onTick)..start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  void _onTick(Duration elapsed) {
    final dt = _lastTick == Duration.zero
        ? 1 / 60
        : (elapsed - _lastTick).inMicroseconds / 1e6;
    _lastTick = elapsed;
    if (_dragging || dt <= 0 || dt > 0.05) {
      setState(() {});
      return;
    }
    // Pendule amorti
    const g = 18.0;
    const damp = 2.8;
    final acc = -g * _angle - damp * _angularVel;
    _angularVel += acc * dt;
    _angle += _angularVel * dt;
    if (_pull > 0 && !_dragging) {
      _pull = (_pull - dt * 3).clamp(0.0, 1.0);
    }
    if (mounted) setState(() {});
  }

  void _registerPull() {
    final now = DateTime.now();
    _pullTimes.add(now);
    _pullTimes.removeWhere(
      (t) => now.difference(t) > const Duration(milliseconds: 1400),
    );
    if (_pullTimes.length >= 3) {
      _pullTimes.clear();
      widget.onTavernToggle();
    }
  }

  void _onDragUpdate(DragUpdateDetails d) {
    setState(() {
      _dragging = true;
      _pull = (_pull + d.delta.dy / _maxPull).clamp(0.0, 1.0);
      _angularVel += d.delta.dx * 0.012;
      _angle = (_angle + d.delta.dx * 0.004).clamp(-0.55, 0.55);
    });
  }

  void _onDragEnd(DragEndDetails d) {
    final wasPull = _pull > 0.45;
    setState(() {
      _dragging = false;
      _angularVel += d.velocity.pixelsPerSecond.dx * 0.00035;
    });
    if (wasPull) {
      _registerPull();
      widget.onLampChanged(!widget.lampOn);
    }
  }

  @override
  Widget build(BuildContext context) {
    final len = _restLen + _pull * _maxPull;
    final knobOn = widget.lampOn || widget.tavern;
    return Positioned(
      top: 0,
      right: 28,
      child: GestureDetector(
        onPanUpdate: _onDragUpdate,
        onPanEnd: _onDragEnd,
        onTap: () {
          _registerPull();
          widget.onLampChanged(!widget.lampOn);
          setState(() {
            _pull = 0.55;
            _angularVel += 0.8;
          });
        },
        child: Transform.rotate(
          angle: _angle,
          alignment: Alignment.topCenter,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 22,
                height: 7,
                decoration: BoxDecoration(
                  color: const Color(0xFF2D2D35),
                  borderRadius: const BorderRadius.vertical(
                    bottom: Radius.circular(6),
                  ),
                  border: Border.all(color: Colors.white10),
                ),
              ),
              Container(
                width: 2,
                height: len,
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0xFF52525B), Color(0xFFA1A1AA)],
                  ),
                ),
              ),
              Container(
                width: 14,
                height: 24,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(7),
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: widget.tavern
                        ? const [Color(0xFFFED7AA), Color(0xFFEA580C)]
                        : knobOn
                            ? const [Color(0xFFFDE68A), Color(0xFFF59E0B), Color(0xFFB45309)]
                            : const [Color(0xFF71717A), Color(0xFF3F3F46)],
                  ),
                  boxShadow: knobOn
                      ? [
                          BoxShadow(
                            color: (widget.tavern
                                    ? const Color(0xFFEA580C)
                                    : const Color(0xFFF59E0B))
                                .withValues(alpha: 0.65),
                            blurRadius: widget.tavern ? 22 : 16,
                          ),
                        ]
                      : null,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Halo lampe / taverne / nuit.
class BoardgameRoomLightLayer extends StatelessWidget {
  final bool lampOn;
  final bool tavern;

  const BoardgameRoomLightLayer({
    super.key,
    required this.lampOn,
    required this.tavern,
  });

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: AnimatedOpacity(
        duration: const Duration(milliseconds: 450),
        opacity: 1,
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: tavern
                ? RadialGradient(
                    center: const Alignment(0, -0.2),
                    radius: 1.1,
                    colors: [
                      const Color(0xFFFB923C).withValues(alpha: 0.32),
                      const Color(0xFFC2410C).withValues(alpha: 0.14),
                      const Color(0xFF121214).withValues(alpha: 0.5),
                    ],
                    stops: const [0, 0.4, 1],
                  )
                : lampOn
                    ? RadialGradient(
                        center: const Alignment(0.15, -0.65),
                        radius: 1.15,
                        colors: [
                          const Color(0xFFFBBF24).withValues(alpha: 0.22),
                          const Color(0xFFF59E0B).withValues(alpha: 0.12),
                          Colors.transparent,
                        ],
                      )
                    : RadialGradient(
                        center: Alignment.center,
                        radius: 1.0,
                        colors: [
                          const Color(0xFF6366F1).withValues(alpha: 0.1),
                          const Color(0xFF121214).withValues(alpha: 0.45),
                        ],
                      ),
          ),
          child: tavern
              ? const _TavernFlicker()
              : const SizedBox.expand(),
        ),
      ),
    );
  }
}

class _TavernFlicker extends StatefulWidget {
  const _TavernFlicker();

  @override
  State<_TavernFlicker> createState() => _TavernFlickerState();
}

class _TavernFlickerState extends State<_TavernFlicker>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(seconds: 3))
        ..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (context, child) {
        final t = 0.85 + 0.15 * math.sin(_c.value * math.pi * 2);
        return Opacity(opacity: t, child: const SizedBox.expand());
      },
    );
  }
}
