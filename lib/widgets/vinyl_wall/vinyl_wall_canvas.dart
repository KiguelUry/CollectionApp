import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../../models/collection_item.dart';
import '../../services/vinyl_wall_service.dart';
import 'vinyl_hook_frame.dart';
import 'vinyl_wall_controller.dart';

/// Placement libre (PC) : calque posé sur toute la page d'accueil.
///
/// Hors mode « Arranger », seuls les cadres captent le clic ; la molette et
/// le reste de la page fonctionnent normalement.
class VinylWallCanvas extends StatefulWidget {
  const VinylWallCanvas({
    super.key,
    required this.controller,
    required this.area,
    required this.scale,
    required this.arranging,
    required this.onOpen,
    required this.onAdd,
    required this.onChange,
    required this.onRemove,
  });

  final VinylWallController controller;

  /// Zone d'accrochage, dans le repère de ce calque.
  final Rect area;
  final double scale;
  final bool arranging;
  final void Function(CollectionItem item) onOpen;
  final VoidCallback onAdd;
  final void Function(String hookId) onChange;
  final void Function(String hookId) onRemove;

  @override
  State<VinylWallCanvas> createState() => _VinylWallCanvasState();
}

class _VinylWallCanvasState extends State<VinylWallCanvas> {
  String? _selected;
  String? _dragging;
  String? _hovered;
  Offset _grab = Offset.zero;

  @override
  void didUpdateWidget(covariant VinylWallCanvas oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.arranging) {
      _selected = null;
      _dragging = null;
    }
  }

  Size _boxOf(VinylHook hook) =>
      VinylWallGeometry.boxFor(hook.size.sleeve * widget.scale);

  Offset _topLeft(VinylHook hook) =>
      widget.area.topLeft +
      VinylWallGeometry.resolve(
        hook.x,
        hook.y,
        widget.area.size,
        _boxOf(hook),
      );

  Offset _local(Offset global) =>
      (context.findRenderObject()! as RenderBox).globalToLocal(global);

  void _dragStart(VinylHook hook, DragStartDetails details) {
    _grab = _local(details.globalPosition) - _topLeft(hook);
    widget.controller.raise(hook.id);
    setState(() {
      _selected = hook.id;
      _dragging = hook.id;
    });
  }

  void _dragUpdate(VinylHook hook, DragUpdateDetails details) {
    final at = VinylWallGeometry.normalize(
      _local(details.globalPosition) - _grab - widget.area.topLeft,
      widget.area.size,
      _boxOf(hook),
    );
    widget.controller.moveTo(hook.id, at.x, at.y);
  }

  void _dragEnd() {
    if (_dragging == null) return;
    widget.controller.commit();
    setState(() => _dragging = null);
  }

  @override
  Widget build(BuildContext context) {
    final hung = widget.controller.hung;
    HungVinyl? selected;
    for (final h in hung) {
      if (h.hook.id == _selected) selected = h;
    }

    return Stack(
      clipBehavior: Clip.none,
      children: [
        if (widget.arranging)
          Positioned.fromRect(
            rect: widget.area,
            child: IgnorePointer(
              child: DecoratedBox(
                key: const ValueKey('vinyl-wall-area'),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: Theme.of(context)
                        .colorScheme
                        .primary
                        .withValues(alpha: 0.35),
                  ),
                ),
              ),
            ),
          ),
        for (final h in hung) _buildHook(h),
        if (hung.isEmpty) _buildEmpty(),
        if (widget.arranging && selected != null && _dragging == null)
          _buildActions(selected.hook),
      ],
    );
  }

  Widget _buildHook(HungVinyl h) {
    final hook = h.hook;
    final box = _boxOf(hook);
    final at = _topLeft(hook);
    final dragging = _dragging == hook.id;
    final artist = vinylArtist(h.item);
    final label =
        artist.isEmpty ? h.item.title : '$artist — ${h.item.title}';

    Widget child = VinylHookFrame(
      item: h.item,
      sleeve: hook.size.sleeve * widget.scale,
      tilt: hook.tilt,
      peek: _hovered == hook.id || dragging,
      lifted: dragging,
      highlighted: widget.arranging && _selected == hook.id,
    );

    if (widget.arranging) {
      child = RawGestureDetector(
        behavior: HitTestBehavior.opaque,
        gestures: {
          _EagerPanRecognizer:
              GestureRecognizerFactoryWithHandlers<_EagerPanRecognizer>(
            _EagerPanRecognizer.new,
            (r) => r
              ..dragStartBehavior = DragStartBehavior.down
              ..onStart = (d) {
                _dragStart(hook, d);
              }
              ..onUpdate = (d) {
                _dragUpdate(hook, d);
              }
              ..onEnd = (_) {
                _dragEnd();
              }
              ..onCancel = _dragEnd,
          ),
        },
        child: child,
      );
    } else {
      child = Tooltip(
        message: label,
        waitDuration: const Duration(milliseconds: 500),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => widget.onOpen(h.item),
          child: child,
        ),
      );
    }

    return Positioned(
      key: ValueKey('vinyl-hook-${hook.id}'),
      left: at.dx,
      top: at.dy,
      width: box.width,
      height: box.height,
      child: Semantics(
        button: true,
        label: label,
        child: MouseRegion(
          cursor: !widget.arranging
              ? SystemMouseCursors.click
              : dragging
                  ? SystemMouseCursors.grabbing
                  : SystemMouseCursors.grab,
          onEnter: (_) => setState(() => _hovered = hook.id),
          onExit: (_) {
            if (_hovered == hook.id) setState(() => _hovered = null);
          },
          child: RepaintBoundary(child: child),
        ),
      ),
    );
  }

  Widget _buildEmpty() {
    final sleeve = VinylHookSize.medium.sleeve * widget.scale;
    final box = VinylWallGeometry.boxFor(sleeve);
    final at = widget.area.topLeft +
        VinylWallGeometry.resolve(0, 0.08, widget.area.size, box);
    return Positioned(
      key: const ValueKey('vinyl-wall-empty'),
      left: at.dx,
      top: at.dy,
      width: box.width,
      height: box.height,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = 'empty'),
        onExit: (_) {
          if (_hovered == 'empty') setState(() => _hovered = null);
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onAdd,
          child: VinylHookFrame(
            sleeve: sleeve,
            tilt: -2,
            highlighted: _hovered == 'empty',
          ),
        ),
      ),
    );
  }

  Widget _buildActions(VinylHook hook) {
    const width = 200.0;
    const height = 44.0;
    final box = _boxOf(hook);
    final at = _topLeft(hook);
    final frame = VinylHookFrame.frameRect(hook.size.sleeve * widget.scale);
    var top = at.dy + box.height - 6;
    if (top + height > widget.area.bottom) {
      top = at.dy + frame.bottom - height - 8;
    }
    final maxLeft = math.max(widget.area.left, widget.area.right - width);
    final left = (at.dx + frame.center.dx - width / 2)
        .clamp(widget.area.left, maxLeft)
        .toDouble();

    Widget button(String tooltip, IconData icon, VoidCallback onPressed) {
      return IconButton(
        tooltip: tooltip,
        onPressed: onPressed,
        iconSize: 20,
        mouseCursor: SystemMouseCursors.click,
        style: IconButton.styleFrom(
          minimumSize: const Size(48, 44),
          maximumSize: const Size(48, 44),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
        padding: EdgeInsets.zero,
        icon: Icon(icon),
      );
    }

    return Positioned(
      key: const ValueKey('vinyl-hook-actions'),
      left: left,
      top: top,
      width: width,
      height: height,
      child: Material(
        elevation: 6,
        color: Theme.of(context).colorScheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(22),
        child: Row(
          children: [
            button(
              'Changer de vinyle',
              Icons.swap_horiz_rounded,
              () => widget.onChange(hook.id),
            ),
            button(
              'Taille : ${hook.size.label}',
              Icons.photo_size_select_large_rounded,
              () => widget.controller.cycleSize(hook.id),
            ),
            button(
              'Incliner',
              Icons.rotate_right_rounded,
              () => widget.controller.cycleTilt(hook.id),
            ),
            button(
              'Décrocher',
              Icons.delete_outline_rounded,
              () => widget.onRemove(hook.id),
            ),
          ],
        ),
      ),
    );
  }
}

/// Prend le geste dès l'appui : le défilement ne vole pas le glisser.
class _EagerPanRecognizer extends PanGestureRecognizer {
  @override
  void addAllowedPointer(PointerDownEvent event) {
    super.addAllowedPointer(event);
    resolve(GestureDisposition.accepted);
  }
}
