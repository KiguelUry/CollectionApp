import 'dart:async';

import 'package:flutter/material.dart';

import '../../models/collection_item.dart';
import '../bgg_network_image.dart';

/// Appui long avant de décoller une carte sur écran tactile.
const tcgBinderLongPressDelay = Duration(milliseconds: 280);

/// Survol d'une flèche (carte en main) avant de tourner la page.
const tcgBinderPageHoverDelay = Duration(milliseconds: 500);

/// Pochette de classeur : cible de dépôt (occupée ou vide) et carte glissable.
class TcgBinderPocket extends StatelessWidget {
  final CollectionItem? item;
  final int quantity;
  final bool picked;
  final Size size;
  final VoidCallback onTap;

  /// Carte actuellement en main (`null` hors glisser).
  final String? draggingId;

  /// Souris : glisser direct. Tactile : appui long (préserve le swipe).
  final bool immediateDrag;
  final bool acceptsDrop;

  final ValueChanged<String> onDragStarted;
  final ValueChanged<double> onDragMoved;
  final ValueChanged<String> onDragEnded;

  /// Reçoit l'id de la carte lâchée sur cette pochette.
  final ValueChanged<String> onDrop;

  const TcgBinderPocket({
    super.key,
    required this.item,
    required this.quantity,
    required this.picked,
    required this.size,
    required this.onTap,
    required this.draggingId,
    required this.immediateDrag,
    required this.acceptsDrop,
    required this.onDragStarted,
    required this.onDragMoved,
    required this.onDragEnded,
    required this.onDrop,
  });

  MouseCursor get _cursor {
    if (draggingId != null) return SystemMouseCursors.grabbing;
    if (item != null && immediateDrag) return SystemMouseCursors.grab;
    return SystemMouseCursors.click;
  }

  @override
  Widget build(BuildContext context) {
    return DragTarget<String>(
      onWillAcceptWithDetails: (details) =>
          acceptsDrop && details.data != item?.id,
      onAcceptWithDetails: (details) => onDrop(details.data),
      builder: (context, candidates, _) {
        final face = _face(hovered: candidates.isNotEmpty);
        final card = item;
        if (card == null) return face;

        final child = Opacity(
          opacity: draggingId == card.id ? 0.25 : 1,
          child: face,
        );
        final feedback = _DragFeedback(item: card, size: size);
        final key = ValueKey('binder_drag_${card.id}');
        if (immediateDrag) {
          return Draggable<String>(
            key: key,
            data: card.id,
            feedback: feedback,
            onDragStarted: () => onDragStarted(card.id),
            onDragUpdate: (d) => onDragMoved(d.delta.distance),
            onDragCompleted: () => onDragEnded(card.id),
            onDraggableCanceled: (_, _) => onDragEnded(card.id),
            child: child,
          );
        }
        return LongPressDraggable<String>(
          key: key,
          delay: tcgBinderLongPressDelay,
          data: card.id,
          feedback: feedback,
          onDragStarted: () => onDragStarted(card.id),
          onDragUpdate: (d) => onDragMoved(d.delta.distance),
          onDragCompleted: () => onDragEnded(card.id),
          onDraggableCanceled: (_, _) => onDragEnded(card.id),
          child: child,
        );
      },
    );
  }

  Widget _face({required bool hovered}) {
    final card = item;
    final highlight = hovered || picked;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 120),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        boxShadow: [
          if (hovered)
            BoxShadow(
              color: Colors.amber.withValues(alpha: 0.65),
              blurRadius: 16,
              spreadRadius: 2,
            ),
        ],
      ),
      child: Material(
        // Fond opaque au survol : le halo reste autour de la pochette.
        color: card == null
            ? (hovered
                ? const Color(0xFF34343C)
                : Colors.white.withValues(alpha: 0.04))
            : Colors.transparent,
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          onTap: onTap,
          mouseCursor: _cursor,
          borderRadius: BorderRadius.circular(8),
          child: DecoratedBox(
            position: DecorationPosition.foreground,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: highlight
                    ? Colors.amber
                    : Colors.white.withValues(alpha: card == null ? 0.12 : 0.1),
                width: highlight ? 2 : 1,
              ),
            ),
            child: card == null
                ? const Center(child: Icon(Icons.add, color: Colors.white38))
                : ClipRRect(
                    borderRadius: BorderRadius.circular(7),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        _CardArt(item: card),
                        if (quantity > 1) _QuantityBadge(quantity: quantity),
                      ],
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}

class _CardArt extends StatelessWidget {
  final CollectionItem item;

  const _CardArt({required this.item});

  @override
  Widget build(BuildContext context) {
    final url = item.imageUrl;
    if (url != null && url.isNotEmpty) {
      return BggNetworkImage(url: url, fit: BoxFit.cover);
    }
    return ColoredBox(
      color: const Color(0xFF16161B),
      child: Center(
        child: Text(
          item.title,
          textAlign: TextAlign.center,
          maxLines: 3,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(color: Colors.white70, fontSize: 11),
        ),
      ),
    );
  }
}

class _QuantityBadge extends StatelessWidget {
  final int quantity;

  const _QuantityBadge({required this.quantity});

  @override
  Widget build(BuildContext context) {
    return Positioned(
      right: 4,
      top: 4,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.72),
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(
          '×$quantity',
          style: const TextStyle(
            color: Colors.white,
            fontSize: 11,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
    );
  }
}

/// Carte en main : légèrement inclinée, avec ombre portée.
class _DragFeedback extends StatelessWidget {
  final CollectionItem item;
  final Size size;

  const _DragFeedback({required this.item, required this.size});

  @override
  Widget build(BuildContext context) {
    return Transform.rotate(
      angle: 0.07,
      child: Material(
        key: const ValueKey('binder_drag_feedback'),
        color: Colors.transparent,
        elevation: 16,
        shadowColor: Colors.black,
        borderRadius: BorderRadius.circular(8),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: SizedBox(
            width: size.width,
            height: size.height,
            child: _CardArt(item: item),
          ),
        ),
      ),
    );
  }
}

/// Zone autour d'une flèche : tourne la page si une carte y reste suspendue.
class TcgBinderPageDropZone extends StatefulWidget {
  final bool enabled;
  final VoidCallback onTurn;
  final Widget Function(BuildContext context, bool hovering) builder;

  const TcgBinderPageDropZone({
    super.key,
    required this.enabled,
    required this.onTurn,
    required this.builder,
  });

  @override
  State<TcgBinderPageDropZone> createState() => _TcgBinderPageDropZoneState();
}

class _TcgBinderPageDropZoneState extends State<TcgBinderPageDropZone> {
  Timer? _timer;

  void _start() {
    _timer?.cancel();
    _timer = Timer.periodic(tcgBinderPageHoverDelay, (_) {
      if (mounted && widget.enabled) widget.onTurn();
    });
  }

  void _stop() {
    _timer?.cancel();
    _timer = null;
  }

  @override
  void dispose() {
    _stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return DragTarget<String>(
      onWillAcceptWithDetails: (_) {
        _start();
        return true;
      },
      onLeave: (_) => _stop(),
      onAcceptWithDetails: (_) => _stop(),
      builder: (context, candidates, _) =>
          widget.builder(context, candidates.isNotEmpty && widget.enabled),
    );
  }
}
