import 'package:flutter/material.dart';

/// Surfaces sombres Paloma (Accueil, Ludothèque, écrans transverses).
abstract final class PalomaSurface {
  static const Color fill = Color(0xFF16161B);
  static const Color fillRaised = Color(0xFF1C1C22);
  static const Color scaffold = Color(0xFF121214);
  static const double radius = 16;
  static const double maxContentWidth = 1200;

  static Color get border => Colors.white.withValues(alpha: 0.08);

  static BoxDecoration card({
    Color? color,
    double radius = PalomaSurface.radius,
  }) {
    return BoxDecoration(
      color: color ?? fill,
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(color: border),
    );
  }
}
