import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../bgg_network_image.dart';

/// Pile de cartes d'une couverture : la première devant, les autres qui
/// dépassent ; [fanned] les ouvre en éventail.
class TcgCardStack extends StatelessWidget {
  /// Par priorité : la première est au premier plan.
  final List<String> urls;
  final bool fanned;

  const TcgCardStack({super.key, required this.urls, this.fanned = false});

  /// Place de chaque carte : la première au centre, les suivantes alternent.
  static const _slots = [0, -1, 1, -2, 2];

  @override
  Widget build(BuildContext context) {
    final n = math.min(urls.length, _slots.length);
    if (n == 0) {
      return Center(
        child: Icon(
          Icons.style,
          color: Colors.white.withValues(alpha: 0.35),
          size: 36,
        ),
      );
    }
    final reduce = MediaQuery.disableAnimationsOf(context);
    final mean = _slots.take(n).fold<int>(0, (a, b) => a + b) / n;

    return LayoutBuilder(
      builder: (context, constraints) {
        final maxW = constraints.maxWidth;
        final maxH = constraints.maxHeight;
        final restW = math.max(
          8.0,
          math.min(maxW * (n > 1 ? 0.8 : 0.94), maxH * 0.94 * 63 / 88),
        );
        final fanW = math.min(restW, math.max(8.0, maxW / (1 + 0.46 * (n - 1))));

        return TweenAnimationBuilder<double>(
          tween: Tween(end: fanned && n > 1 ? 1 : 0),
          duration: reduce ? Duration.zero : const Duration(milliseconds: 260),
          curve: Curves.easeOutCubic,
          builder: (context, t, _) {
            final w = restW + (fanW - restW) * t;
            final h = w * 88 / 63;
            return Stack(
              alignment: Alignment.center,
              clipBehavior: Clip.none,
              children: [
                // Dernière d'abord : la première reste au-dessus.
                for (var i = n - 1; i >= 0; i--)
                  _card(
                    index: i,
                    width: w,
                    height: h,
                    slot: _slots[i] - mean * t,
                    t: t,
                  ),
              ],
            );
          },
        );
      },
    );
  }

  Widget _card({
    required int index,
    required double width,
    required double height,
    required double slot,
    required double t,
  }) {
    final dx = slot * width * (0.06 + 0.19 * t);
    final dy = slot.abs() * (2 + width * 0.04 * t);
    final angle = slot * (0.045 + 0.095 * t);
    // Au repos, les cartes du dessous sont un peu assombries.
    final shade = index == 0 ? 0.0 : 0.3 - 0.26 * t;

    return Transform.translate(
      offset: Offset(dx, dy),
      child: Transform.rotate(
        angle: angle,
        alignment: Alignment.bottomCenter,
        child: Container(
          key: ValueKey('stack_card_$index'),
          width: width,
          height: height,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(6),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.42),
                blurRadius: 8,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: Stack(
              fit: StackFit.expand,
              children: [
                BggNetworkImage(url: urls[index], fit: BoxFit.cover),
                if (shade > 0)
                  IgnorePointer(
                    child: ColoredBox(
                      color: Colors.black.withValues(alpha: shade),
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
