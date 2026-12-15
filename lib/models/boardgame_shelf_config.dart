import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Armoire fixe universelle : 32 cases (Gauche 8 · Centre 16 · Droite 8).
class BoardgameShelfConfig {
  BoardgameShelfConfig({
    this.woodTheme = 'rustic',
    this.tableTheme = 'greenFelt',
    List<String?>? cubbyItemIds,
  }) : cubbyItemIds = migrateIds(cubbyItemIds);

  String woodTheme;
  String tableTheme;

  /// Toujours 32 entrées : id du jeu ou null si vide.
  List<String?> cubbyItemIds;

  static const prefsKey = 'bg_shelf_config_v1';
  static const slotCount = 32;
  static const leftCount = 8;
  static const centerCount = 16;
  static const rightCount = 8;
  static const rows = 4;
  static const leftWingCols = 2;
  static const centerCols = 4;
  static const rightWingCols = 2;

  /// Indices : Gauche 0..7, Centre 8..23, Droite 24..31.
  static List<int> get leftIndices => List.generate(leftCount, (i) => i);
  static List<int> get centerIndices =>
      List.generate(centerCount, (i) => leftCount + i);
  static List<int> get rightIndices =>
      List.generate(rightCount, (i) => leftCount + centerCount + i);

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
      // Ancien : L 0..5 (2×3), C 6..17 (4×3), R 18..23 (2×3)
      // Nouveau : L 0..7 (2×4), C 8..23 (4×4), R 24..31 (2×4)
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

  Map<String, dynamic> toJson() => {
        'woodTheme': woodTheme,
        'tableTheme': tableTheme,
        'preset': 'fixed32',
        'rows': rows,
        'centerCols': centerCols,
        'leftWingCols': leftWingCols,
        'rightWingCols': rightWingCols,
        'cubbyItemIds': cubbyItemIds,
      };

  factory BoardgameShelfConfig.fromJson(Map<String, dynamic> j) {
    return BoardgameShelfConfig(
      woodTheme: j['woodTheme'] as String? ?? 'rustic',
      tableTheme: j['tableTheme'] as String? ?? 'greenFelt',
      cubbyItemIds: (j['cubbyItemIds'] as List?)
          ?.map((e) => e?.toString())
          .toList(),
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
    String? woodTheme,
    String? tableTheme,
    List<String?>? cubbyItemIds,
  }) =>
      BoardgameShelfConfig(
        woodTheme: woodTheme ?? this.woodTheme,
        tableTheme: tableTheme ?? this.tableTheme,
        cubbyItemIds: cubbyItemIds ?? List<String?>.from(this.cubbyItemIds),
      );
}
