import 'package:flutter/material.dart';

enum FigureLine {
  hotToys,
  nendoroid,
  figma,
  scaleStatue,
  pop,
  other;

  String get dbValue => switch (this) {
        FigureLine.hotToys => 'hot_toys',
        FigureLine.scaleStatue => 'scale_statue',
        _ => name,
      };

  String get label => switch (this) {
        FigureLine.hotToys => 'Hot Toys / sixth scale',
        FigureLine.nendoroid => 'Nendoroid',
        FigureLine.figma => 'Figma',
        FigureLine.scaleStatue => 'Statue / scale',
        FigureLine.pop => 'Funko / Pop',
        FigureLine.other => 'Autre figurine',
      };

  IconData get icon => switch (this) {
        FigureLine.hotToys => Icons.person_outline,
        FigureLine.nendoroid => Icons.emoji_emotions_outlined,
        FigureLine.figma => Icons.accessibility_new,
        FigureLine.scaleStatue => Icons.museum_outlined,
        FigureLine.pop => Icons.face_retouching_natural,
        FigureLine.other => Icons.toys_outlined,
      };

  Color get color => switch (this) {
        FigureLine.hotToys => const Color(0xFFC62828),
        FigureLine.nendoroid => const Color(0xFFEC407A),
        FigureLine.figma => const Color(0xFF5C6BC0),
        FigureLine.scaleStatue => const Color(0xFF455A64),
        FigureLine.pop => const Color(0xFFEF6C00),
        FigureLine.other => Colors.blueGrey,
      };

  static FigureLine fromDbValue(String? v) {
    if (v == null) return FigureLine.other;
    return FigureLine.values.firstWhere(
      (e) => e.dbValue == v,
      orElse: () => FigureLine.other,
    );
  }
}
