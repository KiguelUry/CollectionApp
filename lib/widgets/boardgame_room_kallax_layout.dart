import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Disposition modulaire de l’armoire en U.
class KallaxLayoutConfig {
  /// Format fixe universel : 3×(2+4+2) = 24 cases.
  KallaxLayoutConfig({
    this.rows = 3,
    this.centerCols = 4,
    this.leftWingCols = 2,
    this.rightWingCols = 2,
  });

  int rows; // figé 3
  int centerCols; // figé 4
  int leftWingCols; // figé 2
  int rightWingCols; // figé 2

  static const prefsKey = 'bg_kallax_layout_v1';
  /// Une seule vraie boîte par case (plus de grille 2×2).
  static const maxStackPerCubby = 1;

  /// Disposition unique Gauche 6 · Centre 12 · Droite 6.
  static KallaxLayoutConfig fixed24() => KallaxLayoutConfig();

  int get leftCount => rows * leftWingCols;
  int get centerCount => rows * centerCols;
  int get rightCount => rows * rightWingCols;
  int get slotCount => leftCount + centerCount + rightCount;

  List<int> get leftIndices => List.generate(leftCount, (i) => i);
  List<int> get centerIndices =>
      List.generate(centerCount, (i) => leftCount + i);
  List<int> get rightIndices =>
      List.generate(rightCount, (i) => leftCount + centerCount + i);

  KallaxLayoutConfig copyWith({
    int? rows,
    int? centerCols,
    int? leftWingCols,
    int? rightWingCols,
  }) =>
      KallaxLayoutConfig(
        rows: rows ?? this.rows,
        centerCols: centerCols ?? this.centerCols,
        leftWingCols: leftWingCols ?? this.leftWingCols,
        rightWingCols: rightWingCols ?? this.rightWingCols,
      );

  void clamp() {
    // Format unique 24 cases — ignore toute autre géométrie.
    rows = 3;
    centerCols = 4;
    leftWingCols = 2;
    rightWingCols = 2;
  }

  Map<String, dynamic> toJson() => {
        'rows': rows,
        'centerCols': centerCols,
        'leftWingCols': leftWingCols,
        'rightWingCols': rightWingCols,
      };

  factory KallaxLayoutConfig.fromJson(Map<String, dynamic> j) {
    final c = KallaxLayoutConfig(
      rows: (j['rows'] as num?)?.toInt() ?? 3,
      centerCols: (j['centerCols'] as num?)?.toInt() ?? 5,
      leftWingCols: (j['leftWingCols'] as num?)?.toInt() ?? 1,
      rightWingCols: (j['rightWingCols'] as num?)?.toInt() ?? 1,
    );
    c.clamp();
    return c;
  }

  static Future<KallaxLayoutConfig> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(prefsKey);
      if (raw == null || raw.isEmpty) return KallaxLayoutConfig();
      return KallaxLayoutConfig.fromJson(
        jsonDecode(raw) as Map<String, dynamic>,
      );
    } catch (e) {
      if (kDebugMode) debugPrint('KallaxLayoutConfig load: $e');
      return KallaxLayoutConfig();
    }
  }

  Future<void> save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(prefsKey, jsonEncode(toJson()));
  }

  static KallaxLayoutConfig presetCompact() =>
      KallaxLayoutConfig(rows: 3, centerCols: 4, leftWingCols: 0, rightWingCols: 0);

  static KallaxLayoutConfig presetStandardU() =>
      KallaxLayoutConfig(rows: 3, centerCols: 5, leftWingCols: 1, rightWingCols: 1);

  static KallaxLayoutConfig presetLarge() =>
      KallaxLayoutConfig(rows: 4, centerCols: 6, leftWingCols: 1, rightWingCols: 1);

  static KallaxLayoutConfig presetGiant() =>
      KallaxLayoutConfig(rows: 4, centerCols: 7, leftWingCols: 1, rightWingCols: 1);

  String get label =>
      '$rows×$centerCols${leftWingCols + rightWingCols > 0 ? ' + ailes' : ''}';
}
