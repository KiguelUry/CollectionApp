import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../models/collection_item.dart';
import '../../services/vinyl_wall_service.dart';
import '../centered_content_container.dart';
import 'vinyl_wall_canvas.dart';
import 'vinyl_wall_controller.dart';
import 'vinyl_wall_picker.dart';
import 'vinyl_wall_strip.dart';

/// Page défilante du hub musique, avec son mur de vinyles.
///
/// Large : les vinyles s'accrochent n'importe où sur la page (surtout dans les
/// marges). Étroit : une cimaise sous l'orbite. Tant que [data] est `null`
/// (chargement ou échec), la page est rendue sans mur.
class VinylWallHome extends StatefulWidget {
  const VinylWallHome({
    super.key,
    required this.data,
    required this.onOpenItem,
    required this.header,
    required this.children,
    required this.padding,
    this.maxContentWidth = 1200,
  });

  final VinylWallSnapshot? data;
  final void Function(CollectionItem item) onOpenItem;

  /// Orbite des disques.
  final Widget header;

  /// Reste de la page.
  final List<Widget> children;
  final EdgeInsets padding;
  final double maxContentWidth;

  /// Largeur à partir de laquelle le placement libre est proposé.
  static const double wideBreakpoint = 900;

  @override
  State<VinylWallHome> createState() => _VinylWallHomeState();
}

class _VinylWallHomeState extends State<VinylWallHome> {
  static const double _gutter = 240;
  static const double _minContent = 680;
  static const double _toolbarBand = 56;

  final _controller = VinylWallController();
  bool _arranging = false;
  String? _userId;

  /// Dernier mur large affiché, pour placer les nouveaux vinyles.
  Size _wallSize = VinylWallController.referenceWall;
  double _scale = 1;

  @override
  void initState() {
    super.initState();
    _controller.update(widget.data);
    _controller.addListener(_rebuild);
  }

  @override
  void didUpdateWidget(covariant VinylWallHome oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncArranging(widget.data);
    // L'inventaire arrive pendant ce build : ne rien notifier maintenant.
    if (!identical(oldWidget.data, widget.data)) {
      _controller.update(widget.data);
    }
  }

  @override
  void dispose() {
    _controller.removeListener(_rebuild);
    _controller.dispose();
    super.dispose();
  }

  void _rebuild() {
    if (!mounted) return;
    setState(() => _syncArranging(widget.data));
  }

  /// Le mode « Arranger » s'arrête quand le mur se vide ou change de compte.
  void _syncArranging(VinylWallSnapshot? data) {
    if (_controller.hung.isEmpty || data?.userId != _userId) {
      _arranging = false;
    }
    _userId = data?.userId ?? _userId;
  }

  Future<CollectionItem?> _pick() => showVinylWallPicker(
        context,
        vinyls: _controller.vinyls,
        hungIds: _controller.hungItemIds,
      );

  Future<void> _add() async {
    if (_controller.isFull) {
      _toast('Le mur est plein (${VinylWallService.maxHooks} vinyles).');
      return;
    }
    final item = await _pick();
    if (item == null || !mounted) return;
    _controller.add(item, wall: _wallSize, scale: _scale);
  }

  Future<void> _change(String hookId) async {
    final item = await _pick();
    if (item == null || !mounted) return;
    _controller.replace(hookId, item);
  }

  void _remove(String hookId) {
    final undo = _controller.remove(hookId);
    if (undo == null) return;
    _toast(
      'Vinyle décroché (il reste dans votre collection).',
      action: SnackBarAction(label: 'Annuler', onPressed: undo),
    );
  }

  void _toast(String message, {SnackBarAction? action}) {
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 4),
          persist: false,
          action: action,
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final hasHooks = _controller.hung.isNotEmpty;
        final active = _controller.ready &&
            (hasHooks || _controller.vinyls.isNotEmpty);
        final wide = width >= VinylWallHome.wideBreakpoint;
        final freeWall = active && wide;
        final arranging = freeWall && _arranging && hasHooks;
        final padding = widget.padding;

        var contentWidth = width - padding.horizontal;
        var wallHeight = 0.0;
        if (freeWall) {
          contentWidth = math.min(
            contentWidth,
            math.max(_minContent, width - _gutter * 2),
          );
          // Hauteur liée à la fenêtre, pas au contenu : les cadres ne
          // bougent pas quand le journal ou les favoris finissent de charger.
          wallHeight = math.max(640, constraints.maxHeight);
          _scale = (width / 1600).clamp(0.72, 1.0).toDouble();
        }
        final area = Rect.fromLTRB(8, _toolbarBand, width - 8, wallHeight - 8);
        if (freeWall) _wallSize = area.size;

        final content = Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            widget.header,
            if (active && !wide) ...[
              const SizedBox(height: 16),
              VinylWallStrip(
                controller: _controller,
                onOpen: widget.onOpenItem,
                onAdd: _add,
                onChange: _change,
                onRemove: _remove,
              ),
            ],
            ...widget.children,
          ],
        );

        return ListView(
          padding: EdgeInsets.zero,
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                ConstrainedBox(
                  constraints: BoxConstraints(
                    minWidth: width,
                    minHeight: wallHeight,
                  ),
                  child: Padding(
                    padding: padding,
                    child: IgnorePointer(
                      ignoring: arranging,
                      child: AnimatedOpacity(
                        opacity: arranging ? 0.35 : 1,
                        duration: MediaQuery.disableAnimationsOf(context)
                            ? Duration.zero
                            : const Duration(milliseconds: 180),
                        child: CenteredContentContainer(
                          maxWidth: math.min(
                            widget.maxContentWidth,
                            contentWidth,
                          ),
                          child: content,
                        ),
                      ),
                    ),
                  ),
                ),
                if (freeWall) ...[
                  Positioned.fill(
                    child: VinylWallCanvas(
                      controller: _controller,
                      area: area,
                      scale: _scale,
                      arranging: arranging,
                      onOpen: widget.onOpenItem,
                      onAdd: _add,
                      onChange: _change,
                      onRemove: _remove,
                    ),
                  ),
                  Positioned(
                    top: 8,
                    right: 12,
                    child: _Toolbar(
                      arranging: arranging,
                      canArrange: hasHooks,
                      onToggle: () =>
                          setState(() => _arranging = !_arranging),
                      onAdd: _add,
                    ),
                  ),
                ],
              ],
            ),
          ],
        );
      },
    );
  }
}

class _Toolbar extends StatelessWidget {
  const _Toolbar({
    required this.arranging,
    required this.canArrange,
    required this.onToggle,
    required this.onAdd,
  });

  final bool arranging;
  final bool canArrange;
  final VoidCallback onToggle;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final style = ButtonStyle(
      visualDensity: VisualDensity.compact,
      mouseCursor: WidgetStateProperty.all(SystemMouseCursors.click),
    );
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (arranging)
          Padding(
            padding: const EdgeInsets.only(right: 10),
            child: Text(
              'Glissez les cadres',
              style: TextStyle(
                fontSize: 12,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        if (canArrange) ...[
          arranging
              ? FilledButton.icon(
                  style: style,
                  onPressed: onToggle,
                  icon: const Icon(Icons.check_rounded, size: 18),
                  label: const Text('Terminer'),
                )
              : TextButton.icon(
                  style: style,
                  onPressed: onToggle,
                  icon: const Icon(Icons.open_with_rounded, size: 18),
                  label: const Text('Arranger'),
                ),
          const SizedBox(width: 6),
        ],
        FilledButton.tonalIcon(
          style: style,
          onPressed: onAdd,
          icon: const Icon(Icons.add_rounded, size: 18),
          label: const Text('Accrocher un vinyle'),
        ),
      ],
    );
  }
}
