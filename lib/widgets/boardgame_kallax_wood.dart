import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Palette noyer / bois pour le meuble Kallax.
class KallaxWoodColors {
  const KallaxWoodColors({
    required this.frameLight,
    required this.frameDark,
    required this.nicheBack,
    required this.plankFace,
  });

  final Color frameLight;
  final Color frameDark;
  final Color nicheBack;
  final Color plankFace;

  static KallaxWoodColors fromThemeName(String name) {
    switch (name) {
      case 'lightOak':
        return const KallaxWoodColors(
          frameLight: Color(0xFFC99D68),
          frameDark: Color(0xFF8C663B),
          nicheBack: Color(0xFF2A1E12),
          plankFace: Color(0xFFB88955),
        );
      case 'darkWalnut':
        return const KallaxWoodColors(
          frameLight: Color(0xFF5C3A26),
          frameDark: Color(0xFF24150E),
          nicheBack: Color(0xFF120B07),
          plankFace: Color(0xFF6B4430),
        );
      case 'anthracite':
        return const KallaxWoodColors(
          frameLight: Color(0xFF3F3F46),
          frameDark: Color(0xFF1F1F23),
          nicheBack: Color(0xFF101012),
          plankFace: Color(0xFF4A4A52),
        );
      default: // rustic → noyer foncé mat
        return const KallaxWoodColors(
          frameLight: Color(0xFF6A422C),
          frameDark: Color(0xFF2A1810),
          nicheBack: Color(0xFF140C08),
          plankFace: Color(0xFF7A4E34),
        );
    }
  }

  static KallaxWoodColors fromRgb({
    required Color frameLight,
    required Color frameDark,
    required Color back,
  }) =>
      KallaxWoodColors(
        frameLight: frameLight,
        frameDark: frameDark,
        nicheBack: back,
        plankFace: Color.lerp(frameLight, frameDark, 0.25)!,
      );
}

/// Grille Kallax : cases **strictement carrées**, bords nets, ombre intérieure.
///
/// Sur mobile (pages 2×4 / 4×4), [lockToReferenceGrid] force la taille de case
/// d’une grille 4×4 de référence pour que Gauche/Centre/Droite aient la même
/// dimension de niche (grille centrée, jamais étirée).
class KallaxSquareGrid extends StatelessWidget {
  const KallaxSquareGrid({
    super.key,
    required this.cols,
    required this.rows,
    required this.wood,
    required this.cellBuilder,
    this.plank = 5.0,
    this.outerPad = 7.0,
    this.lockToReferenceGrid = false,
    this.referenceCols = 4,
    this.referenceRows = 4,
    this.outerRadius = 4.0,
  });

  final int cols;
  final int rows;
  final KallaxWoodColors wood;
  final Widget Function(BuildContext context, int row, int col) cellBuilder;
  final double plank;
  final double outerPad;
  final bool lockToReferenceGrid;
  final int referenceCols;
  final int referenceRows;
  final double outerRadius;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final availW = math.max(0.0, constraints.maxWidth - outerPad * 2);
        final availH = math.max(0.0, constraints.maxHeight - outerPad * 2);
        final refC = lockToReferenceGrid ? referenceCols : cols;
        final refR = lockToReferenceGrid ? referenceRows : rows;
        final cellW = (availW - plank * (refC - 1)) / refC;
        final cellH = (availH - plank * (refR - 1)) / refR;
        final cell = math.max(8.0, math.min(cellW, cellH));
        final gridW = cell * cols + plank * (cols - 1);
        final gridH = cell * rows + plank * (rows - 1);

        return Center(
          child: SizedBox(
            width: gridW + outerPad * 2,
            height: gridH + outerPad * 2,
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(outerRadius),
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    wood.plankFace,
                    wood.frameLight,
                    wood.frameDark,
                  ],
                  stops: const [0.0, 0.45, 1.0],
                ),
                border: Border.all(
                  color: Colors.black.withValues(alpha: 0.55),
                  width: 1.2,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.45),
                    blurRadius: 14,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: Padding(
                padding: EdgeInsets.all(outerPad),
                child: Column(
                  children: [
                    for (var r = 0; r < rows; r++) ...[
                      if (r > 0)
                        SizedBox(
                          height: plank,
                          child: ColoredBox(color: wood.plankFace),
                        ),
                      SizedBox(
                        height: cell,
                        child: Row(
                          children: [
                            for (var c = 0; c < cols; c++) ...[
                              if (c > 0)
                                SizedBox(
                                  width: plank,
                                  child: ColoredBox(color: wood.plankFace),
                                ),
                              SizedBox(
                                width: cell,
                                height: cell,
                                child: cellBuilder(context, r, c),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Niche carrée creusée : fond sombre + ombres intérieures haut/côtés.
class KallaxNiche extends StatelessWidget {
  const KallaxNiche({
    super.key,
    required this.wood,
    required this.child,
    this.highlighted = false,
    this.hot = false,
    this.highlightColor = const Color(0xFFF59E0B),
    this.cornerRadius = 1.5,
  });

  final KallaxWoodColors wood;
  final Widget child;
  final bool highlighted;
  final bool hot;
  final Color highlightColor;
  final double cornerRadius;

  @override
  Widget build(BuildContext context) {
    final rim = hot || highlighted;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: wood.nicheBack,
        borderRadius: BorderRadius.circular(cornerRadius),
        border: Border.all(
          color: rim
              ? highlightColor
              : Colors.black.withValues(alpha: 0.65),
          width: rim ? 1.6 : 1,
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(cornerRadius),
        child: Stack(
          fit: StackFit.expand,
          children: [
            // Ombre intérieure haut
            const Positioned(
              left: 0,
              right: 0,
              top: 0,
              height: 14,
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Color(0xA3000000),
                        Color(0x00000000),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            // Ombre intérieure gauche
            const Positioned(
              left: 0,
              top: 0,
              bottom: 0,
              width: 10,
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.centerLeft,
                      end: Alignment.centerRight,
                      colors: [
                        Color(0x73000000),
                        Color(0x00000000),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            // Ombre intérieure droite
            const Positioned(
              right: 0,
              top: 0,
              bottom: 0,
              width: 8,
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.centerRight,
                      end: Alignment.centerLeft,
                      colors: [
                        Color(0x59000000),
                        Color(0x00000000),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            // Planche basse (légère)
            Positioned(
              left: 1,
              right: 1,
              bottom: 0,
              height: 4,
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        wood.plankFace.withValues(alpha: 0.0),
                        wood.plankFace.withValues(alpha: 0.55),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(3, 4, 3, 3),
              child: child,
            ),
          ],
        ),
      ),
    );
  }
}

/// Portes fermées de l’armoire (état compact mobile).
class KallaxClosedDoors extends StatelessWidget {
  const KallaxClosedDoors({
    super.key,
    required this.wood,
    required this.openProgress,
    required this.badgeLabel,
    this.onTap,
  });

  final KallaxWoodColors wood;
  final double openProgress; // 0 = fermé, 1 = ouvert
  final String badgeLabel;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final slide = openProgress.clamp(0.0, 1.0);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: slide > 0.05 ? null : onTap,
      child: LayoutBuilder(
        builder: (context, box) {
          final w = box.maxWidth;
          final h = box.maxHeight;
          final doorW = w * 0.5;
          return ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: Stack(
              fit: StackFit.expand,
              children: [
                ColoredBox(color: wood.frameDark),
                // Porte gauche
                Positioned(
                  left: -doorW * slide,
                  top: 0,
                  bottom: 0,
                  width: doorW,
                  child: _doorLeaf(
                    wood: wood,
                    hingeRight: true,
                  ),
                ),
                // Porte droite
                Positioned(
                  right: -doorW * slide,
                  top: 0,
                  bottom: 0,
                  width: doorW,
                  child: _doorLeaf(
                    wood: wood,
                    hingeRight: false,
                  ),
                ),
                if (badgeLabel.isNotEmpty && slide < 0.85)
                  IgnorePointer(
                    child: Opacity(
                      opacity: (1 - slide * 1.2).clamp(0.0, 1.0),
                      child: Center(
                        child: Container(
                          margin: const EdgeInsets.symmetric(horizontal: 20),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xE6111114),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: const Color(0xFFF59E0B)
                                  .withValues(alpha: 0.45),
                            ),
                          ),
                          child: Text(
                            badgeLabel,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: Color(0xFFF4F4F5),
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              height: 1.25,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                // Poignées (disparaissent à l’ouverture)
                if (slide < 0.5) ...[
                  Positioned(
                    left: doorW - 14 - doorW * slide,
                    top: h * 0.5 - 10,
                    child: Opacity(
                      opacity: (1 - slide * 2).clamp(0.0, 1.0),
                      child: _brassHandle(),
                    ),
                  ),
                  Positioned(
                    right: doorW - 14 - doorW * slide,
                    top: h * 0.5 - 10,
                    child: Opacity(
                      opacity: (1 - slide * 2).clamp(0.0, 1.0),
                      child: _brassHandle(),
                    ),
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }

  static Widget _brassHandle() {
    return Container(
      width: 8,
      height: 20,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(3),
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFE8C878), Color(0xFFB8860B), Color(0xFF8B6914)],
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.4),
            blurRadius: 2,
            offset: const Offset(0, 1),
          ),
        ],
      ),
    );
  }

  static Widget _doorLeaf({
    required KallaxWoodColors wood,
    required bool hingeRight,
  }) {
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: hingeRight ? Alignment.centerRight : Alignment.centerLeft,
          end: hingeRight ? Alignment.centerLeft : Alignment.centerRight,
          colors: [
            wood.frameDark,
            wood.frameLight,
            wood.plankFace,
          ],
        ),
        border: Border(
          left: hingeRight
              ? BorderSide.none
              : BorderSide(color: Colors.black.withValues(alpha: 0.35)),
          right: hingeRight
              ? BorderSide(color: Colors.black.withValues(alpha: 0.35))
              : BorderSide.none,
        ),
      ),
      child: CustomPaint(
        painter: _DoorGrainPainter(hingeRight: hingeRight),
      ),
    );
  }
}

class _DoorGrainPainter extends CustomPainter {
  _DoorGrainPainter({required this.hingeRight});
  final bool hingeRight;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0x14000000)
      ..strokeWidth = 1;
    final step = 7.0;
    for (var x = 4.0; x < size.width - 2; x += step) {
      canvas.drawLine(Offset(x, 4), Offset(x, size.height - 4), paint);
    }
    // Jointure centrale légère
    final edgeX = hingeRight ? size.width - 1.0 : 1.0;
    canvas.drawLine(
      Offset(edgeX, 0),
      Offset(edgeX, size.height),
      Paint()
        ..color = const Color(0x66000000)
        ..strokeWidth = 1.5,
    );
  }

  @override
  bool shouldRepaint(covariant _DoorGrainPainter old) =>
      old.hingeRight != hingeRight;
}
