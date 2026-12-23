import 'package:flutter/material.dart';

import '../../models/collection_item.dart';
import '../../services/vinyl_wall_service.dart';
import '../../utils/media_catalog_clean.dart';
import '../collection_cover_image.dart';

String vinylArtist(CollectionItem item) =>
    cleanDiscogsArtistName(item.metadata?['artist']?.toString() ?? '');

/// Clou, ficelle, pochette encadrée et disque noir qui dépasse.
///
/// Sans [item] : crochet vide (invitation à accrocher).
class VinylHookFrame extends StatelessWidget {
  const VinylHookFrame({
    super.key,
    required this.sleeve,
    this.item,
    this.tilt = 0,
    this.peek = false,
    this.lifted = false,
    this.highlighted = false,
  });

  final CollectionItem? item;
  final double sleeve;

  /// Degrés ; la pochette pivote autour du clou.
  final double tilt;

  /// Le disque sort un peu plus (survol).
  final bool peek;

  /// En cours de déplacement : ombre plus profonde.
  final bool lifted;
  final bool highlighted;

  /// Position du cadre dans la boîte de [VinylWallGeometry.boxFor].
  static Rect frameRect(double sleeve) =>
      Rect.fromLTWH(sleeve * 0.10, sleeve * 0.24, sleeve, sleeve);

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final box = VinylWallGeometry.boxFor(sleeve);
    final frame = frameRect(sleeve);
    final nail = Offset(frame.center.dx, 7);
    final still = MediaQuery.disableAnimationsOf(context);
    final duration =
        still ? Duration.zero : const Duration(milliseconds: 220);
    final discSize = sleeve * 0.92;

    return SizedBox.fromSize(
      size: box,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: Transform.rotate(
              angle: tilt * 3.1415926535 / 180,
              origin: nail - box.center(Offset.zero),
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned.fill(
                    child: CustomPaint(
                      painter: _StringPainter(
                        nail: nail,
                        frame: frame,
                        color: scheme.onSurfaceVariant.withValues(alpha: 0.75),
                      ),
                    ),
                  ),
                  if (item != null)
                    AnimatedPositioned(
                      duration: duration,
                      curve: Curves.easeOutCubic,
                      left: frame.right -
                          discSize +
                          sleeve * (peek ? 0.22 : 0.14),
                      top: frame.top + (sleeve - discSize) / 2,
                      width: discSize,
                      height: discSize,
                      child: CustomPaint(
                        painter: _PeekDiscPainter(label: scheme.primary),
                      ),
                    ),
                  Positioned.fromRect(
                    rect: frame,
                    child: item == null
                        ? _EmptySleeve(highlighted: highlighted)
                        : _FramedSleeve(
                            item: item!,
                            sleeve: sleeve,
                            lifted: lifted,
                            highlighted: highlighted,
                            duration: duration,
                          ),
                  ),
                ],
              ),
            ),
          ),
          Positioned(
            left: nail.dx - 6,
            top: nail.dy - 6,
            child: const _Nail(),
          ),
        ],
      ),
    );
  }
}

class _FramedSleeve extends StatelessWidget {
  const _FramedSleeve({
    required this.item,
    required this.sleeve,
    required this.lifted,
    required this.highlighted,
    required this.duration,
  });

  final CollectionItem item;
  final double sleeve;
  final bool lifted;
  final bool highlighted;
  final Duration duration;

  @override
  Widget build(BuildContext context) {
    final border = (sleeve * 0.045).clamp(4.0, 8.0);
    final inner = sleeve - border * 2;
    final url = item.imageUrl?.trim() ?? '';
    final fallback = _TitleSleeve(item: item);

    return AnimatedContainer(
      duration: duration,
      padding: EdgeInsets.all(border),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(4),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF5A4636), Color(0xFF241B14)],
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: lifted ? 0.55 : 0.42),
            blurRadius: lifted ? 30 : 16,
            spreadRadius: lifted ? 2 : 0,
            offset: lifted ? const Offset(10, 20) : const Offset(5, 10),
          ),
        ],
      ),
      foregroundDecoration: BoxDecoration(
        borderRadius: BorderRadius.circular(4),
        border: Border.all(
          color: highlighted
              ? Theme.of(context).colorScheme.primary
              : Colors.white.withValues(alpha: 0.14),
          width: highlighted ? 2.5 : 1,
        ),
      ),
      child: url.isEmpty
          ? fallback
          : CollectionCoverImage(
              url: url,
              width: inner,
              height: inner,
              fit: BoxFit.cover,
              placeholder: fallback,
            ),
    );
  }
}

/// Pochette « typographique » quand l'album n'a pas de visuel.
class _TitleSleeve extends StatelessWidget {
  const _TitleSleeve({required this.item});

  final CollectionItem item;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: const Color(0xFF26312F),
      child: Padding(
        padding: const EdgeInsets.all(6),
        child: Center(
          child: Text(
            item.title,
            textAlign: TextAlign.center,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 12,
              fontWeight: FontWeight.w800,
              height: 1.15,
            ),
          ),
        ),
      ),
    );
  }
}

class _EmptySleeve extends StatelessWidget {
  const _EmptySleeve({required this.highlighted});

  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = highlighted ? scheme.primary : scheme.onSurfaceVariant;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withValues(alpha: 0.6), width: 1.5),
      ),
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(6),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Column(
              children: [
                Icon(Icons.add_rounded, color: color, size: 30),
                const SizedBox(height: 4),
                Text(
                  'Accrochez votre\npremier vinyle',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: color,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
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

class _Nail extends StatelessWidget {
  const _Nail();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 12,
      height: 12,
      decoration: const BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(
          center: Alignment(-0.4, -0.4),
          colors: [Color(0xFFF4F4F4), Color(0xFF8D9096), Color(0xFF45474D)],
        ),
        boxShadow: [
          BoxShadow(
            color: Color(0x80000000),
            blurRadius: 4,
            offset: Offset(2, 3),
          ),
        ],
      ),
    );
  }
}

class _StringPainter extends CustomPainter {
  _StringPainter({
    required this.nail,
    required this.frame,
    required this.color,
  });

  final Offset nail;
  final Rect frame;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..color = color;
    final inset = frame.width * 0.18;
    canvas.drawPath(
      Path()
        ..moveTo(frame.left + inset, frame.top + 2)
        ..lineTo(nail.dx, nail.dy)
        ..lineTo(frame.right - inset, frame.top + 2),
      paint,
    );
  }

  @override
  bool? hitTest(Offset position) => false;

  @override
  bool shouldRepaint(covariant _StringPainter old) =>
      old.nail != nail || old.frame != frame || old.color != color;
}

class _PeekDiscPainter extends CustomPainter {
  _PeekDiscPainter({required this.label});

  final Color label;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2;
    canvas.drawCircle(c, r, Paint()..color = const Color(0xFF111111));
    final groove = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = Colors.white.withValues(alpha: 0.09);
    for (var i = 8; i <= 15; i++) {
      canvas.drawCircle(c, r * i / 16, groove);
    }
    canvas.drawCircle(c, r * 0.34, Paint()..color = label);
    canvas.drawCircle(
      c,
      r - 0.5,
      Paint()
        ..style = PaintingStyle.stroke
        ..color = Colors.white.withValues(alpha: 0.28),
    );
  }

  @override
  bool shouldRepaint(covariant _PeekDiscPainter old) => old.label != label;
}
