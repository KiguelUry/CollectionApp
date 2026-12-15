import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../models/collection_item.dart';
import '../bgg_network_image.dart';
import 'boardgame_room_layout.dart';

Color woodColor(BoardgameWoodTone tone) => switch (tone) {
      BoardgameWoodTone.rustic => const Color(0xFF8B6914),
      BoardgameWoodTone.lightOak => const Color(0xFFC4A574),
      BoardgameWoodTone.darkWalnut => const Color(0xFF4A3020),
    };

Color woodDark(BoardgameWoodTone tone) => switch (tone) {
      BoardgameWoodTone.rustic => const Color(0xFF5C4510),
      BoardgameWoodTone.lightOak => const Color(0xFF9A7B4F),
      BoardgameWoodTone.darkWalnut => const Color(0xFF2A1A10),
    };

class BoardgameWoodPainter extends CustomPainter {
  final BoardgameWoodTone tone;
  final double angleX;

  BoardgameWoodPainter({required this.tone, this.angleX = 0});

  @override
  void paint(Canvas canvas, Size size) {
    final base = woodColor(tone);
    final dark = woodDark(tone);
    final r = RRect.fromRectAndRadius(
      Offset.zero & size,
      const Radius.circular(10),
    );
    canvas.drawRRect(r, Paint()..color = base);
    final grain = Paint()
      ..color = dark.withValues(alpha: 0.18)
      ..strokeWidth = 1;
    for (var i = 0; i < 7; i++) {
      final y = size.height * (0.12 + i * 0.12);
      final path = Path()
        ..moveTo(4, y)
        ..cubicTo(
          size.width * 0.35,
          y + math.sin(i + angleX) * 2,
          size.width * 0.65,
          y - math.cos(i + angleX) * 2,
          size.width - 4,
          y,
        );
      canvas.drawPath(path, grain);
    }
    canvas.drawRRect(
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = Colors.black.withValues(alpha: 0.25),
    );
  }

  @override
  bool shouldRepaint(covariant BoardgameWoodPainter old) =>
      old.tone != tone || old.angleX != angleX;
}

/// Armoire en U : centre 3×5, ailes 3×1 inclinées.
class BoardgameShelfU extends StatelessWidget {
  final BoardgameRoomLayout layout;
  final Map<String, CollectionItem> byId;
  final bool focused;
  final bool lampDim;
  final void Function(String slotKey) onSlotTap;
  final void Function(String itemId) onBoxTap;
  final void Function(String itemId, String? fromSlot) onBoxDragStarted;
  final void Function(String itemId, String toSlot) onBoxDropped;

  const BoardgameShelfU({
    super.key,
    required this.layout,
    required this.byId,
    required this.focused,
    required this.lampDim,
    required this.onSlotTap,
    required this.onBoxTap,
    required this.onBoxDragStarted,
    required this.onBoxDropped,
  });

  @override
  Widget build(BuildContext context) {
    final opacity = focused ? 1.0 : (lampDim ? 0.28 : 0.48);
    final scale = focused ? 1.0 : 0.72;
    final blur = focused ? 0.0 : 1.1;

    return Opacity(
      opacity: opacity,
      child: Transform.translate(
        offset: Offset(0, focused ? -8 : -18),
        child: Transform.scale(
          scale: scale,
          child: ImageFiltered(
            imageFilter: blur > 0
                ? ColorFilter.mode(
                    Colors.black.withValues(alpha: 0.15),
                    BlendMode.darken,
                  )
                : const ColorFilter.mode(Colors.transparent, BlendMode.dst),
            child: LayoutBuilder(
              builder: (context, constraints) {
                return FittedBox(
                  fit: BoxFit.contain,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      _Wing(
                        layout: layout,
                        byId: byId,
                        tone: layout.woodTone,
                        slotOffset: BoardgameKallax.centerSlotCount,
                        mirror: false,
                        onSlotTap: onSlotTap,
                        onBoxTap: onBoxTap,
                        onBoxDragStarted: onBoxDragStarted,
                        onBoxDropped: onBoxDropped,
                      ),
                      const SizedBox(width: 10),
                      _CenterGrid(
                        layout: layout,
                        byId: byId,
                        tone: layout.woodTone,
                        onSlotTap: onSlotTap,
                        onBoxTap: onBoxTap,
                        onBoxDragStarted: onBoxDragStarted,
                        onBoxDropped: onBoxDropped,
                      ),
                      const SizedBox(width: 10),
                      _Wing(
                        layout: layout,
                        byId: byId,
                        tone: layout.woodTone,
                        slotOffset: BoardgameKallax.centerSlotCount +
                            BoardgameKallax.leftWingCount,
                        mirror: true,
                        onSlotTap: onSlotTap,
                        onBoxTap: onBoxTap,
                        onBoxDragStarted: onBoxDragStarted,
                        onBoxDropped: onBoxDropped,
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _CenterGrid extends StatelessWidget {
  final BoardgameRoomLayout layout;
  final Map<String, CollectionItem> byId;
  final BoardgameWoodTone tone;
  final void Function(String) onSlotTap;
  final void Function(String) onBoxTap;
  final void Function(String, String?) onBoxDragStarted;
  final void Function(String, String) onBoxDropped;

  const _CenterGrid({
    required this.layout,
    required this.byId,
    required this.tone,
    required this.onSlotTap,
    required this.onBoxTap,
    required this.onBoxDragStarted,
    required this.onBoxDropped,
  });

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: BoardgameWoodPainter(tone: tone),
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: SizedBox(
          width: 5 * 52.0 + 4 * 6,
          height: 3 * 52.0 + 2 * 6,
          child: GridView.builder(
            physics: const NeverScrollableScrollPhysics(),
            itemCount: BoardgameKallax.centerSlotCount,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: BoardgameKallax.centerCols,
              mainAxisSpacing: 6,
              crossAxisSpacing: 6,
            ),
            itemBuilder: (_, i) => BoardgameKallaxSlot(
              slotKey: '$i',
              boxes: layout.slots['$i'] ?? const [],
              byId: byId,
              onSlotTap: () => onSlotTap('$i'),
              onBoxTap: onBoxTap,
              onBoxDragStarted: onBoxDragStarted,
              onBoxDropped: onBoxDropped,
            ),
          ),
        ),
      ),
    );
  }
}

class _Wing extends StatelessWidget {
  final BoardgameRoomLayout layout;
  final Map<String, CollectionItem> byId;
  final BoardgameWoodTone tone;
  final int slotOffset;
  final bool mirror;
  final void Function(String) onSlotTap;
  final void Function(String) onBoxTap;
  final void Function(String, String?) onBoxDragStarted;
  final void Function(String, String) onBoxDropped;

  const _Wing({
    required this.layout,
    required this.byId,
    required this.tone,
    required this.slotOffset,
    required this.mirror,
    required this.onSlotTap,
    required this.onBoxTap,
    required this.onBoxDragStarted,
    required this.onBoxDropped,
  });

  @override
  Widget build(BuildContext context) {
    return Transform(
      alignment: mirror ? Alignment.centerLeft : Alignment.centerRight,
      transform: Matrix4.identity()
        ..setEntry(3, 2, 0.0012)
        ..rotateY(mirror ? -0.42 : 0.42),
      child: CustomPaint(
        painter: BoardgameWoodPainter(tone: tone, angleX: mirror ? 1 : -1),
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: SizedBox(
            width: 52,
            height: 3 * 52.0 + 2 * 6,
            child: Column(
              children: [
                for (var r = 0; r < BoardgameKallax.wingRows; r++) ...[
                  if (r > 0) const SizedBox(height: 6),
                  Expanded(
                    child: BoardgameKallaxSlot(
                      slotKey: '${slotOffset + r}',
                      boxes: layout.slots['${slotOffset + r}'] ?? const [],
                      byId: byId,
                      onSlotTap: () => onSlotTap('${slotOffset + r}'),
                      onBoxTap: onBoxTap,
                      onBoxDragStarted: onBoxDragStarted,
                      onBoxDropped: onBoxDropped,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class BoardgameKallaxSlot extends StatelessWidget {
  final String slotKey;
  final List<BoardgameShelfBox> boxes;
  final Map<String, CollectionItem> byId;
  final VoidCallback onSlotTap;
  final void Function(String) onBoxTap;
  final void Function(String, String?) onBoxDragStarted;
  final void Function(String, String) onBoxDropped;

  const BoardgameKallaxSlot({
    super.key,
    required this.slotKey,
    required this.boxes,
    required this.byId,
    required this.onSlotTap,
    required this.onBoxTap,
    required this.onBoxDragStarted,
    required this.onBoxDropped,
  });

  @override
  Widget build(BuildContext context) {
    return DragTarget<String>(
      onWillAcceptWithDetails: (_) => true,
      onAcceptWithDetails: (d) => onBoxDropped(d.data, slotKey),
      builder: (context, candidate, _) {
        final highlight = candidate.isNotEmpty;
        return GestureDetector(
          onTap: onSlotTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            decoration: BoxDecoration(
              color: highlight
                  ? Colors.amber.withValues(alpha: 0.2)
                  : Colors.black.withValues(alpha: 0.22),
              borderRadius: BorderRadius.circular(6),
              border: Border.all(
                color: highlight
                    ? Colors.amber.shade600
                    : Colors.black.withValues(alpha: 0.3),
              ),
            ),
            padding: const EdgeInsets.all(3),
            child: _SlotContent(
              boxes: boxes,
              byId: byId,
              slotKey: slotKey,
              onBoxTap: onBoxTap,
              onBoxDragStarted: onBoxDragStarted,
            ),
          ),
        );
      },
    );
  }
}

class _SlotContent extends StatelessWidget {
  final List<BoardgameShelfBox> boxes;
  final Map<String, CollectionItem> byId;
  final String slotKey;
  final void Function(String) onBoxTap;
  final void Function(String, String?) onBoxDragStarted;

  const _SlotContent({
    required this.boxes,
    required this.byId,
    required this.slotKey,
    required this.onBoxTap,
    required this.onBoxDragStarted,
  });

  @override
  Widget build(BuildContext context) {
    if (boxes.isEmpty) {
      return const SizedBox.expand();
    }
    final cover = boxes.where((b) => b.display == BoardgameBoxDisplay.cover);
    if (cover.isNotEmpty) {
      final b = cover.first;
      final item = byId[b.itemId];
      return BoardgameDraggableBox(
        itemId: b.itemId,
        fromSlot: slotKey,
        onTap: () => onBoxTap(b.itemId),
        onDragStarted: () => onBoxDragStarted(b.itemId, slotKey),
        child: _CoverThumb(item: item, title: item?.title ?? b.itemId),
      );
    }
    final spines = boxes
        .where((b) => b.display == BoardgameBoxDisplay.spine)
        .toList();
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final b in spines)
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 0.5),
              child: BoardgameDraggableBox(
                itemId: b.itemId,
                fromSlot: slotKey,
                onTap: () => onBoxTap(b.itemId),
                onDragStarted: () => onBoxDragStarted(b.itemId, slotKey),
                child: _SpineThumb(
                  item: byId[b.itemId],
                  title: byId[b.itemId]?.title ?? b.itemId,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class BoardgameDraggableBox extends StatelessWidget {
  final String itemId;
  final String? fromSlot;
  final Widget child;
  final VoidCallback onTap;
  final VoidCallback onDragStarted;

  const BoardgameDraggableBox({
    super.key,
    required this.itemId,
    required this.fromSlot,
    required this.child,
    required this.onTap,
    required this.onDragStarted,
  });

  @override
  Widget build(BuildContext context) {
    final feedback = Material(
      color: Colors.transparent,
      child: SizedBox(width: 56, height: 72, child: child),
    );
    return MouseRegion(
      cursor: SystemMouseCursors.grab,
      child: GestureDetector(
        onTap: onTap,
        child: LongPressDraggable<String>(
          data: itemId,
          dragAnchorStrategy: pointerDragAnchorStrategy,
          onDragStarted: onDragStarted,
          feedback: MouseRegion(
            cursor: SystemMouseCursors.grabbing,
            child: Opacity(opacity: 0.9, child: feedback),
          ),
          childWhenDragging: Opacity(opacity: 0.25, child: child),
          child: Draggable<String>(
            data: itemId,
            dragAnchorStrategy: pointerDragAnchorStrategy,
            onDragStarted: onDragStarted,
            feedback: MouseRegion(
              cursor: SystemMouseCursors.grabbing,
              child: Opacity(opacity: 0.9, child: feedback),
            ),
            childWhenDragging: Opacity(opacity: 0.25, child: child),
            child: child,
          ),
        ),
      ),
    );
  }
}

class _CoverThumb extends StatelessWidget {
  final CollectionItem? item;
  final String title;

  const _CoverThumb({required this.item, required this.title});

  @override
  Widget build(BuildContext context) {
    final url = item?.imageUrl;
    return ClipRRect(
      borderRadius: BorderRadius.circular(4),
      child: url != null && url.isNotEmpty
          ? BggNetworkImage(url: url, fit: BoxFit.cover)
          : ColoredBox(
              color: Colors.brown.shade700,
              child: Center(
                child: Text(
                  title,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 8, color: Colors.white),
                ),
              ),
            ),
    );
  }
}

class _SpineThumb extends StatelessWidget {
  final CollectionItem? item;
  final String title;

  const _SpineThumb({required this.item, required this.title});

  @override
  Widget build(BuildContext context) {
    final hue = (title.hashCode % 360).abs().toDouble();
    final color = HSLColor.fromAHSL(1, hue, 0.45, 0.38).toColor();
    return Container(
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(2),
        border: Border.all(color: Colors.black26),
      ),
      child: RotatedBox(
        quarterTurns: 3,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2),
          child: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 7,
              fontWeight: FontWeight.w700,
              color: Colors.white,
            ),
          ),
        ),
      ),
    );
  }
}
