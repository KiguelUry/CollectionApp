import 'package:shared_preferences/shared_preferences.dart';

import 'boardgame_room_sound_stub.dart'
    if (dart.library.js_interop) 'boardgame_room_sound_web.dart' as impl;

/// Service audio procédural discret pour la ludothèque.
/// Web : Web Audio API. Mobile / tests : haptics ou silence.
class BoardgameRoomSound {
  BoardgameRoomSound._();

  static const prefsKey = 'bg_room_sound_enabled_v1';
  static final BoardgameRoomSound instance = BoardgameRoomSound._();

  final impl.BoardgameRoomSoundImpl _impl = impl.BoardgameRoomSoundImpl();
  bool _loaded = false;

  bool get enabled => _impl.enabled;

  set enabled(bool value) {
    _impl.enabled = value;
    _persist();
  }

  Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      _impl.enabled = prefs.getBool(prefsKey) ?? true;
    } catch (_) {
      _impl.enabled = true;
    }
  }

  Future<void> _persist() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(prefsKey, _impl.enabled);
    } catch (_) {}
  }

  Future<void> ensureStarted() => _impl.ensureStarted();

  Future<void> playClick({bool softCrackle = false}) =>
      _impl.playClick(softCrackle: softCrackle);

  Future<void> playBoxPlace({double pitch = 1.0}) =>
      _impl.playBoxPlace(pitch: pitch);

  Future<void> playFall() => _impl.playFall();

  Future<void> playDiceRoll() => _impl.playDiceRoll();

  Future<void> playChip() => _impl.playChip();

  Future<void> playCardRustle() => _impl.playCardRustle();

  Future<void> playPageTurn() => _impl.playPageTurn();

  Future<void> playSuction() => _impl.playSuction();
}
