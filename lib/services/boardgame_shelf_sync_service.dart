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

  /// Cache-first : prefs immédiatement.
  Future<BoardgameShelfConfig> loadLocal() => BoardgameShelfConfig.load();

  /// Cloud en arrière-plan : applique si plus récent (ou cache local vide).
  /// Garantit PC → GSM : un push plus récent écrase toujours le cache local.
  Future<BoardgameShelfConfig> loadMerged() async {
    final local = await loadLocal();
    final remote = await fetchRemote();
    if (remote == null) return local;
    final localEmpty = local.cubbyItemIds.every((e) => e == null);
    final remoteRicher = remote.cubbyItemIds.whereType<String>().length >
        local.cubbyItemIds.whereType<String>().length;
    if (localEmpty ||
        remote.isNewerThan(local) ||
        (!local.isNewerThan(remote) && remoteRicher)) {
      await remote.save();
      return remote;
    }
    return local;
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

  /// Persist local immédiat + push cloud debouncé (~500 ms).
  Future<void> saveLocalAndScheduleRemote(BoardgameShelfConfig cfg) async {
    final stamped = cfg.copyWith(touchUpdatedAt: true);
    await stamped.save();
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 500), () {
      unawaited(pushRemote(stamped));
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
