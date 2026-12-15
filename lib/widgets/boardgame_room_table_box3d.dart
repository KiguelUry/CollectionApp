import 'package:flutter/material.dart';

import 'bgg_network_image.dart';
import 'boardgame_room_box_format.dart';

/// Jaquette premium plate sur la table (plus de faux côtés 3D colorés).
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
    this.cacheWidth = 340,
    this.lightShadow = false,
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
  final int cacheWidth;
  final bool lightShadow;
  final Widget? childOverlay;

  @override
  Widget build(BuildContext context) {
    final faceH = width * 1.05;
    final elev = stackElevation.clamp(0, 8);
    final lit = isHovered || isSelected || showTitle;
    final hasImage = imageUrl != null && imageUrl!.isNotEmpty;
    final lift = lit ? 8.0 : 0.0;

    return SizedBox(
      width: width,
      height: faceH + (lit ? 26 : 10),
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.topCenter,
        children: [
          if (!lightShadow)
            Positioned(
              left: 6,
              right: 6,
              top: faceH - 4 + lift,
              height: 14 + elev * 2.0,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.42 + elev * 0.05),
                      blurRadius: 16 + elev * 2,
                      spreadRadius: 0.5,
                      offset: Offset(0, 6 + elev.toDouble()),
                    ),
                  ],
                ),
              ),
            ),
          if (goldHalo && !lightShadow)
            Positioned(
              left: -5,
              top: lift - 5,
              right: -5,
              height: faceH + 10,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: const Color(0xFFF59E0B).withValues(alpha: 0.55),
                    width: 1.4,
                  ),
                ),
              ),
            ),
          AnimatedPositioned(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOutCubic,
            left: 0,
            top: lift,
            width: width,
            height: faceH,
            child: AnimatedScale(
              duration: const Duration(milliseconds: 180),
              scale: lit ? 1.04 : 1.0,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  boxShadow: lightShadow
                      ? [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.28),
                            blurRadius: 4,
                            offset: const Offset(0, 2),
                          ),
                        ]
                      : [
                          BoxShadow(
                            color:
                                Colors.black.withValues(alpha: lit ? 0.5 : 0.32),
                            blurRadius: lit ? 18 : 10,
                            offset: Offset(0, lit ? 10 : 5),
                          ),
                        ],
                  border: lightShadow
                      ? Border.all(
                          color: Colors.black.withValues(alpha: 0.35),
                        )
                      : null,
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      ColoredBox(color: color),
                      if (hasImage)
                        BggNetworkImage(
                          url: imageUrl!,
                          fit: BoxFit.contain,
                          boxedCover: true,
                          compact: cacheWidth <= 240,
                          cacheWidth: cacheWidth,
                        )
                      else
                        Center(
                          child: Padding(
                            padding: const EdgeInsets.all(10),
                            child: Text(
                              title,
                              textAlign: TextAlign.center,
                              maxLines: 3,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w700,
                                fontSize: 12,
                              ),
                            ),
                          ),
                        ),
                      // Fine luminous inner rim
                      IgnorePointer(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: goldHalo
                                  ? const Color(0xFFF59E0B)
                                  : Colors.white.withValues(alpha: 0.14),
                              width: goldHalo ? 1.6 : 1.1,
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
                                  -0.8 + glintOffset.dx * 0.4,
                                  -1,
                                ),
                                end: Alignment(0.8 + glintOffset.dx * 0.4, 1),
                                colors: [
                                  Colors.transparent,
                                  Colors.white.withValues(alpha: 0.14),
                                  Colors.transparent,
                                ],
                                stops: const [0.28, 0.5, 0.72],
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
          if (lit)
            Positioned(
              left: 4,
              right: 4,
              bottom: 0,
              child: Center(
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                  decoration: BoxDecoration(
                    color: const Color(0xFF18181E).withValues(alpha: 0.92),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.12),
                    ),
                  ),
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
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
