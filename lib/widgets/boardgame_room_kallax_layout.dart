import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Disposition fixe de l’armoire en U : 4×(2+4+2) = 32 cases.
class KallaxLayoutConfig {
  KallaxLayoutConfig({
    this.rows = 4,
    this.centerCols = 4,
    this.leftWingCols = 2,
    this.rightWingCols = 2,
  });

  int rows; // figé 4
  int centerCols; // figé 4
  int leftWingCols; // figé 2
  int rightWingCols; // figé 2

  static const prefsKey = 'bg_kallax_layout_v1';
  /// Une seule vraie boîte par case.
  static const maxStackPerCubby = 1;

  /// Disposition unique Gauche 8 · Centre 16 · Droite 8.
  static KallaxLayoutConfig fixed32() => KallaxLayoutConfig();

  /// @Deprecated Use [fixed32].
  static KallaxLayoutConfig fixed24() => fixed32();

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
    rows = 4;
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
      rows: (j['rows'] as num?)?.toInt() ?? 4,
      centerCols: (j['centerCols'] as num?)?.toInt() ?? 4,
      leftWingCols: (j['leftWingCols'] as num?)?.toInt() ?? 2,
      rightWingCols: (j['rightWingCols'] as num?)?.toInt() ?? 2,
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

  String get label => '4×4 + ailes (32)';
}
