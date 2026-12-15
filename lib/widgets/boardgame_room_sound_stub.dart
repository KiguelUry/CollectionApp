import 'package:flutter/services.dart';

/// Implémentation silencieuse (mobile / tests) + haptics légers.
class BoardgameRoomSoundImpl {
  BoardgameRoomSoundImpl();

  bool enabled = true;

  Future<void> ensureStarted() async {}

  Future<void> playClick({bool softCrackle = false}) async {
    if (!enabled) return;
    await HapticFeedback.selectionClick();
  }

  Future<void> playBoxPlace({double pitch = 1.0}) async {
    if (!enabled) return;
    await HapticFeedback.lightImpact();
  }

  Future<void> playFall() async {
    if (!enabled) return;
    await HapticFeedback.mediumImpact();
  }

  Future<void> playDiceRoll() async {
    if (!enabled) return;
    await HapticFeedback.lightImpact();
    await Future<void>.delayed(const Duration(milliseconds: 40));
    await HapticFeedback.selectionClick();
    await Future<void>.delayed(const Duration(milliseconds: 50));
    await HapticFeedback.lightImpact();
  }

  Future<void> playChip() async {
    if (!enabled) return;
    await HapticFeedback.selectionClick();
  }

  Future<void> playCardRustle() async {
    if (!enabled) return;
    await HapticFeedback.lightImpact();
  }

  Future<void> playPageTurn() async {
    if (!enabled) return;
    await HapticFeedback.selectionClick();
  }

  Future<void> playSuction() async {
    if (!enabled) return;
    await HapticFeedback.mediumImpact();
  }
}
