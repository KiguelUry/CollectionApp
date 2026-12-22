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
    final deep = Color.lerp(color, Colors.black, 0.42)!;
    final mid = Color.lerp(color, const Color(0xFF1A1A20), 0.18)!;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Ink(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.32),
                blurRadius: 14,
                offset: const Offset(0, 7),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Row(
              children: [
                _BinderSpine(color: deep),
                Expanded(
                  child: CustomPaint(
                    painter: _CoverTexturePainter(
                      base: mid,
                      accent: color,
                    ),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(10, 10, 10, 10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Icon(
                                subcategory.icon,
                                color: Colors.white,
                                size: 18,
                              ),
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
                          Expanded(
                            child: _Fan(urls: featuredImageUrls),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            '$owned carte${owned == 1 ? '' : 's'}'
                            '${wishlist > 0 ? ' · $wishlist en wishlist' : ''}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.9),
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _BinderSpine extends StatelessWidget {
  final Color color;

  const _BinderSpine({required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 18,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [
            Color.lerp(color, Colors.black, 0.25)!,
            color,
            Color.lerp(color, Colors.white, 0.08)!,
          ],
        ),
        border: Border(
          right: BorderSide(color: Colors.black.withValues(alpha: 0.28)),
        ),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          for (var i = 0; i < 5; i++)
            Container(
              width: 9,
              height: 9,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    Colors.white.withValues(alpha: 0.55),
                    Colors.black.withValues(alpha: 0.35),
                  ],
                ),
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.28),
                  width: 0.8,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _CoverTexturePainter extends CustomPainter {
  final Color base;
  final Color accent;

  const _CoverTexturePainter({required this.base, required this.accent});

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final fill = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Color.lerp(accent, Colors.white, 0.08)!,
          base,
          Color.lerp(base, Colors.black, 0.35)!,
        ],
      ).createShader(rect);
    canvas.drawRect(rect, fill);

    final grain = Paint()
      ..color = Colors.white.withValues(alpha: 0.035)
      ..strokeWidth = 1;
    for (var y = 0.0; y < size.height; y += 5) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y + 1.2), grain);
    }
    final hatch = Paint()
      ..color = Colors.black.withValues(alpha: 0.06)
      ..strokeWidth = 1;
    for (var x = -size.height; x < size.width; x += 9) {
      canvas.drawLine(Offset(x, 0), Offset(x + size.height, size.height), hatch);
    }
  }

  @override
  bool shouldRepaint(covariant _CoverTexturePainter oldDelegate) =>
      oldDelegate.base != base || oldDelegate.accent != accent;
}

class _Fan extends StatelessWidget {
  final List<String> urls;

  const _Fan({required this.urls});

  @override
  Widget build(BuildContext context) {
    if (urls.isEmpty) {
      return Center(
        child: Icon(
          Icons.style,
          color: Colors.white.withValues(alpha: 0.35),
          size: 36,
        ),
      );
    }
    final shown = urls.take(3).toList();
    return LayoutBuilder(
      builder: (context, constraints) {
        final n = shown.length;
        final spread = n <= 1 ? 0.0 : 16.0;
        // Marge pour la rotation ±0.10 rad afin de rester dans la couverture.
        final rotPad = n <= 1 ? 2.0 : 10.0;
        final maxW = math.max(
          8.0,
          constraints.maxWidth - spread * (n - 1) - rotPad,
        );
        final maxH = math.max(8.0, constraints.maxHeight - rotPad);
        var cardW = math.min(maxW, maxH * 63 / 88);
        var cardH = cardW * 88 / 63;
        if (cardH > maxH) {
          cardH = maxH;
          cardW = cardH * 63 / 88;
        }
        return Center(
          child: SizedBox(
            width: math.min(
              constraints.maxWidth,
              cardW + spread * (n - 1) + rotPad,
            ),
            height: math.min(constraints.maxHeight, cardH + rotPad),
            child: Stack(
              alignment: Alignment.center,
              clipBehavior: Clip.hardEdge,
              children: [
                for (var i = 0; i < n; i++)
                  Transform.translate(
                    offset: Offset((i - (n - 1) / 2) * spread, 0),
                    child: Transform.rotate(
                      angle: (i - (n - 1) / 2) * 0.10,
                      child: SizedBox(
                        width: cardW,
                        height: cardH,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(4),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.35),
                                blurRadius: 6,
                                offset: const Offset(0, 2),
                              ),
                            ],
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(4),
                            child: BggNetworkImage(
                              url: shown[i],
                              fit: BoxFit.cover,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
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
