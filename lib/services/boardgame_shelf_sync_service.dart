import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/boardgame_shelf_config.dart';

/// Synchro Supabase de [BoardgameShelfConfig] (prefs locaux = cache instantané).
///
/// Merge **Last-Write-Wins** strict sur `updatedAt` uniquement.
/// Realtime : UPDATE sur `profiles` (même compte) → [remoteUpdates].
class BoardgameShelfSyncService {
  BoardgameShelfSyncService._();
  static final instance = BoardgameShelfSyncService._();

  Timer? _debounce;
  BoardgameShelfConfig? _pendingPush;
  RealtimeChannel? _channel;
  final _remoteCtrl = StreamController<BoardgameShelfConfig>.broadcast();

  /// Flux des configs distantes plus récentes (autres appareils / onglets).
  Stream<BoardgameShelfConfig> get remoteUpdates => _remoteCtrl.stream;

  SupabaseClient? get _clientOrNull {
    try {
      return Supabase.instance.client;
    } catch (_) {
      return null;
    }
  }

  String? get _uid => _clientOrNull?.auth.currentUser?.id;

  /// Cache-first : prefs immédiatement.
  Future<BoardgameShelfConfig> loadLocal() => BoardgameShelfConfig.load();

  /// Merge LWW : le `updatedAt` le plus récent gagne toujours.
  Future<BoardgameShelfConfig> loadMerged() async {
    final local = await loadLocal();
    final remote = await fetchRemote();
    if (remote == null) return local;
    if (remote.isNewerThan(local)) {
      await remote.save();
      return remote;
    }
    // Local plus récent (ou égal) : resync cloud si on a une avance locale.
    if (local.isNewerThan(remote)) {
      unawaited(pushRemote(local));
    }
    return local;
  }

  Future<BoardgameShelfConfig?> fetchRemote({String? userId}) async {
    final client = _clientOrNull;
    final uid = userId ?? _uid;
    if (client == null || uid == null) return null;
    try {
      final row = await client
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
    _pendingPush = stamped;
    await stamped.save();
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 500), () {
      unawaited(pushRemote(stamped));
    });
  }

  /// Flush immédiat (dispose / arrière-plan) — annule le debounce.
  Future<void> flushPending() async {
    _debounce?.cancel();
    _debounce = null;
    final pending = _pendingPush;
    if (pending == null) return;
    await pushRemote(pending);
  }

  Future<void> pushRemote(BoardgameShelfConfig cfg) async {
    final client = _clientOrNull;
    final uid = _uid;
    if (client == null || uid == null) return;
    try {
      await client.from('profiles').update({
        'boardgame_shelf_config': cfg.toJson(),
      }).eq('id', uid);
      if (_pendingPush == cfg ||
          (_pendingPush != null &&
              !_pendingPush!.isNewerThan(cfg) &&
              !cfg.isNewerThan(_pendingPush!))) {
        _pendingPush = null;
      }
    } catch (e) {
      if (kDebugMode) debugPrint('BoardgameShelfSync push: $e');
    }
  }

  /// Retire un jeu des niches + table (local + cloud immédiat).
  Future<void> purgeItemId(String itemId) async {
    if (itemId.isEmpty) return;
    final local = await loadLocal();
    final cleaned = local.withoutItemId(itemId);
    if (identical(cleaned, local)) return;
    await saveLocalAndScheduleRemote(cleaned);
    await flushPending();
  }

  /// Purge les niches/table fantômes **uniquement** si le fetch collection a réussi.
  /// Ne sauvegarde que si au moins un ID a réellement été retiré.
  /// [collectionFetchSucceeded] doit être false pendant le loading / en erreur réseau.
  Future<BoardgameShelfConfig?> purgeGhostIds({
    required Set<String> validBoardgameIds,
    required bool collectionFetchSucceeded,
  }) async {
    if (!collectionFetchSucceeded) return null;
    final local = await loadLocal();
    final cleaned = local.purgeGhostIds(validBoardgameIds);
    if (identical(cleaned, local)) return local;
    await saveLocalAndScheduleRemote(cleaned);
    return cleaned;
  }

  /// Abonnement Realtime sur le profil courant.
  void startRealtime() {
    final client = _clientOrNull;
    final uid = _uid;
    if (client == null || uid == null) return;
    stopRealtime();
    _channel = client
        .channel('boardgame-shelf-$uid')
        .onPostgresChanges(
          event: PostgresChangeEvent.update,
          schema: 'public',
          table: 'profiles',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'id',
            value: uid,
          ),
          callback: (payload) {
            unawaited(_onRemoteProfileUpdate(payload));
          },
        )
        .subscribe();
  }

  Future<void> _onRemoteProfileUpdate(PostgresChangePayload payload) async {
    try {
      final row = payload.newRecord;
      final raw = row['boardgame_shelf_config'];
      if (raw is! Map) return;
      final remote = BoardgameShelfConfig.fromJson(
        Map<String, dynamic>.from(raw),
      );
      final local = await loadLocal();
      // Ignore notre propre push (même timestamp / plus ancien).
      if (!remote.isNewerThan(local)) return;
      await remote.save();
      if (!_remoteCtrl.isClosed) _remoteCtrl.add(remote);
    } catch (e) {
      if (kDebugMode) debugPrint('BoardgameShelfSync realtime: $e');
    }
  }

  void stopRealtime() {
    final ch = _channel;
    _channel = null;
    final client = _clientOrNull;
    if (ch != null && client != null) {
      unawaited(client.removeChannel(ch));
    }
  }

  Future<void> dispose() async {
    await flushPending();
    stopRealtime();
  }
}
