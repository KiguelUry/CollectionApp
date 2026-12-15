import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Motifs vectoriels pour l’intérieur de boîte (pas de texte générique).
enum BoardgamePieceMotif {
  meeple,
  gem,
  hexTile,
  goldCoin,
  shield,
  card,
  planet,
  bamboo,
  panda,
  boat,
  crab,
  shark,
  berry,
  twig,
  egg,
  bird,
  tileSquare,
  kitten,
  sword,
  star,
  leaf,
  water,
  spice,
  mask,
  castle,
}

class BoardgamePieceSpec {
  const BoardgamePieceSpec(this.motif, this.color);
  final BoardgamePieceMotif motif;
  final Color color;
}

String normalizeGameTitle(String title) =>
    title.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), ' ').trim();

List<BoardgamePieceSpec> pieceKitForGame({
  required String title,
  int? bggId,
  List<String> categories = const [],
  required Color accent,
}) {
  final t = normalizeGameTitle(title);
  List<BoardgamePieceSpec>? kit;

  bool has(String s) => t.contains(s);

  if (has('zenith')) {
    kit = const [
      BoardgamePieceSpec(BoardgamePieceMotif.planet, Color(0xFF38BDF8)),
      BoardgamePieceSpec(BoardgamePieceMotif.planet, Color(0xFFF59E0B)),
      BoardgamePieceSpec(BoardgamePieceMotif.planet, Color(0xFFA78BFA)),
      BoardgamePieceSpec(BoardgamePieceMotif.star, Color(0xFFFDE68A)),
      BoardgamePieceSpec(BoardgamePieceMotif.card, Color(0xFF1D4ED8)),
      BoardgamePieceSpec(BoardgamePieceMotif.goldCoin, Color(0xFFEAB308)),
    ];
  } else if (has('takenoko')) {
    kit = const [
      BoardgamePieceSpec(BoardgamePieceMotif.bamboo, Color(0xFF22C55E)),
      BoardgamePieceSpec(BoardgamePieceMotif.bamboo, Color(0xFFEAB308)),
      BoardgamePieceSpec(BoardgamePieceMotif.bamboo, Color(0xFFEC4899)),
      BoardgamePieceSpec(BoardgamePieceMotif.panda, Color(0xFF111827)),
      BoardgamePieceSpec(BoardgamePieceMotif.meeple, Color(0xFF86EFAC)),
      BoardgamePieceSpec(BoardgamePieceMotif.hexTile, Color(0xFF4ADE80)),
    ];
  } else if (has('everdell')) {
    kit = const [
      BoardgamePieceSpec(BoardgamePieceMotif.berry, Color(0xFFEC4899)),
      BoardgamePieceSpec(BoardgamePieceMotif.twig, Color(0xFF92400E)),
      BoardgamePieceSpec(BoardgamePieceMotif.gem, Color(0xFFF59E0B)),
      BoardgamePieceSpec(BoardgamePieceMotif.hexTile, Color(0xFF64748B)),
      BoardgamePieceSpec(BoardgamePieceMotif.meeple, Color(0xFF10B981)),
      BoardgamePieceSpec(BoardgamePieceMotif.goldCoin, Color(0xFFEAB308)),
    ];
  } else if (has('7 wonders') || has('seven wonders')) {
    kit = const [
      BoardgamePieceSpec(BoardgamePieceMotif.card, Color(0xFF92400E)),
      BoardgamePieceSpec(BoardgamePieceMotif.card, Color(0xFF2563EB)),
      BoardgamePieceSpec(BoardgamePieceMotif.card, Color(0xFF7C3AED)),
      BoardgamePieceSpec(BoardgamePieceMotif.shield, Color(0xFFDC2626)),
      BoardgamePieceSpec(BoardgamePieceMotif.goldCoin, Color(0xFFF59E0B)),
      BoardgamePieceSpec(BoardgamePieceMotif.goldCoin, Color(0xFFD97706)),
    ];
  } else if (has('sea salt')) {
    kit = const [
      BoardgamePieceSpec(BoardgamePieceMotif.boat, Color(0xFF0284C7)),
      BoardgamePieceSpec(BoardgamePieceMotif.crab, Color(0xFFEA580C)),
      BoardgamePieceSpec(BoardgamePieceMotif.shark, Color(0xFF1E3A8A)),
      BoardgamePieceSpec(BoardgamePieceMotif.card, Color(0xFF7C3AED)),
      BoardgamePieceSpec(BoardgamePieceMotif.gem, Color(0xFF0D9488)),
      BoardgamePieceSpec(BoardgamePieceMotif.goldCoin, Color(0xFFF59E0B)),
    ];
  } else if (has('faraway')) {
    kit = const [
      BoardgamePieceSpec(BoardgamePieceMotif.card, Color(0xFF0EA5E9)),
      BoardgamePieceSpec(BoardgamePieceMotif.card, Color(0xFF6366F1)),
      BoardgamePieceSpec(BoardgamePieceMotif.hexTile, Color(0xFF14B8A6)),
      BoardgamePieceSpec(BoardgamePieceMotif.star, Color(0xFFFBBF24)),
      BoardgamePieceSpec(BoardgamePieceMotif.meeple, Color(0xFFF472B6)),
      BoardgamePieceSpec(BoardgamePieceMotif.gem, Color(0xFFA78BFA)),
    ];
  } else if (has('flip 7') || has('flip7')) {
    kit = const [
      BoardgamePieceSpec(BoardgamePieceMotif.card, Color(0xFFEF4444)),
      BoardgamePieceSpec(BoardgamePieceMotif.card, Color(0xFF3B82F6)),
      BoardgamePieceSpec(BoardgamePieceMotif.card, Color(0xFF22C55E)),
      BoardgamePieceSpec(BoardgamePieceMotif.star, Color(0xFFF59E0B)),
      BoardgamePieceSpec(BoardgamePieceMotif.goldCoin, Color(0xFFEAB308)),
      BoardgamePieceSpec(BoardgamePieceMotif.shield, Color(0xFFDC2626)),
    ];
  } else if (has('dune')) {
    kit = const [
      BoardgamePieceSpec(BoardgamePieceMotif.spice, Color(0xFFEA580C)),
      BoardgamePieceSpec(BoardgamePieceMotif.goldCoin, Color(0xFFEAB308)),
      BoardgamePieceSpec(BoardgamePieceMotif.water, Color(0xFF06B6D4)),
      BoardgamePieceSpec(BoardgamePieceMotif.meeple, Color(0xFFDC2626)),
      BoardgamePieceSpec(BoardgamePieceMotif.card, Color(0xFF6D28D9)),
      BoardgamePieceSpec(BoardgamePieceMotif.sword, Color(0xFFB91C1C)),
    ];
  } else if (has('gloomhaven')) {
    kit = const [
      BoardgamePieceSpec(BoardgamePieceMotif.sword, Color(0xFFDC2626)),
      BoardgamePieceSpec(BoardgamePieceMotif.shield, Color(0xFF64748B)),
      BoardgamePieceSpec(BoardgamePieceMotif.hexTile, Color(0xFF334155)),
      BoardgamePieceSpec(BoardgamePieceMotif.card, Color(0xFF7C3AED)),
      BoardgamePieceSpec(BoardgamePieceMotif.meeple, Color(0xFF0EA5E9)),
      BoardgamePieceSpec(BoardgamePieceMotif.gem, Color(0xFFF59E0B)),
    ];
  } else if (has('abyss')) {
    kit = const [
      BoardgamePieceSpec(BoardgamePieceMotif.gem, Color(0xFF06B6D4)),
      BoardgamePieceSpec(BoardgamePieceMotif.gem, Color(0xFF8B5CF6)),
      BoardgamePieceSpec(BoardgamePieceMotif.card, Color(0xFF1E3A8A)),
      BoardgamePieceSpec(BoardgamePieceMotif.meeple, Color(0xFF67E8F9)),
      BoardgamePieceSpec(BoardgamePieceMotif.goldCoin, Color(0xFFFBBF24)),
      BoardgamePieceSpec(BoardgamePieceMotif.water, Color(0xFF0284C7)),
    ];
  } else if (has('dixit')) {
    kit = const [
      BoardgamePieceSpec(BoardgamePieceMotif.card, Color(0xFFF472B6)),
      BoardgamePieceSpec(BoardgamePieceMotif.card, Color(0xFF60A5FA)),
      BoardgamePieceSpec(BoardgamePieceMotif.card, Color(0xFFFBBF24)),
      BoardgamePieceSpec(BoardgamePieceMotif.star, Color(0xFFA78BFA)),
      BoardgamePieceSpec(BoardgamePieceMotif.meeple, Color(0xFF34D399)),
      BoardgamePieceSpec(BoardgamePieceMotif.mask, Color(0xFFFB7185)),
    ];
  } else if (has('mysterium')) {
    kit = const [
      BoardgamePieceSpec(BoardgamePieceMotif.card, Color(0xFF7C3AED)),
      BoardgamePieceSpec(BoardgamePieceMotif.card, Color(0xFF1E293B)),
      BoardgamePieceSpec(BoardgamePieceMotif.mask, Color(0xFFE2E8F0)),
      BoardgamePieceSpec(BoardgamePieceMotif.star, Color(0xFFFDE68A)),
      BoardgamePieceSpec(BoardgamePieceMotif.meeple, Color(0xFF94A3B8)),
      BoardgamePieceSpec(BoardgamePieceMotif.gem, Color(0xFFC084FC)),
    ];
  } else if (has('harmonies')) {
    kit = const [
      BoardgamePieceSpec(BoardgamePieceMotif.leaf, Color(0xFF22C55E)),
      BoardgamePieceSpec(BoardgamePieceMotif.hexTile, Color(0xFF84CC16)),
      BoardgamePieceSpec(BoardgamePieceMotif.bird, Color(0xFF38BDF8)),
      BoardgamePieceSpec(BoardgamePieceMotif.gem, Color(0xFFF59E0B)),
      BoardgamePieceSpec(BoardgamePieceMotif.meeple, Color(0xFFA3E635)),
      BoardgamePieceSpec(BoardgamePieceMotif.goldCoin, Color(0xFFEAB308)),
    ];
  } else if (has('courtisans') || has('courtisan')) {
    kit = const [
      BoardgamePieceSpec(BoardgamePieceMotif.card, Color(0xFFBE185D)),
      BoardgamePieceSpec(BoardgamePieceMotif.mask, Color(0xFFF472B6)),
      BoardgamePieceSpec(BoardgamePieceMotif.goldCoin, Color(0xFFF59E0B)),
      BoardgamePieceSpec(BoardgamePieceMotif.meeple, Color(0xFFDB2777)),
      BoardgamePieceSpec(BoardgamePieceMotif.star, Color(0xFFFDE68A)),
      BoardgamePieceSpec(BoardgamePieceMotif.shield, Color(0xFF9D174D)),
    ];
  } else if (has('catan') || has('settlers')) {
    kit = const [
      BoardgamePieceSpec(BoardgamePieceMotif.hexTile, Color(0xFF22C55E)),
      BoardgamePieceSpec(BoardgamePieceMotif.hexTile, Color(0xFFEAB308)),
      BoardgamePieceSpec(BoardgamePieceMotif.hexTile, Color(0xFF78716C)),
      BoardgamePieceSpec(BoardgamePieceMotif.meeple, Color(0xFFEF4444)),
      BoardgamePieceSpec(BoardgamePieceMotif.goldCoin, Color(0xFFFBBF24)),
      BoardgamePieceSpec(BoardgamePieceMotif.castle, Color(0xFF92400E)),
    ];
  } else if (has('unlock')) {
    kit = const [
      BoardgamePieceSpec(BoardgamePieceMotif.card, Color(0xFF0F172A)),
      BoardgamePieceSpec(BoardgamePieceMotif.card, Color(0xFFDC2626)),
      BoardgamePieceSpec(BoardgamePieceMotif.star, Color(0xFFF59E0B)),
      BoardgamePieceSpec(BoardgamePieceMotif.gem, Color(0xFF38BDF8)),
      BoardgamePieceSpec(BoardgamePieceMotif.shield, Color(0xFF64748B)),
      BoardgamePieceSpec(BoardgamePieceMotif.sword, Color(0xFFEF4444)),
    ];
  } else if (has('heroscape')) {
    kit = const [
      BoardgamePieceSpec(BoardgamePieceMotif.hexTile, Color(0xFF22C55E)),
      BoardgamePieceSpec(BoardgamePieceMotif.hexTile, Color(0xFF78716C)),
      BoardgamePieceSpec(BoardgamePieceMotif.meeple, Color(0xFF2563EB)),
      BoardgamePieceSpec(BoardgamePieceMotif.sword, Color(0xFFDC2626)),
      BoardgamePieceSpec(BoardgamePieceMotif.shield, Color(0xFFCA8A04)),
      BoardgamePieceSpec(BoardgamePieceMotif.star, Color(0xFFFDE68A)),
    ];
  } else if (has('pickomino') || has('pick omino')) {
    kit = const [
      BoardgamePieceSpec(BoardgamePieceMotif.tileSquare, Color(0xFFCA8A04)),
      BoardgamePieceSpec(BoardgamePieceMotif.tileSquare, Color(0xFFEA580C)),
      BoardgamePieceSpec(BoardgamePieceMotif.goldCoin, Color(0xFFF59E0B)),
      BoardgamePieceSpec(BoardgamePieceMotif.star, Color(0xFFFBBF24)),
      BoardgamePieceSpec(BoardgamePieceMotif.meeple, Color(0xFF92400E)),
      BoardgamePieceSpec(BoardgamePieceMotif.card, Color(0xFFD97706)),
    ];
  } else if (has('skyjo')) {
    kit = const [
      BoardgamePieceSpec(BoardgamePieceMotif.card, Color(0xFF22C55E)),
      BoardgamePieceSpec(BoardgamePieceMotif.card, Color(0xFFEF4444)),
      BoardgamePieceSpec(BoardgamePieceMotif.card, Color(0xFF3B82F6)),
      BoardgamePieceSpec(BoardgamePieceMotif.card, Color(0xFFF59E0B)),
      BoardgamePieceSpec(BoardgamePieceMotif.star, Color(0xFFFDE68A)),
      BoardgamePieceSpec(BoardgamePieceMotif.goldCoin, Color(0xFFEAB308)),
    ];
  } else if (has('exploding kittens') || has('kitten')) {
    kit = const [
      BoardgamePieceSpec(BoardgamePieceMotif.kitten, Color(0xFFF97316)),
      BoardgamePieceSpec(BoardgamePieceMotif.card, Color(0xFFEF4444)),
      BoardgamePieceSpec(BoardgamePieceMotif.card, Color(0xFF111827)),
      BoardgamePieceSpec(BoardgamePieceMotif.star, Color(0xFFFBBF24)),
      BoardgamePieceSpec(BoardgamePieceMotif.shield, Color(0xFFDC2626)),
      BoardgamePieceSpec(BoardgamePieceMotif.goldCoin, Color(0xFFF59E0B)),
    ];
  } else if (has('talisman')) {
    kit = const [
      BoardgamePieceSpec(BoardgamePieceMotif.sword, Color(0xFFDC2626)),
      BoardgamePieceSpec(BoardgamePieceMotif.shield, Color(0xFFCA8A04)),
      BoardgamePieceSpec(BoardgamePieceMotif.card, Color(0xFF7C3AED)),
      BoardgamePieceSpec(BoardgamePieceMotif.meeple, Color(0xFF2563EB)),
      BoardgamePieceSpec(BoardgamePieceMotif.star, Color(0xFFFDE68A)),
      BoardgamePieceSpec(BoardgamePieceMotif.gem, Color(0xFF22D3EE)),
    ];
  } else if (has('small world')) {
    kit = const [
      BoardgamePieceSpec(BoardgamePieceMotif.meeple, Color(0xFFEF4444)),
      BoardgamePieceSpec(BoardgamePieceMotif.meeple, Color(0xFF3B82F6)),
      BoardgamePieceSpec(BoardgamePieceMotif.hexTile, Color(0xFF22C55E)),
      BoardgamePieceSpec(BoardgamePieceMotif.goldCoin, Color(0xFFF59E0B)),
      BoardgamePieceSpec(BoardgamePieceMotif.castle, Color(0xFF78716C)),
      BoardgamePieceSpec(BoardgamePieceMotif.sword, Color(0xFFB91C1C)),
    ];
  } else if (has('wingspan')) {
    kit = const [
      BoardgamePieceSpec(BoardgamePieceMotif.bird, Color(0xFF38BDF8)),
      BoardgamePieceSpec(BoardgamePieceMotif.egg, Color(0xFFFDE68A)),
      BoardgamePieceSpec(BoardgamePieceMotif.egg, Color(0xFFFDA4AF)),
      BoardgamePieceSpec(BoardgamePieceMotif.leaf, Color(0xFF22C55E)),
      BoardgamePieceSpec(BoardgamePieceMotif.card, Color(0xFF0EA5E9)),
      BoardgamePieceSpec(BoardgamePieceMotif.gem, Color(0xFFA78BFA)),
    ];
  } else if (has('azul')) {
    kit = const [
      BoardgamePieceSpec(BoardgamePieceMotif.tileSquare, Color(0xFF38BDF8)),
      BoardgamePieceSpec(BoardgamePieceMotif.tileSquare, Color(0xFFF472B6)),
      BoardgamePieceSpec(BoardgamePieceMotif.tileSquare, Color(0xFF22C55E)),
      BoardgamePieceSpec(BoardgamePieceMotif.tileSquare, Color(0xFFFBBF24)),
      BoardgamePieceSpec(BoardgamePieceMotif.tileSquare, Color(0xFF111827)),
      BoardgamePieceSpec(BoardgamePieceMotif.star, Color(0xFFE2E8F0)),
    ];
  } else if (has('carcassonne')) {
    kit = const [
      BoardgamePieceSpec(BoardgamePieceMotif.tileSquare, Color(0xFF86EFAC)),
      BoardgamePieceSpec(BoardgamePieceMotif.meeple, Color(0xFFEF4444)),
      BoardgamePieceSpec(BoardgamePieceMotif.meeple, Color(0xFF3B82F6)),
      BoardgamePieceSpec(BoardgamePieceMotif.castle, Color(0xFFA8A29E)),
      BoardgamePieceSpec(BoardgamePieceMotif.leaf, Color(0xFF22C55E)),
      BoardgamePieceSpec(BoardgamePieceMotif.goldCoin, Color(0xFFF59E0B)),
    ];
  }

  if (kit != null) return kit;

  // Fallback illustré (jamais de texte « Pion / Tuile »)
  final cats = categories.join(' ').toLowerCase();
  final isCardHeavy = cats.contains('card') || has('flip') || has('deck');
  return [
    BoardgamePieceSpec(
      isCardHeavy ? BoardgamePieceMotif.card : BoardgamePieceMotif.meeple,
      accent,
    ),
    BoardgamePieceSpec(BoardgamePieceMotif.card, const Color(0xFF3B82F6)),
    BoardgamePieceSpec(BoardgamePieceMotif.meeple, const Color(0xFF10B981)),
    BoardgamePieceSpec(BoardgamePieceMotif.goldCoin, const Color(0xFFF59E0B)),
    BoardgamePieceSpec(BoardgamePieceMotif.hexTile, const Color(0xFF8B5CF6)),
    BoardgamePieceSpec(BoardgamePieceMotif.shield, const Color(0xFFEF4444)),
  ];
}

class BoardgamePieceArtPainter extends CustomPainter {
  BoardgamePieceArtPainter({required this.motif, required this.color});

  final BoardgamePieceMotif motif;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2);
    final r = math.min(size.width, size.height) * 0.42;
    final fill = Paint()..color = color;
    final edge = Paint()
      ..color = Colors.white.withValues(alpha: 0.75)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6;

    void shadow() {
      canvas.drawCircle(
        c.translate(0, 3),
        r,
        Paint()
          ..color = Colors.black.withValues(alpha: 0.35)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
      );
    }

    switch (motif) {
      case BoardgamePieceMotif.goldCoin:
        shadow();
        canvas.drawCircle(c, r, fill);
        canvas.drawCircle(c, r, edge);
        canvas.drawCircle(c, r * 0.62, edge);
        break;
      case BoardgamePieceMotif.gem:
        shadow();
        final path = Path()
          ..moveTo(c.dx, c.dy - r)
          ..lineTo(c.dx + r * 0.75, c.dy - r * 0.15)
          ..lineTo(c.dx + r * 0.45, c.dy + r)
          ..lineTo(c.dx - r * 0.45, c.dy + r)
          ..lineTo(c.dx - r * 0.75, c.dy - r * 0.15)
          ..close();
        canvas.drawPath(path, fill);
        canvas.drawPath(path, edge);
        break;
      case BoardgamePieceMotif.hexTile:
        shadow();
        final hex = Path();
        for (var i = 0; i < 6; i++) {
          final a = -math.pi / 2 + i * math.pi / 3;
          final p = Offset(c.dx + r * math.cos(a), c.dy + r * math.sin(a));
          if (i == 0) {
            hex.moveTo(p.dx, p.dy);
          } else {
            hex.lineTo(p.dx, p.dy);
          }
        }
        hex.close();
        canvas.drawPath(hex, fill);
        canvas.drawPath(hex, edge);
        break;
      case BoardgamePieceMotif.tileSquare:
        shadow();
        final rect = RRect.fromRectAndRadius(
          Rect.fromCenter(center: c, width: r * 1.7, height: r * 1.7),
          const Radius.circular(4),
        );
        canvas.drawRRect(rect, fill);
        canvas.drawRRect(rect, edge);
        break;
      case BoardgamePieceMotif.shield:
        shadow();
        final shield = Path()
          ..moveTo(c.dx - r * 0.75, c.dy - r * 0.85)
          ..lineTo(c.dx + r * 0.75, c.dy - r * 0.85)
          ..lineTo(c.dx + r * 0.75, c.dy + r * 0.1)
          ..quadraticBezierTo(c.dx, c.dy + r * 1.15, c.dx - r * 0.75, c.dy + r * 0.1)
          ..close();
        canvas.drawPath(shield, fill);
        canvas.drawPath(shield, edge);
        break;
      case BoardgamePieceMotif.card:
        final rect = RRect.fromRectAndRadius(
          Rect.fromCenter(center: c, width: r * 1.35, height: r * 1.9),
          const Radius.circular(5),
        );
        canvas.drawRRect(
          rect.shift(const Offset(0, 2)),
          Paint()
            ..color = Colors.black.withValues(alpha: 0.35)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
        );
        canvas.drawRRect(rect, fill);
        canvas.drawRRect(rect, edge);
        canvas.drawCircle(c, r * 0.28, Paint()..color = Colors.white.withValues(alpha: 0.85));
        break;
      case BoardgamePieceMotif.meeple:
        shadow();
        final body = Path()
          ..addOval(Rect.fromCircle(center: Offset(c.dx, c.dy - r * 0.55), radius: r * 0.32))
          ..moveTo(c.dx - r * 0.55, c.dy - r * 0.15)
          ..lineTo(c.dx + r * 0.55, c.dy - r * 0.15)
          ..lineTo(c.dx + r * 0.35, c.dy + r * 0.95)
          ..lineTo(c.dx - r * 0.35, c.dy + r * 0.95)
          ..close();
        canvas.drawPath(body, fill);
        canvas.drawPath(body, edge);
        break;
      case BoardgamePieceMotif.planet:
        shadow();
        canvas.drawCircle(c, r * 0.72, fill);
        canvas.drawOval(
          Rect.fromCenter(center: c, width: r * 1.9, height: r * 0.55),
          Paint()
            ..color = Colors.white.withValues(alpha: 0.55)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.2,
        );
        canvas.drawCircle(c, r * 0.72, edge);
        break;
      case BoardgamePieceMotif.bamboo:
        shadow();
        final stalk = RRect.fromRectAndRadius(
          Rect.fromCenter(center: c, width: r * 0.45, height: r * 1.9),
          const Radius.circular(4),
        );
        canvas.drawRRect(stalk, fill);
        for (final y in [-0.45, 0.0, 0.45]) {
          canvas.drawLine(
            Offset(c.dx - r * 0.22, c.dy + r * y),
            Offset(c.dx + r * 0.22, c.dy + r * y),
            Paint()
              ..color = Colors.black.withValues(alpha: 0.25)
              ..strokeWidth = 1.5,
          );
        }
        break;
      case BoardgamePieceMotif.panda:
        shadow();
        canvas.drawCircle(c, r * 0.75, Paint()..color = Colors.white);
        canvas.drawCircle(Offset(c.dx - r * 0.55, c.dy - r * 0.55), r * 0.28, fill);
        canvas.drawCircle(Offset(c.dx + r * 0.55, c.dy - r * 0.55), r * 0.28, fill);
        canvas.drawCircle(Offset(c.dx - r * 0.28, c.dy - r * 0.05), r * 0.18, fill);
        canvas.drawCircle(Offset(c.dx + r * 0.28, c.dy - r * 0.05), r * 0.18, fill);
        canvas.drawCircle(c.translate(0, r * 0.35), r * 0.12, fill);
        canvas.drawCircle(c, r * 0.75, edge);
        break;
      case BoardgamePieceMotif.boat:
        shadow();
        final boat = Path()
          ..moveTo(c.dx - r, c.dy + r * 0.2)
          ..lineTo(c.dx + r, c.dy + r * 0.2)
          ..lineTo(c.dx + r * 0.55, c.dy + r * 0.85)
          ..lineTo(c.dx - r * 0.55, c.dy + r * 0.85)
          ..close();
        canvas.drawPath(boat, fill);
        canvas.drawLine(
          Offset(c.dx, c.dy + r * 0.15),
          Offset(c.dx, c.dy - r * 0.85),
          Paint()
            ..color = Colors.white
            ..strokeWidth = 2,
        );
        final sail = Path()
          ..moveTo(c.dx, c.dy - r * 0.8)
          ..lineTo(c.dx + r * 0.7, c.dy)
          ..lineTo(c.dx, c.dy)
          ..close();
        canvas.drawPath(sail, Paint()..color = Colors.white.withValues(alpha: 0.9));
        break;
      case BoardgamePieceMotif.crab:
        shadow();
        canvas.drawOval(Rect.fromCenter(center: c, width: r * 1.5, height: r), fill);
        canvas.drawCircle(Offset(c.dx - r * 0.85, c.dy - r * 0.15), r * 0.28, fill);
        canvas.drawCircle(Offset(c.dx + r * 0.85, c.dy - r * 0.15), r * 0.28, fill);
        break;
      case BoardgamePieceMotif.shark:
        shadow();
        final shark = Path()
          ..moveTo(c.dx - r, c.dy)
          ..quadraticBezierTo(c.dx, c.dy - r * 0.7, c.dx + r, c.dy)
          ..quadraticBezierTo(c.dx, c.dy + r * 0.55, c.dx - r, c.dy)
          ..close();
        canvas.drawPath(shark, fill);
        canvas.drawPath(shark, edge);
        break;
      case BoardgamePieceMotif.berry:
        shadow();
        canvas.drawCircle(c.translate(-r * 0.25, -r * 0.1), r * 0.45, fill);
        canvas.drawCircle(c.translate(r * 0.25, -r * 0.1), r * 0.45, fill);
        canvas.drawCircle(c.translate(0, r * 0.25), r * 0.45, fill);
        break;
      case BoardgamePieceMotif.twig:
        canvas.drawLine(
          Offset(c.dx - r * 0.8, c.dy + r * 0.5),
          Offset(c.dx + r * 0.7, c.dy - r * 0.6),
          Paint()
            ..color = color
            ..strokeWidth = 5
            ..strokeCap = StrokeCap.round,
        );
        canvas.drawLine(
          Offset(c.dx, c.dy),
          Offset(c.dx + r * 0.35, c.dy - r * 0.55),
          Paint()
            ..color = color
            ..strokeWidth = 3.5
            ..strokeCap = StrokeCap.round,
        );
        break;
      case BoardgamePieceMotif.egg:
        shadow();
        canvas.drawOval(
          Rect.fromCenter(center: c, width: r * 1.2, height: r * 1.7),
          fill,
        );
        canvas.drawOval(
          Rect.fromCenter(center: c, width: r * 1.2, height: r * 1.7),
          edge,
        );
        break;
      case BoardgamePieceMotif.bird:
        shadow();
        final bird = Path()
          ..moveTo(c.dx - r, c.dy)
          ..quadraticBezierTo(c.dx - r * 0.2, c.dy - r, c.dx + r * 0.2, c.dy - r * 0.2)
          ..quadraticBezierTo(c.dx + r, c.dy - r * 0.6, c.dx + r * 0.9, c.dy)
          ..quadraticBezierTo(c.dx, c.dy + r * 0.7, c.dx - r, c.dy)
          ..close();
        canvas.drawPath(bird, fill);
        break;
      case BoardgamePieceMotif.kitten:
        shadow();
        canvas.drawCircle(c, r * 0.7, fill);
        final earL = Path()
          ..moveTo(c.dx - r * 0.55, c.dy - r * 0.35)
          ..lineTo(c.dx - r * 0.15, c.dy - r * 0.95)
          ..lineTo(c.dx - r * 0.05, c.dy - r * 0.35)
          ..close();
        final earR = Path()
          ..moveTo(c.dx + r * 0.55, c.dy - r * 0.35)
          ..lineTo(c.dx + r * 0.15, c.dy - r * 0.95)
          ..lineTo(c.dx + r * 0.05, c.dy - r * 0.35)
          ..close();
        canvas.drawPath(earL, fill);
        canvas.drawPath(earR, fill);
        break;
      case BoardgamePieceMotif.sword:
        canvas.drawLine(
          Offset(c.dx, c.dy + r),
          Offset(c.dx, c.dy - r),
          Paint()
            ..color = color
            ..strokeWidth = 5
            ..strokeCap = StrokeCap.round,
        );
        canvas.drawLine(
          Offset(c.dx - r * 0.45, c.dy + r * 0.25),
          Offset(c.dx + r * 0.45, c.dy + r * 0.25),
          Paint()
            ..color = Colors.white70
            ..strokeWidth = 3,
        );
        break;
      case BoardgamePieceMotif.star:
        shadow();
        final star = Path();
        for (var i = 0; i < 10; i++) {
          final a = -math.pi / 2 + i * math.pi / 5;
          final rr = i.isEven ? r : r * 0.45;
          final p = Offset(c.dx + rr * math.cos(a), c.dy + rr * math.sin(a));
          if (i == 0) {
            star.moveTo(p.dx, p.dy);
          } else {
            star.lineTo(p.dx, p.dy);
          }
        }
        star.close();
        canvas.drawPath(star, fill);
        canvas.drawPath(star, edge);
        break;
      case BoardgamePieceMotif.leaf:
        shadow();
        final leaf = Path()
          ..moveTo(c.dx, c.dy - r)
          ..quadraticBezierTo(c.dx + r, c.dy, c.dx, c.dy + r)
          ..quadraticBezierTo(c.dx - r, c.dy, c.dx, c.dy - r)
          ..close();
        canvas.drawPath(leaf, fill);
        canvas.drawLine(
          Offset(c.dx, c.dy - r * 0.7),
          Offset(c.dx, c.dy + r * 0.7),
          Paint()
            ..color = Colors.white54
            ..strokeWidth = 1.5,
        );
        break;
      case BoardgamePieceMotif.water:
        shadow();
        canvas.drawCircle(c, r * 0.75, fill);
        canvas.drawArc(
          Rect.fromCircle(center: c.translate(0, -r * 0.1), radius: r * 0.45),
          0.2,
          math.pi,
          false,
          Paint()
            ..color = Colors.white70
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2,
        );
        break;
      case BoardgamePieceMotif.spice:
        shadow();
        canvas.drawCircle(c, r * 0.35, fill);
        canvas.drawCircle(c.translate(-r * 0.45, r * 0.2), r * 0.28, fill);
        canvas.drawCircle(c.translate(r * 0.45, r * 0.2), r * 0.28, fill);
        break;
      case BoardgamePieceMotif.mask:
        shadow();
        canvas.drawOval(
          Rect.fromCenter(center: c, width: r * 1.7, height: r * 1.3),
          fill,
        );
        canvas.drawOval(
          Rect.fromCenter(center: Offset(c.dx - r * 0.35, c.dy - r * 0.05), width: r * 0.35, height: r * 0.45),
          Paint()..color = Colors.black87,
        );
        canvas.drawOval(
          Rect.fromCenter(center: Offset(c.dx + r * 0.35, c.dy - r * 0.05), width: r * 0.35, height: r * 0.45),
          Paint()..color = Colors.black87,
        );
        break;
      case BoardgamePieceMotif.castle:
        shadow();
        final castle = Path()
          ..moveTo(c.dx - r, c.dy + r * 0.7)
          ..lineTo(c.dx - r, c.dy - r * 0.2)
          ..lineTo(c.dx - r * 0.6, c.dy - r * 0.2)
          ..lineTo(c.dx - r * 0.6, c.dy - r * 0.7)
          ..lineTo(c.dx - r * 0.2, c.dy - r * 0.7)
          ..lineTo(c.dx - r * 0.2, c.dy - r * 0.2)
          ..lineTo(c.dx + r * 0.2, c.dy - r * 0.2)
          ..lineTo(c.dx + r * 0.2, c.dy - r * 0.7)
          ..lineTo(c.dx + r * 0.6, c.dy - r * 0.7)
          ..lineTo(c.dx + r * 0.6, c.dy - r * 0.2)
          ..lineTo(c.dx + r, c.dy - r * 0.2)
          ..lineTo(c.dx + r, c.dy + r * 0.7)
          ..close();
        canvas.drawPath(castle, fill);
        canvas.drawPath(castle, edge);
        break;
    }
  }

  @override
  bool shouldRepaint(covariant BoardgamePieceArtPainter old) =>
      old.motif != motif || old.color != color;
}
