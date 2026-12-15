import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Métadonnées publiques d'une case (jaquettes visibles sur profils amis).
class BoardgameShelfCubbyPreview {
  const BoardgameShelfCubbyPreview({
    required this.id,
    required this.title,
    this.imageUrl,
  });

  final String id;
  final String title;
  final String? imageUrl;

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        if (imageUrl != null && imageUrl!.isNotEmpty) 'imageUrl': imageUrl,
      };

  factory BoardgameShelfCubbyPreview.fromJson(Map<String, dynamic> j) =>
      BoardgameShelfCubbyPreview(
        id: j['id']?.toString() ?? '',
        title: j['title']?.toString() ?? '',
        imageUrl: j['imageUrl']?.toString(),
      );
}

/// Armoire fixe universelle : 32 cases (Gauche 8 · Centre 16 · Droite 8).
class BoardgameShelfConfig {
  BoardgameShelfConfig({
    this.version = 1,
    this.woodTheme = 'rustic',
    this.tableTheme = 'greenFelt',
    Map<String, dynamic>? decor,
    List<String?>? cubbyItemIds,
    List<BoardgameShelfCubbyPreview?>? cubbyPreviews,
    DateTime? updatedAt,
  })  : decor = decor ?? defaultDecor,
        cubbyItemIds = migrateIds(cubbyItemIds),
        cubbyPreviews = _normalizePreviews(cubbyPreviews),
        updatedAt = updatedAt ?? DateTime.now().toUtc();

  int version;
  String woodTheme;
  String tableTheme;
  Map<String, dynamic> decor;

  /// Toujours 32 entrées : id du jeu ou null si vide.
  List<String?> cubbyItemIds;

  /// Miroir public des cases (titre + image) pour les profils amis.
  List<BoardgameShelfCubbyPreview?> cubbyPreviews;

  DateTime updatedAt;

  static const prefsKey = 'bg_shelf_config_v1';
  static const slotCount = 32;
  static const leftCount = 8;
  static const centerCount = 16;
  static const rightCount = 8;
  static const rows = 4;
  static const leftWingCols = 2;
  static const centerCols = 4;
  static const rightWingCols = 2;

  static const Map<String, dynamic> defaultDecor = {
    'warmMug': true,
    'amberCandle': true,
    'diceTray': true,
    'showLampshade': true,
  };

  /// Indices : Gauche 0..7, Centre 8..23, Droite 24..31.
  static List<int> get leftIndices => List.generate(leftCount, (i) => i);
  static List<int> get centerIndices =>
      List.generate(centerCount, (i) => leftCount + i);
  static List<int> get rightIndices =>
      List.generate(rightCount, (i) => leftCount + centerCount + i);

  static List<BoardgameShelfCubbyPreview?> _normalizePreviews(
    List<BoardgameShelfCubbyPreview?>? raw,
  ) {
    final out = List<BoardgameShelfCubbyPreview?>.filled(slotCount, null);
    if (raw == null) return out;
    for (var i = 0; i < slotCount && i < raw.length; i++) {
      final p = raw[i];
      out[i] = (p == null || p.id.isEmpty) ? null : p;
    }
    return out;
  }

  /// Migre un ancien rangement 24 cases (3 rangées) vers 32 (4 rangées)
  /// sans mélanger les emplacements existants.
  static List<String?> migrateIds(List<String?>? raw) {
    final out = List<String?>.filled(slotCount, null);
    if (raw == null || raw.isEmpty) return out;

    String? clean(dynamic v) {
      if (v == null) return null;
      final s = v.toString();
      return s.isEmpty ? null : s;
    }

    if (raw.length >= slotCount) {
      for (var i = 0; i < slotCount; i++) {
        out[i] = clean(raw[i]);
      }
      return out;
    }

    if (raw.length == 24) {
      for (var i = 0; i < 6; i++) {
        out[i] = clean(raw[i]);
      }
      for (var i = 0; i < 12; i++) {
        out[8 + i] = clean(raw[6 + i]);
      }
      for (var i = 0; i < 6; i++) {
        out[24 + i] = clean(raw[18 + i]);
      }
      return out;
    }

    for (var i = 0; i < raw.length && i < slotCount; i++) {
      out[i] = clean(raw[i]);
    }
    return out;
  }

  /// Complète les cases vides avec des ids pas encore placés (ordre conservé).
  BoardgameShelfConfig fillEmptySlots(Iterable<String> candidateIds) {
    final placed = cubbyItemIds.whereType<String>().toSet();
    final queue = <String>[
      for (final id in candidateIds)
        if (id.isNotEmpty && !placed.contains(id)) id,
    ];
    if (queue.isEmpty) return this;
    final out = List<String?>.from(cubbyItemIds);
    var qi = 0;
    for (var i = 0; i < out.length && qi < queue.length; i++) {
      if (out[i] == null) {
        out[i] = queue[qi++];
      }
    }
    return copyWith(cubbyItemIds: out);
  }

  bool isNewerThan(BoardgameShelfConfig other) =>
      updatedAt.isAfter(other.updatedAt);

  Map<String, dynamic> toJson() => {
        'version': version,
        'woodTheme': woodTheme,
        'tableTheme': tableTheme,
        'decor': decor,
        'preset': 'fixed32',
        'rows': rows,
        'centerCols': centerCols,
        'leftWingCols': leftWingCols,
        'rightWingCols': rightWingCols,
        'cubbyItemIds': cubbyItemIds,
        'cubbyPreviews': [
          for (final p in cubbyPreviews) p?.toJson(),
        ],
        'updatedAt': updatedAt.toIso8601String(),
      };

  factory BoardgameShelfConfig.fromJson(Map<String, dynamic> j) {
    final rawPreviews = j['cubbyPreviews'] as List?;
    final previews = <BoardgameShelfCubbyPreview?>[];
    if (rawPreviews != null) {
      for (final e in rawPreviews) {
        if (e is Map) {
          final p = BoardgameShelfCubbyPreview.fromJson(
            Map<String, dynamic>.from(e),
          );
          previews.add(p.id.isEmpty ? null : p);
        } else {
          previews.add(null);
        }
      }
    }
    final decorRaw = j['decor'];
    return BoardgameShelfConfig(
      version: (j['version'] as num?)?.toInt() ?? 1,
      woodTheme: j['woodTheme'] as String? ?? 'rustic',
      tableTheme: j['tableTheme'] as String? ?? 'greenFelt',
      decor: decorRaw is Map
          ? Map<String, dynamic>.from(decorRaw)
          : Map<String, dynamic>.from(defaultDecor),
      cubbyItemIds: (j['cubbyItemIds'] as List?)
          ?.map((e) => e?.toString())
          .toList(),
      cubbyPreviews: previews,
      updatedAt: DateTime.tryParse(j['updatedAt']?.toString() ?? '')?.toUtc(),
    );
  }

  static Future<BoardgameShelfConfig> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(prefsKey);
      if (raw == null || raw.isEmpty) return BoardgameShelfConfig();
      return BoardgameShelfConfig.fromJson(
        jsonDecode(raw) as Map<String, dynamic>,
      );
    } catch (e) {
      if (kDebugMode) debugPrint('BoardgameShelfConfig load: $e');
      return BoardgameShelfConfig();
    }
  }

  Future<void> save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(prefsKey, jsonEncode(toJson()));
  }

  BoardgameShelfConfig copyWith({
    int? version,
    String? woodTheme,
    String? tableTheme,
    Map<String, dynamic>? decor,
    List<String?>? cubbyItemIds,
    List<BoardgameShelfCubbyPreview?>? cubbyPreviews,
    DateTime? updatedAt,
    bool touchUpdatedAt = false,
  }) =>
      BoardgameShelfConfig(
        version: version ?? this.version,
        woodTheme: woodTheme ?? this.woodTheme,
        tableTheme: tableTheme ?? this.tableTheme,
        decor: decor ?? Map<String, dynamic>.from(this.decor),
        cubbyItemIds: cubbyItemIds ?? List<String?>.from(this.cubbyItemIds),
        cubbyPreviews:
            cubbyPreviews ?? List<BoardgameShelfCubbyPreview?>.from(this.cubbyPreviews),
        updatedAt: touchUpdatedAt
            ? DateTime.now().toUtc()
            : (updatedAt ?? this.updatedAt),
      );
}
