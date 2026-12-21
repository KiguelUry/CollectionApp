import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Centre un contenu et borne sa largeur sur grand écran.
///
/// À réserver aux hubs, profils et blocs de lecture. Les grilles
/// Collection / Wishlist restent en pleine largeur.
///
/// Le widget scrollable doit envelopper ce conteneur (pas l’inverse),
/// pour que la molette PC fonctionne aussi dans les marges latérales.
class CenteredContentContainer extends StatelessWidget {
  const CenteredContentContainer({
    super.key,
    required this.child,
    this.maxWidth = 1280,
  });

  final Widget child;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth.isFinite
            ? math.min(maxWidth, constraints.maxWidth)
            : maxWidth;
        final height = constraints.maxHeight.isFinite
            ? constraints.maxHeight
            : null;
        return Align(
          alignment: Alignment.topCenter,
          child: SizedBox(width: width, height: height, child: child),
        );
      },
    );
  }
}
