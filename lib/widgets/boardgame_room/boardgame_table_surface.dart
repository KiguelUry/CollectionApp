import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../models/collection_item.dart';
import '../../utils/boardgame_display.dart';
import '../bgg_network_image.dart';
import 'boardgame_room_layout.dart';
import 'boardgame_shelf_u.dart';

/// Table de jeu en perspective + boîtes posées.
class BoardgameTableSurface extends StatelessWidget {
  final BoardgameRoomLayout layout;
  final Map<String, CollectionItem> byId;
  final bool focused;
  final String? highlightId;
  final VoidCallback onTableTap;
  final void Function(String itemId) onBoxTap;
  final void Function(String itemId) onBoxDroppedOnTable;

  const BoardgameTableSurface({
    super.key,
    required this.layout,
    required this.byId,
    required this.focused,
    required this.onTableTap,
    required this.onBoxTap,
    required this.onBoxDroppedOnTable,
    this.highlightId,
  });

  @override
  Widget build(BuildContext context) {
    final ids = layout.tableItemIds;
    return DragTarget<String>(
      onWillAcceptWithDetails: (_) => true,
      onAcceptWithDetails: (d) => onBoxDroppedOnTable(d.data),
      builder: (context, candidate, _) {
        final hot = candidate.isNotEmpty;
        return GestureDetector(
          onTap: onTableTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 280),
            height: focused ? 210 : 150,
            margin: EdgeInsets.symmetric(horizontal: focused ? 24 : 48),
            child: CustomPaint(
              painter: _TablePainter(
                wood: layout.woodTone,
                hot: hot,
              ),
              child: Stack(
                alignment: Alignment.center,
                clipBehavior: Clip.none,
                children: [
                  if (ids.isEmpty)
                    Center(
                      child: Text(
                        hot
                            ? 'Déposer ici'
                            : 'Glissez une boîte ici pour la poser sur la table',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.45),
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    )
                  else
                    ..._fanBoxes(ids),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  List<Widget> _fanBoxes(List<String> ids) {
    final n = ids.length;
    final widgets = <Widget>[];
    for (var i = 0; i < n; i++) {
      final t = n == 1 ? 0.5 : i / (n - 1);
      final angle = (t - 0.5) * (focused ? 0.55 : 0.4);
      final dx = (t - 0.5) * (focused ? 210.0 : 160.0);
      final dy = math.sin((t - 0.5).abs() * math.pi) * 10;
      final id = ids[i];
      final item = byId[id];
      final hi = id == highlightId;
      widgets.add(
        Positioned(
          left: 0,
          right: 0,
          child: Align(
            alignment: Alignment.center,
            child: Transform.translate(
              offset: Offset(dx, dy - 8),
              child: Transform.rotate(
                angle: angle,
                child: BoardgameDraggableBox(
                  itemId: id,
                  fromSlot: BoardgameKallax.tableKey,
                  onTap: () => onBoxTap(id),
                  onDragStarted: () {},
                  child: _TableBoxCard(
                    item: item,
                    title: item?.title ?? id,
                    highlight: hi,
                    large: focused,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }
    return widgets;
  }
}

class _TablePainter extends CustomPainter {
  final BoardgameWoodTone wood;
  final bool hot;

  _TablePainter({required this.wood, required this.hot});

  @override
  void paint(Canvas canvas, Size size) {
    final rim = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(0, size.height * 0.35, size.width, size.height * 0.55),
          const Radius.circular(18),
        ),
      );
    canvas.drawPath(
      rim,
      Paint()..color = woodDark(wood),
    );
    final felt = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(
            size.width * 0.04,
            size.height * 0.40,
            size.width * 0.92,
            size.height * 0.42,
          ),
          const Radius.circular(14),
        ),
      );
    canvas.drawPath(
      felt,
      Paint()
        ..color = hot
            ? const Color(0xFF1F4A3A)
            : const Color(0xFF152E26),
    );
    if (hot) {
      canvas.drawPath(
        felt,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = Colors.amber.withValues(alpha: 0.7),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _TablePainter old) =>
      old.wood != wood || old.hot != hot;
}

class _TableBoxCard extends StatefulWidget {
  final CollectionItem? item;
  final String title;
  final bool highlight;
  final bool large;

  const _TableBoxCard({
    required this.item,
    required this.title,
    required this.highlight,
    required this.large,
  });

  @override
  State<_TableBoxCard> createState() => _TableBoxCardState();
}

class _TableBoxCardState extends State<_TableBoxCard> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final w = widget.large ? 88.0 : 72.0;
    final h = widget.large ? 118.0 : 96.0;
    final players = formatPlayerCount(
      widget.item?.minPlayers,
      widget.item?.maxPlayers,
    );
    final time = formatPlayingTime(widget.item?.playingTime);
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: AnimatedScale(
        scale: _hover || widget.highlight ? 1.06 : 1,
        duration: const Duration(milliseconds: 160),
        child: Container(
          width: w,
          height: h,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: widget.highlight
                  ? Colors.amber.shade600
                  : Colors.white.withValues(alpha: 0.12),
              width: widget.highlight ? 2 : 1,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.45),
                blurRadius: 12,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          clipBehavior: Clip.antiAlias,
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (widget.item?.imageUrl != null &&
                  widget.item!.imageUrl!.isNotEmpty)
                BggNetworkImage(
                  url: widget.item!.imageUrl!,
                  fit: BoxFit.cover,
                )
              else
                ColoredBox(
                  color: Colors.deepOrange.shade800,
                  child: Center(
                    child: Text(
                      widget.title,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
              // Reflet diagonal
              IgnorePointer(
                child: Transform.rotate(
                  angle: -0.6,
                  child: Align(
                    alignment: const Alignment(-0.4, -0.8),
                    child: Container(
                      width: w * 0.35,
                      height: h * 1.2,
                      color: Colors.white.withValues(alpha: 0.12),
                    ),
                  ),
                ),
              ),
              Positioned(
                left: 4,
                right: 4,
                bottom: 4,
                child: Text(
                  [
                    ?players,
                    ?time,
                  ].join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 8,
                    fontWeight: FontWeight.w700,
                    color: Colors.white.withValues(alpha: 0.9),
                    shadows: const [
                      Shadow(blurRadius: 4, color: Colors.black),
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
