import 'package:flutter/material.dart';

import 'bgg_network_image.dart';
import 'boardgame_room_box_format.dart';

/// Boîte 3D en volume (face + côté + bas) pour la table.
class BoardgameRoomTableBox3D extends StatelessWidget {
  const BoardgameRoomTableBox3D({
    super.key,
    required this.title,
    required this.color,
    required this.format,
    this.imageUrl,
    this.width = 120,
    this.isHovered = false,
    this.stackElevation = 0,
    this.glintOffset = Offset.zero,
    this.childOverlay,
  });

  final String title;
  final Color color;
  final BoxFormat format;
  final String? imageUrl;
  final double width;
  final bool isHovered;
  final int stackElevation;
  final Offset glintOffset;
  final Widget? childOverlay;

  @override
  Widget build(BuildContext context) {
    final faceH = width * format.faceAspect;
    final side = (width * format.sideDepthRatio).clamp(6.0, 36.0);
    final bottom = (side * 0.55).clamp(4.0, 18.0);
    final elev = stackElevation.clamp(0, 8);

    return SizedBox(
      width: width + side,
      height: faceH + bottom,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          // Ombre portée dynamique selon pile
          Positioned(
            left: 4,
            right: side * 0.2,
            bottom: 0,
            height: 10 + elev * 2.5,
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(8),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.42 + elev * 0.05),
                    blurRadius: 12 + elev * 3.0,
                    offset: Offset(2, 6.0 + elev * 2.5),
                  ),
                ],
              ),
            ),
          ),
          // Face avant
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
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: isHovered ? 0.35 : 0.16),
                    width: 1,
                  ),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(7),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      ColoredBox(color: color),
                      if (imageUrl != null && imageUrl!.isNotEmpty)
                        ClipRRect(
                          borderRadius: BorderRadius.circular(7),
                          child: Transform.scale(
                            scale: 1.06,
                            child: BggNetworkImage(
                              url: imageUrl!,
                              fit: BoxFit.cover,
                              boxedCover: true,
                            ),
                          ),
                        ),
                      // Reflet supérieur
                      Align(
                        alignment: Alignment.topCenter,
                        child: Container(
                          height: faceH * 0.22,
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                Colors.white.withValues(alpha: 0.18),
                                Colors.transparent,
                              ],
                            ),
                          ),
                        ),
                      ),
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
                                  Colors.white.withValues(alpha: 0.2),
                                  Colors.transparent,
                                ],
                                stops: const [0.3, 0.5, 0.7],
                              ),
                            ),
                          ),
                        ),
                      // Bandeau titre
                      Align(
                        alignment: Alignment.bottomCenter,
                        child: Container(
                          width: double.infinity,
                          padding: const EdgeInsets.fromLTRB(6, 10, 6, 5),
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                Colors.transparent,
                                Colors.black.withValues(alpha: 0.78),
                              ],
                            ),
                          ),
                          child: Text(
                            title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              height: 1.1,
                            ),
                          ),
                        ),
                      ),
                      if (format == BoxFormat.pouch)
                        Positioned(
                          top: 0,
                          left: 0,
                          right: 0,
                          height: 10,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                colors: [
                                  Color.lerp(color, Colors.black, 0.25)!,
                                  Color.lerp(color, Colors.white, 0.1)!,
                                ],
                              ),
                              border: Border(
                                bottom: BorderSide(
                                  color: Colors.white.withValues(alpha: 0.25),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ?childOverlay,
                    ],
                  ),
                ),
              ),
            ),
          ),
          // Côté latéral droit
          Positioned(
            left: width - 1,
            top: side * 0.35,
            width: side,
            height: faceH - side * 0.2,
            child: Transform(
              alignment: Alignment.centerLeft,
              transform: Matrix4.identity()
                ..setEntry(3, 2, 0.001)
                ..rotateY(-1.05),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: const BorderRadius.horizontal(
                    right: Radius.circular(4),
                  ),
                  gradient: LinearGradient(
                    begin: Alignment.centerLeft,
                    end: Alignment.centerRight,
                    colors: [
                      Color.lerp(color, Colors.black, 0.15)!,
                      Color.lerp(color, Colors.black, 0.45)!,
                    ],
                  ),
                  border: Border.all(
                    color: Colors.black.withValues(alpha: 0.25),
                    width: 0.6,
                  ),
                ),
              ),
            ),
          ),
          // Épaisseur inférieure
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
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Color.lerp(color, Colors.black, 0.35)!,
                      Color.lerp(color, Colors.black, 0.55)!,
                    ],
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
