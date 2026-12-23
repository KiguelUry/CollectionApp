import 'package:flutter/material.dart';

import '../../models/collection_item.dart';
import '../../services/vinyl_wall_service.dart';
import 'vinyl_hook_frame.dart';
import 'vinyl_wall_controller.dart';

enum _HookMenu { change, tilt, remove }

/// Présentation mobile : les mêmes vinyles sur une cimaise à faire défiler.
///
/// Pas de glisser libre ici, le défilement de la page reste intact.
class VinylWallStrip extends StatelessWidget {
  const VinylWallStrip({
    super.key,
    required this.controller,
    required this.onOpen,
    required this.onAdd,
    required this.onChange,
    required this.onRemove,
  });

  final VinylWallController controller;
  final void Function(CollectionItem item) onOpen;
  final VoidCallback onAdd;
  final void Function(String hookId) onChange;
  final void Function(String hookId) onRemove;

  static const double _sleeve = 120;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final hung = controller.hung;
    final box = VinylWallGeometry.boxFor(_sleeve);
    final textScale = MediaQuery.textScalerOf(context);
    final caption = textScale.scale(11) * 1.5 + textScale.scale(10) * 1.5;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Expanded(
              child: Text(
                'Mon mur',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
              ),
            ),
            if (hung.isNotEmpty)
              TextButton.icon(
                onPressed: onAdd,
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('Accrocher un vinyle'),
              ),
          ],
        ),
        const SizedBox(height: 6),
        Container(
          height: box.height + caption + 16,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                scheme.surfaceContainerHighest.withValues(alpha: 0.7),
                scheme.surfaceContainerLow.withValues(alpha: 0.4),
              ],
            ),
          ),
          child: hung.isEmpty
              ? Center(
                  child: Semantics(
                    button: true,
                    child: GestureDetector(
                      key: const ValueKey('vinyl-wall-empty'),
                      onTap: onAdd,
                      child: const VinylHookFrame(sleeve: _sleeve, tilt: -2),
                    ),
                  ),
                )
              : ListView.builder(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.fromLTRB(4, 8, 4, 8),
                  itemCount: hung.length,
                  itemBuilder: (context, i) =>
                      _buildHook(context, hung[i], box),
                ),
        ),
      ],
    );
  }

  Widget _buildHook(BuildContext context, HungVinyl h, Size box) {
    final scheme = Theme.of(context).colorScheme;
    final frame = VinylHookFrame.frameRect(_sleeve);
    final artist = vinylArtist(h.item);
    final hookId = h.hook.id;

    return SizedBox(
      key: ValueKey('vinyl-hook-$hookId'),
      width: box.width,
      child: Stack(
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                button: true,
                label: h.item.title,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => onOpen(h.item),
                  child: VinylHookFrame(
                    item: h.item,
                    sleeve: _sleeve,
                    tilt: h.hook.tilt,
                  ),
                ),
              ),
              Padding(
                padding: EdgeInsets.only(left: frame.left, right: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      h.item.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (artist.isNotEmpty)
                      Text(
                        artist,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 10,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
          Positioned(
            left: frame.right - 36,
            top: frame.bottom - 36,
            width: 40,
            height: 40,
            child: PopupMenuButton<_HookMenu>(
              tooltip: 'Options du crochet',
              padding: EdgeInsets.zero,
              icon: const DecoratedBox(
                decoration: BoxDecoration(
                  color: Color(0xCC000000),
                  shape: BoxShape.circle,
                ),
                child: Padding(
                  padding: EdgeInsets.all(3),
                  child: Icon(
                    Icons.more_horiz_rounded,
                    size: 18,
                    color: Colors.white,
                  ),
                ),
              ),
              onSelected: (action) {
                switch (action) {
                  case _HookMenu.change:
                    onChange(hookId);
                  case _HookMenu.tilt:
                    controller.cycleTilt(hookId);
                  case _HookMenu.remove:
                    onRemove(hookId);
                }
              },
              itemBuilder: (_) => const [
                PopupMenuItem(
                  value: _HookMenu.change,
                  child: Text('Changer de vinyle'),
                ),
                PopupMenuItem(value: _HookMenu.tilt, child: Text('Incliner')),
                PopupMenuItem(
                  value: _HookMenu.remove,
                  child: Text('Décrocher'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
