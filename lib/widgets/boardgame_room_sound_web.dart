import 'dart:js_interop';
import 'dart:math' as math;

import 'package:web/web.dart' as web;

/// Synthèse Web Audio API — sons courts feutrés, zéro fichier externe.
class BoardgameRoomSoundImpl {
  BoardgameRoomSoundImpl();

  bool enabled = true;
  web.AudioContext? _ctx;
  bool _started = false;

  Future<void> ensureStarted() async {
    try {
      _ctx ??= web.AudioContext();
      if (_ctx!.state == 'suspended') {
        await _ctx!.resume().toDart;
      }
      _started = true;
    } catch (_) {
      _started = false;
    }
  }

  Future<void> _tone({
    required double freq,
    required double duration,
    double volume = 0.07,
    String type = 'sine',
    double slideTo = 0,
  }) async {
    if (!enabled) return;
    await ensureStarted();
    final ctx = _ctx;
    if (ctx == null || !_started) return;
    try {
      final osc = ctx.createOscillator();
      final gain = ctx.createGain();
      osc.type = type;
      final now = ctx.currentTime;
      osc.frequency.setValueAtTime(freq, now);
      if (slideTo > 0) {
        osc.frequency.exponentialRampToValueAtTime(slideTo, now + duration);
      }
      gain.gain.setValueAtTime(0.0001, now);
      gain.gain.exponentialRampToValueAtTime(volume, now + 0.01);
      gain.gain.exponentialRampToValueAtTime(0.0001, now + duration);
      osc.connect(gain);
      gain.connect(ctx.destination);
      osc.start(now);
      osc.stop(now + duration + 0.03);
    } catch (_) {}
  }

  Future<void> playClick({bool softCrackle = false}) async {
    await _tone(freq: 1900, duration: 0.03, volume: 0.055, type: 'square');
    if (softCrackle) {
      await _tone(freq: 420, duration: 0.07, volume: 0.03, type: 'sawtooth');
    }
  }

  Future<void> playBoxPlace({double pitch = 1.0}) async {
    final p = pitch.clamp(0.6, 1.5);
    await _tone(
      freq: 155 * p,
      duration: 0.1,
      volume: 0.07,
      type: 'triangle',
      slideTo: 95 * p,
    );
  }

  Future<void> playFall() async {
    await _tone(
      freq: 280,
      duration: 0.12,
      volume: 0.05,
      type: 'sawtooth',
      slideTo: 70,
    );
    await Future<void>.delayed(const Duration(milliseconds: 40));
    await _tone(freq: 85, duration: 0.14, volume: 0.08, type: 'sine');
  }

  Future<void> playDiceRoll() async {
    final rng = math.Random();
    for (var i = 0; i < 4; i++) {
      await _tone(
        freq: 560 + rng.nextDouble() * 180,
        duration: 0.025,
        volume: 0.04,
        type: 'square',
      );
      await Future<void>.delayed(const Duration(milliseconds: 36));
    }
  }

  Future<void> playChip() async {
    await _tone(freq: 1020, duration: 0.035, volume: 0.05, type: 'triangle');
  }

  Future<void> playCardRustle() async {
    await _tone(
      freq: 520,
      duration: 0.09,
      volume: 0.035,
      type: 'sawtooth',
      slideTo: 340,
    );
  }

  Future<void> playPageTurn() async {
    await _tone(
      freq: 680,
      duration: 0.11,
      volume: 0.03,
      type: 'triangle',
      slideTo: 420,
    );
  }

  Future<void> playSuction() async {
    await _tone(
      freq: 380,
      duration: 0.2,
      volume: 0.045,
      type: 'sine',
      slideTo: 160,
    );
  }
}
