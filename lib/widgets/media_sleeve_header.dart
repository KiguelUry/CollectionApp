import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models/category_metadata.dart';
import 'bgg_network_image.dart';

/// Header fiche album : pochette + disque (vinyle ou CD) qui sort / tourne.
class MediaSleeveHeader extends StatefulWidget {
  final String? imageUrl;
  final String title;
  final Color accent;
  final String heroTag;
  final MediaFormat format;
  final VoidCallback? onCoverTap;

  const MediaSleeveHeader({
    super.key,
    required this.imageUrl,
    required this.title,
    required this.accent,
    required this.heroTag,
    this.format = MediaFormat.vinyl,
    this.onCoverTap,
  });

  @override
  State<MediaSleeveHeader> createState() => _MediaSleeveHeaderState();
}

class _MediaSleeveHeaderState extends State<MediaSleeveHeader>
    with TickerProviderStateMixin {
  late final AnimationController _slide;
  late final AnimationController _spin;
  late final Animation<double> _slideAnim;

  bool get _isVinyl => widget.format == MediaFormat.vinyl;
  bool get _isCassette => widget.format == MediaFormat.cassette;

  @override
  void initState() {
    super.initState();
    _slide = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    _spin = AnimationController(
      vsync: this,
      duration: Duration(seconds: _isVinyl ? 10 : 6),
    );
    _slideAnim = CurvedAnimation(parent: _slide, curve: Curves.easeOutCubic);
    _slide.forward().then((_) {
      if (mounted && !_isCassette) _spin.repeat();
    });
  }

  @override
  void dispose() {
    _slide.dispose();
    _spin.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final url = widget.imageUrl;
    final wide = MediaQuery.sizeOf(context).width >= 720;
    final coverSize = wide ? 210.0 : 180.0;
    final discSize = _isCassette
        ? coverSize * 0.72
        : (_isVinyl ? coverSize * 0.96 : coverSize * 0.88);

    return ColoredBox(
      color: Colors.black,
      child: Stack(
        fit: StackFit.expand,
        children: [
          // Composition centrée : pochette + disque qui sort à droite.
          Center(
            child: SizedBox(
              width: coverSize + discSize * 0.55,
              height: coverSize + 16,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  if (!_isCassette)
                    AnimatedBuilder(
                      animation: Listenable.merge([_slideAnim, _spin]),
                      builder: (context, _) {
                        final t = _slideAnim.value;
                        // Sortie un peu plus pour voir le label central.
                        final dx = coverSize * (0.34 + 0.24 * t);
                        return Positioned(
                          left: dx,
                          top: (coverSize - discSize) / 2,
                          child: Transform.rotate(
                            // Tour complet → pas de reset visible à 180°.
                            angle: _spin.value * 2 * math.pi,
                            child: _DiscFace(
                              size: discSize,
                              imageUrl: url,
                              accent: widget.accent,
                              format: widget.format,
                            ),
                          ),
                        );
                      },
                    ),
                  Positioned(
                    left: 0,
                    top: 0,
                    child: MouseRegion(
                      cursor: SystemMouseCursors.click,
                      child: GestureDetector(
                      onTap: widget.onCoverTap,
                      child: Hero(
                        tag: widget.heroTag,
                        child: Material(
                          elevation: 10,
                          borderRadius: BorderRadius.circular(6),
                          clipBehavior: Clip.antiAlias,
                          child: SizedBox(
                            width: coverSize,
                            height: coverSize,
                            child: url != null && url.isNotEmpty
                                ? BggNetworkImage(
                                    url: url,
                                    width: coverSize,
                                    height: coverSize,
                                    fit: BoxFit.cover,
                                    largeSource: true,
                                  )
                                : ColoredBox(
                                    color: widget.accent.withValues(alpha: 0.35),
                                    child: Icon(
                                      Icons.album_rounded,
                                      size: 64,
                                      color: widget.accent,
                                    ),
                                  ),
                          ),
                        ),
                      ),
                    ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Colors.transparent, Colors.black54],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DiscFace extends StatelessWidget {
  final double size;
  final String? imageUrl;
  final Color accent;
  final MediaFormat format;

  const _DiscFace({
    required this.size,
    required this.imageUrl,
    required this.accent,
    required this.format,
  });

  bool get _vinyl => format == MediaFormat.vinyl;

  @override
  Widget build(BuildContext context) {
    // Artwork seulement sur le label central → évite « trou dans le nez »
    // et les coins blancs du « ? ».
    final labelRatio = _vinyl ? 0.34 : 0.30;
    final labelSize = size * labelRatio;

    return SizedBox(
      width: size,
      height: size,
      child: ClipOval(
        child: Stack(
          fit: StackFit.expand,
          children: [
            CustomPaint(
              painter: _vinyl
                  ? _VinylBodyPainter(accent: accent)
                  : _CdBodyPainter(accent: accent),
            ),
            Center(
              child: ClipOval(
                child: SizedBox(
                  width: labelSize,
                  height: labelSize,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      if (imageUrl != null && imageUrl!.isNotEmpty)
                        BggNetworkImage(
                          url: imageUrl!,
                          width: labelSize,
                          height: labelSize,
                          fit: BoxFit.cover,
                          largeSource: true,
                        )
                      else
                        ColoredBox(color: accent.withValues(alpha: 0.8)),
                      // Petit trou / spindle.
                      Center(
                        child: Container(
                          width: labelSize * 0.22,
                          height: labelSize * 0.22,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: _vinyl
                                ? const Color(0xFF0A0A0A)
                                : const Color(0xFFE8EEF2),
                            border: Border.all(
                              color: Colors.black38,
                              width: 1,
                            ),
                          ),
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
    );
  }
}

class _VinylBodyPainter extends CustomPainter {
  final Color accent;

  _VinylBodyPainter({required this.accent});

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2);
    final r = size.width / 2;
    final disc = Paint()
      ..shader = RadialGradient(
        colors: const [
          Color(0xFF222222),
          Color(0xFF0E0E0E),
          Color(0xFF1A1A1A),
        ],
        stops: const [0.2, 0.65, 1],
      ).createShader(Rect.fromCircle(center: c, radius: r));
    canvas.drawCircle(c, r, disc);

    final groove = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = Colors.white.withValues(alpha: 0.07);
    for (var i = 3; i < 15; i++) {
      canvas.drawCircle(c, r * (0.38 + i * 0.04), groove);
    }

    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..color = accent.withValues(alpha: 0.4);
    canvas.drawCircle(c, r - 1.5, ring);
  }

  @override
  bool shouldRepaint(covariant _VinylBodyPainter oldDelegate) =>
      oldDelegate.accent != accent;
}

class _CdBodyPainter extends CustomPainter {
  final Color accent;

  _CdBodyPainter({required this.accent});

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2);
    final r = size.width / 2;
    final disc = Paint()
      ..shader = SweepGradient(
        colors: [
          const Color(0xFFD7DCE2),
          const Color(0xFF9BB8D0),
          const Color(0xFFE8C4D8),
          const Color(0xFFB8D4C8),
          const Color(0xFFD7DCE2),
        ],
      ).createShader(Rect.fromCircle(center: c, radius: r));
    canvas.drawCircle(c, r, disc);

    final gloss = Paint()
      ..shader = RadialGradient(
        colors: [
          Colors.white.withValues(alpha: 0.35),
          Colors.transparent,
        ],
      ).createShader(Rect.fromCircle(center: c, radius: r));
    canvas.drawCircle(c, r, gloss);

    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..color = accent.withValues(alpha: 0.45);
    canvas.drawCircle(c, r - 1.5, ring);
  }

  @override
  bool shouldRepaint(covariant _CdBodyPainter oldDelegate) =>
      oldDelegate.accent != accent;
}
