import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Armoire fixe universelle : 24 cases (Gauche 6 · Centre 12 · Droite 6).
class BoardgameShelfConfig {
  BoardgameShelfConfig({
    this.woodTheme = 'rustic',
    this.tableTheme = 'greenFelt',
    List<String?>? cubbyItemIds,
  }) : cubbyItemIds = _normalizeIds(cubbyItemIds);

  String woodTheme;
  String tableTheme;

  /// Toujours 24 entrées : id du jeu ou null si vide.
  List<String?> cubbyItemIds;

  static const prefsKey = 'bg_shelf_config_v1';
  static const slotCount = 24;
  static const leftCount = 6;
  static const centerCount = 12;
  static const rightCount = 6;

  /// Indices : Gauche 0..5, Centre 6..17, Droite 18..23.
  static List<int> get leftIndices => List.generate(leftCount, (i) => i);
  static List<int> get centerIndices =>
      List.generate(centerCount, (i) => leftCount + i);
  static List<int> get rightIndices =>
      List.generate(rightCount, (i) => leftCount + centerCount + i);

  static List<String?> _normalizeIds(List<String?>? raw) {
    final out = List<String?>.filled(slotCount, null);
    if (raw == null) return out;
    for (var i = 0; i < slotCount && i < raw.length; i++) {
      final v = raw[i];
      out[i] = (v == null || v.isEmpty) ? null : v;
    }
    return out;
  }

  Map<String, dynamic> toJson() => {
        'woodTheme': woodTheme,
        'tableTheme': tableTheme,
        'preset': 'fixed24',
        'rows': 3,
        'centerCols': 4,
        'leftWingCols': 2,
        'rightWingCols': 2,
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
