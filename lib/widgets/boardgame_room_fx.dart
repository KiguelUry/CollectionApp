import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Physique cordelette + état visuel lampe, isolé du State (pas de setState).
class BoardgameRoomFx extends ChangeNotifier {
  BoardgameRoomFx();

  static const restLength = 94.0;

  double cordAngle = 0;
  double cordAngularVel = 0;
  double cordLength = restLength;
  double cordLengthVel = 0;
  double lampSwayTime = 0;
  double candleTime = 0;
  bool lampOn = true;
  bool tavernCandleMode = false;
  bool dragging = false;

  double get flicker {
    if (!(tavernCandleMode && lampOn)) return 1.0;
    return 0.88 +
        0.08 * math.sin(candleTime * 9.5) +
        0.04 * math.sin(candleTime * 17.3);
  }

  Color get glowColor => tavernCandleMode
      ? const Color(0xFFFF8A1F)
      : const Color(0xFFF59E0B);

  double get lampshadeSway =>
      cordAngle * 0.35 + math.sin(lampSwayTime * 0.85) * 0.028;

  bool get isAtRest =>
      !dragging &&
      cordAngle.abs() <= 0.001 &&
      cordAngularVel.abs() <= 0.001 &&
      (cordLength - restLength).abs() <= 0.1 &&
      cordLengthVel.abs() <= 0.05;

  bool get needsTicker =>
      dragging || !isAtRest || (tavernCandleMode && lampOn);

  /// Avance la simu. Retourne true si un notify a été émis.
  bool tick(double dt) {
    var changed = false;
    lampSwayTime += dt;

    if (tavernCandleMode && lampOn) {
      candleTime += dt;
      changed = true;
    } else if ((lampSwayTime * 20).floor() !=
        ((lampSwayTime - dt) * 20).floor()) {
      changed = true;
    }

    if (!dragging) {
      const gravity = 26.0;
      const angularDamping = 3.2;
      const springK = 140.0;
      const lengthDamping = 14.0;

      final aAcc =
          -gravity * math.sin(cordAngle) - angularDamping * cordAngularVel;
      cordAngularVel += aAcc * dt;
      cordAngle += cordAngularVel * dt;

      final lAcc =
          -springK * (cordLength - restLength) - lengthDamping * cordLengthVel;
      cordLengthVel += lAcc * dt;
      cordLength += cordLengthVel * dt;

      if (!isAtRest) changed = true;
    }

    if (changed) notifyListeners();
    return changed;
  }

  void setDragging(bool value) {
    if (dragging == value) return;
    dragging = value;
    notifyListeners();
  }

  void applyDrag({required double angle, required double length}) {
    cordAngle = angle;
    cordLength = length;
    notifyListeners();
  }

  void impulseOnTap() {
    cordLengthVel = 260;
    cordAngularVel += 2.2;
    notifyListeners();
  }

  void applyPanEndVelocity(double vx) {
    cordAngularVel = (vx / 180.0).clamp(-8.0, 8.0);
    notifyListeners();
  }

  void toggleLamp({required bool triplePull}) {
    if (triplePull) {
      lampOn = true;
      tavernCandleMode = !tavernCandleMode;
    } else {
      lampOn = !lampOn;
      if (!lampOn) tavernCandleMode = false;
    }
    notifyListeners();
  }
}
