import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../models/card_subcategory.dart';
import '../bgg_network_image.dart';

/// Couverture de classeur TCG (tranche, éventail de cartes, compteurs).
class TcgBinderCover extends StatelessWidget {
  final CardSubcategory subcategory;
  final int owned;
  final int wishlist;
  final List<String> featuredImageUrls;
  final VoidCallback onTap;

  const TcgBinderCover({
    super.key,
    required this.subcategory,
    required this.owned,
    required this.wishlist,
    required this.featuredImageUrls,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final color = subcategory.color;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Ink(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                color.withValues(alpha: 0.92),
                const Color(0xFF16161B),
              ],
            ),
            border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.28),
                blurRadius: 12,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Row(
            children: [
              Container(
                width: 14,
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.28),
                  borderRadius: const BorderRadius.horizontal(
                    left: Radius.circular(14),
                  ),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    for (var i = 0; i < 4; i++)
                      Container(
                        width: 6,
                        height: 6,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.35),
                          shape: BoxShape.circle,
                        ),
                      ),
                  ],
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(10, 10, 10, 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(subcategory.icon, color: Colors.white, size: 18),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              subcategory.label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w800,
                                fontSize: 13,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Expanded(child: _Fan(urls: featuredImageUrls, color: color)),
                      const SizedBox(height: 8),
                      Text(
                        '$owned carte${owned > 1 ? 's' : ''}'
                        '${wishlist > 0 ? ' · $wishlist en wishlist' : ''}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.86),
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Fan extends StatelessWidget {
  final List<String> urls;
  final Color color;

  const _Fan({required this.urls, required this.color});

  @override
  Widget build(BuildContext context) {
    if (urls.isEmpty) {
      return Center(
        child: Icon(Icons.style, color: Colors.white.withValues(alpha: 0.35), size: 36),
      );
    }
    final shown = urls.take(4).toList();
    return LayoutBuilder(
      builder: (context, constraints) {
        final h = constraints.maxHeight;
        final w = h * 63 / 88;
        return Stack(
          alignment: Alignment.center,
          children: [
            for (var i = 0; i < shown.length; i++)
              Transform.translate(
                offset: Offset((i - (shown.length - 1) / 2) * 16, 0),
                child: Transform.rotate(
                  angle: (i - (shown.length - 1) / 2) * 0.12,
                  child: SizedBox(
                    width: w.clamp(36, 72),
                    height: h,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: BggNetworkImage(url: shown[i], fit: BoxFit.cover),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

/// Ouvre la couverture du classeur puis affiche [page] (~320 ms).
Future<void> openTcgBinderWithAnimation({
  required BuildContext context,
  required CardSubcategory subcategory,
  required Widget page,
}) {
  final reduce = MediaQuery.disableAnimationsOf(context);
  return Navigator.of(context).push(
    PageRouteBuilder<void>(
      transitionDuration:
          reduce ? Duration.zero : const Duration(milliseconds: 320),
      reverseTransitionDuration:
          reduce ? Duration.zero : const Duration(milliseconds: 220),
      pageBuilder: (_, _, _) => page,
      transitionsBuilder: (context, animation, _, child) {
        if (reduce || MediaQuery.disableAnimationsOf(context)) return child;
        final t = Curves.easeInOut.transform(animation.value);
        final angle = (1 - t) * (math.pi / 2.1);
        return Stack(
          fit: StackFit.expand,
          children: [
            Opacity(opacity: t, child: child),
            if (t < 1)
              IgnorePointer(
                child: Center(
                  child: Transform(
                    alignment: Alignment.centerLeft,
                    transform: Matrix4.identity()
                      ..setEntry(3, 2, 0.0014)
                      ..rotateY(-angle),
                    child: Opacity(
                      opacity: (1 - t).clamp(0, 1),
                      child: SizedBox(
                        width: 220,
                        height: 280,
                        child: TcgBinderCover(
                          subcategory: subcategory,
                          owned: 0,
                          wishlist: 0,
                          featuredImageUrls: const [],
                          onTap: () {},
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    ),
  );
}
