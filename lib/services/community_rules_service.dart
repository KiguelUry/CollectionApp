import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'community_remote.dart';
import 'profile_cache_service.dart';

/// Règle simplifiée publiée pour la communauté.
class CommunityRuleEntry {
  final String id;
  final String gameKey;
  final String gameTitle;
  final String authorId;
  final String authorName;
  final String language;
  final String title;
  final String body;
  final int likes;
  final Set<String> likedBy;
  final DateTime createdAt;

  const CommunityRuleEntry({
    required this.id,
    required this.gameKey,
    this.gameTitle = '',
    required this.authorId,
    required this.authorName,
    required this.language,
    required this.title,
    required this.body,
    required this.likes,
    required this.likedBy,
    required this.createdAt,
  });

  /// Resté sur cet appareil : personne d'autre ne le voit.
  bool get localOnly => !CommunityRemote.isShared(id);

  factory CommunityRuleEntry.fromRow(Map<String, dynamic> row) {
    final likedBy = CommunityRemote.likers(row);
    final payload = row['payload'];
    return CommunityRuleEntry(
      id: '${row['id']}',
      gameKey: '${row['game_key']}',
      gameTitle: row['game_title']?.toString() ?? '',
      authorId: '${row['author_id']}',
      authorName: row['author_name']?.toString() ?? 'Anonyme',
      language: row['language']?.toString() ?? 'fr',
      title: '${row['title']}',
      body: payload is Map ? payload['body']?.toString() ?? '' : '',
      likes: likedBy.length,
      likedBy: likedBy,
      createdAt: DateTime.tryParse('${row['created_at']}') ?? DateTime.now(),
    );
  }

  bool likedByMe(String? userId) =>
      userId != null && likedBy.contains(userId);

  Map<String, dynamic> toJson() => {
        'id': id,
        'gameKey': gameKey,
        'authorId': authorId,
        'authorName': authorName,
        'language': language,
        'title': title,
        'body': body,
        'likes': likes,
        'likedBy': likedBy.toList(),
        'createdAt': createdAt.toIso8601String(),
      };

  factory CommunityRuleEntry.fromJson(Map<String, dynamic> json) {
    final likedRaw = json['likedBy'];
    return CommunityRuleEntry(
      id: json['id']?.toString() ?? '',
      gameKey: json['gameKey']?.toString() ?? '',
      authorId: json['authorId']?.toString() ?? '',
      authorName: json['authorName']?.toString() ?? 'Anonyme',
      language: json['language']?.toString() ?? 'fr',
      title: json['title']?.toString() ?? 'Règles simplifiées',
      body: json['body']?.toString() ?? '',
      likes: (json['likes'] as num?)?.toInt() ?? 0,
      likedBy: likedRaw is List
          ? likedRaw.map((e) => e.toString()).toSet()
          : <String>{},
      createdAt: DateTime.tryParse(json['createdAt']?.toString() ?? '') ??
          DateTime.now(),
    );
  }

  CommunityRuleEntry copyWith({
    int? likes,
    Set<String>? likedBy,
  }) {
    return CommunityRuleEntry(
      id: id,
      gameKey: gameKey,
      authorId: authorId,
      authorName: authorName,
      language: language,
      title: title,
      body: body,
      likes: likes ?? this.likes,
      likedBy: likedBy ?? this.likedBy,
      createdAt: createdAt,
    );
  }
}

/// Règles de la communauté : en ligne, avec repli sur l'appareil.
class CommunityRulesService {
  CommunityRulesService._();
  static final instance = CommunityRulesService._();

  static const _prefsKey = 'community_rules_v1';
  static const _pinnedKey = 'community_rules_pinned_v1';

  List<CommunityRuleEntry> _all = [];
  /// itemId → community rule ids ajoutées à « Afficher les règles ».
  Map<String, List<String>> _pinnedByItem = {};
  bool _loaded = false;

  Future<void> ensureLoaded() async {
    if (_loaded) return;
    final prefs = await SharedPreferences.getInstance();
    try {
      final raw = prefs.getString(_prefsKey);
      if (raw != null && raw.isNotEmpty) {
        final list = jsonDecode(raw) as List<dynamic>;
        _all = list
            .whereType<Map>()
            .map((e) => CommunityRuleEntry.fromJson(Map<String, dynamic>.from(e)))
            .toList();
      }
      final pinnedRaw = prefs.getString(_pinnedKey);
      if (pinnedRaw != null && pinnedRaw.isNotEmpty) {
        final map = jsonDecode(pinnedRaw) as Map<String, dynamic>;
        _pinnedByItem = map.map(
          (k, v) => MapEntry(
            k,
            v is List ? v.map((e) => e.toString()).toList() : <String>[],
          ),
        );
      }
    } catch (_) {
      _all = [];
      _pinnedByItem = {};
    }
    _loaded = true;
  }

  Future<void> _persist() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _prefsKey,
      jsonEncode(_all.map((e) => e.toJson()).toList()),
    );
    await prefs.setString(_pinnedKey, jsonEncode(_pinnedByItem));
  }

  static String gameKeyFor({String? bggId, required String title}) {
    final id = bggId?.trim();
    if (id != null && id.isNotEmpty) return 'bgg:$id';
    return 'title:${title.trim().toLowerCase()}';
  }

  Future<List<CommunityRuleEntry>> all() => _merged(null);

  /// En ligne, plus ce qui n'a jamais quitté cet appareil.
  Future<List<CommunityRuleEntry>> _merged(String? gameKey) async {
    await ensureLoaded();
    final rows = await CommunityRemote.fetch('rule', gameKey: gameKey);
    return [
      for (final row in rows ?? const <Map<String, dynamic>>[])
        CommunityRuleEntry.fromRow(row),
      ..._all,
    ];
  }

  Future<List<CommunityRuleEntry>> forGame(String gameKey, {String? language}) async {
    var list =
        (await _merged(gameKey)).where((e) => e.gameKey == gameKey).toList();
    if (language != null && language.isNotEmpty) {
      list = list.where((e) => e.language == language).toList();
    }
    list.sort((a, b) {
      final byLikes = b.likes.compareTo(a.likes);
      if (byLikes != 0) return byLikes;
      return b.createdAt.compareTo(a.createdAt);
    });
    return list;
  }

  Future<CommunityRuleEntry> publish({
    required String gameKey,
    required String language,
    required String title,
    required String body,
    String gameTitle = '',
  }) async {
    await ensureLoaded();
    final row = await CommunityRemote.publish(
      kind: 'rule',
      gameKey: gameKey,
      gameTitle: gameTitle,
      title: title.trim().isEmpty ? 'Règles simplifiées' : title.trim(),
      language: language,
      payload: {'body': body},
    );
    if (row != null) return CommunityRuleEntry.fromRow(row);
    final user = Supabase.instance.client.auth.currentUser;
    final entry = CommunityRuleEntry(
      id: '${DateTime.now().millisecondsSinceEpoch}_${user?.id ?? 'anon'}',
      gameKey: gameKey,
      authorId: user?.id ?? 'anon',
      authorName: ProfileCacheService.instance.profile?.username ??
          user?.userMetadata?['username']?.toString() ??
          'Moi',
      language: language,
      title: title.trim().isEmpty ? 'Règles simplifiées' : title.trim(),
      body: body,
      likes: 0,
      likedBy: {},
      createdAt: DateTime.now(),
    );
    _all = [..._all, entry];
    await _persist();
    return entry;
  }

  Future<bool> unpublish(String ruleId) async {
    if (CommunityRemote.isShared(ruleId)) {
      return CommunityRemote.delete(ruleId);
    }
    await ensureLoaded();
    final userId = Supabase.instance.client.auth.currentUser?.id ?? 'anon';
    final idx = _all.indexWhere((e) => e.id == ruleId);
    if (idx < 0) return false;
    final entry = _all[idx];
    if (entry.authorId != userId &&
        entry.authorId != 'anon' &&
        entry.authorId != 'local') {
      return false;
    }
    _all = [..._all]..removeAt(idx);
    await _persist();
    return true;
  }

  Future<CommunityRuleEntry?> updateEntry({
    required String ruleId,
    String? title,
    String? body,
    String? language,
  }) async {
    await ensureLoaded();
    final userId = Supabase.instance.client.auth.currentUser?.id ?? 'anon';
    final idx = _all.indexWhere((e) => e.id == ruleId);
    if (idx < 0) return null;
    final entry = _all[idx];
    if (entry.authorId != userId &&
        entry.authorId != 'anon' &&
        entry.authorId != 'local') {
      return null;
    }
    final next = CommunityRuleEntry(
      id: entry.id,
      gameKey: entry.gameKey,
      authorId: entry.authorId,
      authorName: entry.authorName,
      language: language ?? entry.language,
      title: title?.trim().isNotEmpty == true ? title!.trim() : entry.title,
      body: body ?? entry.body,
      likes: entry.likes,
      likedBy: entry.likedBy,
      createdAt: entry.createdAt,
    );
    _all = [..._all]..[idx] = next;
    await _persist();
    return next;
  }

  Future<CommunityRuleEntry?> toggleLike(String ruleId) async {
    if (CommunityRemote.isShared(ruleId)) {
      await CommunityRemote.toggleLike(ruleId);
      return null;
    }
    await ensureLoaded();
    final userId = Supabase.instance.client.auth.currentUser?.id;
    if (userId == null) return null;
    final idx = _all.indexWhere((e) => e.id == ruleId);
    if (idx < 0) return null;
    final entry = _all[idx];
    final liked = Set<String>.from(entry.likedBy);
    if (liked.contains(userId)) {
      liked.remove(userId);
    } else {
      liked.add(userId);
    }
    final next = entry.copyWith(likes: liked.length, likedBy: liked);
    _all = [..._all]..[idx] = next;
    await _persist();
    return next;
  }

  Future<void> pinToItem(String itemId, String ruleId) async {
    if (CommunityRemote.isShared(ruleId)) {
      return CommunityRemote.setPin(itemId, ruleId, true);
    }
    await ensureLoaded();
    final list = List<String>.from(_pinnedByItem[itemId] ?? const []);
    if (!list.contains(ruleId)) list.add(ruleId);
    _pinnedByItem[itemId] = list;
    await _persist();
  }

  Future<void> unpinFromItem(String itemId, String ruleId) async {
    if (CommunityRemote.isShared(ruleId)) {
      return CommunityRemote.setPin(itemId, ruleId, false);
    }
    await ensureLoaded();
    final list = List<String>.from(_pinnedByItem[itemId] ?? const []);
    list.remove(ruleId);
    _pinnedByItem[itemId] = list;
    await _persist();
  }

  Future<List<CommunityRuleEntry>> pinnedForItem(String itemId) async {
    await ensureLoaded();
    final ids = _pinnedByItem[itemId] ?? const [];
    final rows = await CommunityRemote.pinned(itemId);
    final local = ids
        .map((id) {
          try {
            return _all.firstWhere((e) => e.id == id);
          } catch (_) {
            return null;
          }
        })
        .whereType<CommunityRuleEntry>()
        .toList();
    return [
      for (final row in rows ?? const <Map<String, dynamic>>[])
        CommunityRuleEntry.fromRow(row),
      ...local,
    ];
  }

  CommunityRuleEntry? byId(String id) {
    try {
      return _all.firstWhere((e) => e.id == id);
    } catch (_) {
      return null;
    }
  }
}
