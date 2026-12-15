import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/boardgame_shelf_config.dart';

/// Synchro Supabase de [BoardgameShelfConfig] (prefs locaux = cache instantané).
class BoardgameShelfSyncService {
  BoardgameShelfSyncService._();
  static final instance = BoardgameShelfSyncService._();

  final _client = Supabase.instance.client;
  Timer? _debounce;

  String? get _uid => _client.auth.currentUser?.id;

  /// Charge cloud puis fusionne (cloud gagne si présent).
  Future<BoardgameShelfConfig> loadMerged() async {
    final local = await BoardgameShelfConfig.load();
    final remote = await fetchRemote();
    if (remote == null) return local;
    await remote.save();
    return remote;
  }

  Future<BoardgameShelfConfig?> fetchRemote({String? userId}) async {
    final uid = userId ?? _uid;
    if (uid == null) return null;
    try {
      final row = await _client
          .from('profiles')
          .select('boardgame_shelf_config')
          .eq('id', uid)
          .maybeSingle();
      final raw = row?['boardgame_shelf_config'];
      if (raw is! Map) return null;
      return BoardgameShelfConfig.fromJson(Map<String, dynamic>.from(raw));
    } catch (e) {
      if (kDebugMode) debugPrint('BoardgameShelfSync fetch: $e');
      return null;
    }
  }

  /// Persist local immédiat + push cloud debouncé (450 ms).
  Future<void> saveLocalAndScheduleRemote(BoardgameShelfConfig cfg) async {
    await cfg.save();
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 450), () {
      unawaited(pushRemote(cfg));
    });
  }

  Future<void> pushRemote(BoardgameShelfConfig cfg) async {
    final uid = _uid;
    if (uid == null) return;
    try {
      await _client.from('profiles').update({
        'boardgame_shelf_config': cfg.toJson(),
      }).eq('id', uid);
    } catch (e) {
      if (kDebugMode) debugPrint('BoardgameShelfSync push: $e');
    }
  }

  void dispose() {
    _debounce?.cancel();
  }
}
