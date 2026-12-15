import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// État sérialisable de l'armoire (prêt Profil / Amis / Supabase).
class BoardgameShelfConfig {
  BoardgameShelfConfig({
    this.woodTheme = 'rustic',
    this.tableTheme = 'greenFelt',
    this.preset = 'standardU',
    this.rows = 3,
    this.centerCols = 5,
    this.leftWingCols = 1,
    this.rightWingCols = 1,
    List<String?>? cubbyItemIds,
  }) : cubbyItemIds = cubbyItemIds ?? [];

  String woodTheme;
  String tableTheme;
  String preset;
  int rows;
  int centerCols;
  int leftWingCols;
  int rightWingCols;

  /// Une entrée par case Kallax : id du jeu ou null si vide.
  List<String?> cubbyItemIds;

  static const prefsKey = 'bg_shelf_config_v1';

  int get slotCount =>
      rows * (leftWingCols + centerCols + rightWingCols);

  Map<String, dynamic> toJson() => {
        'woodTheme': woodTheme,
        'tableTheme': tableTheme,
        'preset': preset,
        'rows': rows,
        'centerCols': centerCols,
        'leftWingCols': leftWingCols,
        'rightWingCols': rightWingCols,
        'cubbyItemIds': cubbyItemIds,
      };

  factory BoardgameShelfConfig.fromJson(Map<String, dynamic> j) {
    final ids = (j['cubbyItemIds'] as List?)
            ?.map((e) => e?.toString())
            .toList() ??
        <String?>[];
    return BoardgameShelfConfig(
      woodTheme: j['woodTheme'] as String? ?? 'rustic',
      tableTheme: j['tableTheme'] as String? ?? 'greenFelt',
      preset: j['preset'] as String? ?? 'standardU',
      rows: (j['rows'] as num?)?.toInt() ?? 3,
      centerCols: (j['centerCols'] as num?)?.toInt() ?? 5,
      leftWingCols: (j['leftWingCols'] as num?)?.toInt() ?? 1,
      rightWingCols: (j['rightWingCols'] as num?)?.toInt() ?? 1,
      cubbyItemIds: ids,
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
    String? preset,
    int? rows,
    int? centerCols,
    int? leftWingCols,
    int? rightWingCols,
    List<String?>? cubbyItemIds,
  }) =>
      BoardgameShelfConfig(
        woodTheme: woodTheme ?? this.woodTheme,
        tableTheme: tableTheme ?? this.tableTheme,
        preset: preset ?? this.preset,
        rows: rows ?? this.rows,
        centerCols: centerCols ?? this.centerCols,
        leftWingCols: leftWingCols ?? this.leftWingCols,
        rightWingCols: rightWingCols ?? this.rightWingCols,
        cubbyItemIds: cubbyItemIds ?? List<String?>.from(this.cubbyItemIds),
      );
}
