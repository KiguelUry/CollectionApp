import 'package:flutter/material.dart';

import '../services/image_edge_color_cache.dart';
import 'bgg_network_image.dart';
import 'boardgame_room_box_format.dart';

/// Boîte 3D en volume (face + côté + bas) pour la table.
/// Jaquette en `BoxFit.contain` sur fond RGB de bord (zéro crop, zéro barre blanche).
class BoardgameRoomTableBox3D extends StatelessWidget {
  const BoardgameRoomTableBox3D({
    super.key,
    required this.title,
    required this.color,
    required this.format,
    this.imageUrl,
    this.width = 120,
    this.isHovered = false,
    this.isSelected = false,
    this.showTitle = false,
    this.stackElevation = 0,
    this.glintOffset = Offset.zero,
    this.goldHalo = false,
    this.childOverlay,
  });

  final String title;
  final Color color;
  final BoxFormat format;
  final String? imageUrl;
  final double width;
  final bool isHovered;
  final bool isSelected;
  final bool showTitle;
  final int stackElevation;
  final Offset glintOffset;
  final bool goldHalo;
  final Widget? childOverlay;

  @override
  Widget build(BuildContext context) {
    // Ratio proche du carré (vraie boîte de jeu), pas carte haute.
    final faceH = width * 1.06;
    final side = (width * format.sideDepthRatio).clamp(8.0, 40.0);
    final bottom = (side * 0.55).clamp(5.0, 20.0);
    final elev = stackElevation.clamp(0, 8);
    final lit = isHovered || isSelected || showTitle;
    final hasImage = imageUrl != null && imageUrl!.isNotEmpty;

    Widget faceArt = hasImage
        ? EdgeTintedCoverPad(
            imageUrl: imageUrl!,
            borderRadius: 6,
            child: BggNetworkImage(
              url: imageUrl!,
              fit: BoxFit.contain,
              boxedCover: false,
            ),
          )
        : ColoredBox(color: color);

    return SizedBox(
      width: width + side,
      height: faceH + bottom + (lit ? 22 : 0),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          if (goldHalo)
            Positioned(
              left: -6,
              top: -6,
              right: side * 0.1,
              bottom: bottom * 0.2,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFFF59E0B).withValues(alpha: 0.45),
                      blurRadius: 18,
                      spreadRadius: 2,
                    ),
                  ],
                ),
              ),
            ),
          Positioned(
            left: 4,
            right: side * 0.2,
            bottom: lit ? 22 : 0,
            height: 10 + elev * 3.0,
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(8),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.48 + elev * 0.06),
                    blurRadius: 14 + elev * 3.5,
                    offset: Offset(2, 7.0 + elev * 2.8),
                  ),
                ],
              ),
            ),
          ),
          Positioned(
            left: 0,
            top: 0,
            width: width,
            height: faceH,
            child: Transform(
              alignment: Alignment.center,
              transform: Matrix4.identity()
                ..setEntry(3, 2, 0.0012)
                ..rotateY(isHovered ? -0.04 : 0.0),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(7),
                  border: Border.all(
                    color: goldHalo
                        ? const Color(0xFFF59E0B)
                        : Colors.white.withValues(alpha: lit ? 0.35 : 0.14),
                    width: goldHalo ? 1.6 : 1,
                  ),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      faceArt,
                      if (isHovered)
                        IgnorePointer(
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment(
                                  -1 + glintOffset.dx * 0.5,
                                  -1,
                                ),
                                end: Alignment(1 + glintOffset.dx * 0.5, 1),
                                colors: [
                                  Colors.transparent,
                                  Colors.white.withValues(alpha: 0.16),
                                  Colors.transparent,
                                ],
                                stops: const [0.3, 0.5, 0.7],
                              ),
                            ),
                          ),
                        ),
                      if (format == BoxFormat.pouch)
                        Positioned(
                          top: 0,
                          left: 0,
                          right: 0,
                          height: 8,
                          child: ColoredBox(
                            color: Color.lerp(color, Colors.black, 0.35)!
                                .withValues(alpha: 0.7),
                          ),
                        ),
                      ?childOverlay,
                    ],
                  ),
                ),
              ),
            ),
          ),
          // Côté latéral
          Positioned(
            left: width - 1,
            top: side * 0.28,
            width: side,
            height: faceH - side * 0.15,
            child: Transform(
              alignment: Alignment.centerLeft,
              transform: Matrix4.identity()
                ..setEntry(3, 2, 0.001)
                ..rotateY(-1.05),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: const BorderRadius.horizontal(
                    right: Radius.circular(3),
                  ),
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Color.lerp(color, Colors.white, 0.12)!,
                      color,
                      Color.lerp(color, Colors.black, 0.35)!,
                    ],
                  ),
                ),
              ),
            ),
          ),
          // Dessous
          Positioned(
            left: side * 0.15,
            top: faceH - 2,
            width: width - side * 0.1,
            height: bottom,
            child: Transform(
              alignment: Alignment.topCenter,
              transform: Matrix4.identity()
                ..setEntry(3, 2, 0.001)
                ..rotateX(1.05),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: const BorderRadius.vertical(
                    bottom: Radius.circular(3),
                  ),
                  color: Color.lerp(color, Colors.black, 0.45),
                ),
              ),
            ),
          ),
          if (lit || showTitle)
            Positioned(
              left: 0,
              right: side,
              bottom: 0,
              child: Center(
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.72),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Color(0xFFF4F4F5),
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
