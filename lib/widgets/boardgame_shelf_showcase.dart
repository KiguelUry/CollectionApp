import 'package:flutter/material.dart';

import '../models/boardgame_shelf_config.dart';
import '../models/collection_item.dart';
import 'bgg_network_image.dart';
import 'boardgame_kallax_wood.dart';

/// Ludothèque 32 cases — même composition U que l’accueil jeux de société.
class BoardgameShelfShowcase extends StatefulWidget {
  const BoardgameShelfShowcase({
    super.key,
    required this.config,
    required this.itemsById,
    this.onOpenItem,
    this.onOpenPreview,
    this.onCustomize,
    this.title = 'Ludothèque',
    this.readOnly = true,
  });

  final BoardgameShelfConfig config;
  final Map<String, CollectionItem> itemsById;
  final void Function(CollectionItem item)? onOpenItem;
  final void Function(BoardgameShelfCubbyPreview preview)? onOpenPreview;
  final VoidCallback? onCustomize;
  final String title;
  final bool readOnly;

  @override
  State<BoardgameShelfShowcase> createState() => _BoardgameShelfShowcaseState();
}

class _BoardgameShelfShowcaseState extends State<BoardgameShelfShowcase> {
  late final PageController _pageCtrl = PageController(initialPage: 1);
  int _page = 1;

  @override
  void dispose() {
    _pageCtrl.dispose();
    super.dispose();
  }

  KallaxWoodColors get _wood =>
      KallaxWoodColors.fromThemeName(widget.config.woodTheme);

  @override
  Widget build(BuildContext context) {
    final filled = widget.config.cubbyItemIds.whereType<String>().length;
    final previewFilled =
        widget.config.cubbyPreviews.whereType<BoardgameShelfCubbyPreview>().length;
    if (filled == 0 && previewFilled == 0) return const SizedBox.shrink();

    final width = MediaQuery.sizeOf(context).width;
    final isMobile = width < 640;
    final count = filled > previewFilled ? filled : previewFilled;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Icon(Icons.shelves, color: Color(0xFFF59E0B), size: 20),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                widget.title,
                style: const TextStyle(
                  color: Color(0xFFF4F4F5),
                  fontWeight: FontWeight.w700,
                  fontSize: 15,
                ),
              ),
            ),
            Text(
              '$count / 32',
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.45),
                fontSize: 12,
              ),
            ),
            if (widget.onCustomize != null) ...[
              const SizedBox(width: 8),
              TextButton(
                onPressed: widget.onCustomize,
                style: TextButton.styleFrom(
                  foregroundColor: const Color(0xFFF59E0B),
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
                child: const Text(
                  'Personnaliser',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: isMobile ? 380 : 340,
          child: isMobile ? _mobilePager() : _desktopU(),
        ),
      ],
    );
  }

  /// Même proportions que [_BoardgameRoomHeroState._buildUShapedWoodenShelf].
  Widget _desktopU() {
    Widget wing({
      required List<int> indices,
      required int cols,
      required Alignment hinge,
      required double rotY,
      required bool hingeOnRight,
    }) {
      return Transform(
        alignment: hinge,
        transform: Matrix4.identity()
          ..setEntry(3, 2, 0.0018)
          ..rotateY(rotY),
        child: Stack(
          fit: StackFit.expand,
          children: [
            _panel(indices, cols: cols, rows: 4),
            Positioned(
              top: 0,
              bottom: 0,
              width: 14,
              left: hingeOnRight ? null : 0,
              right: hingeOnRight ? 0 : null,
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: hingeOnRight
                          ? Alignment.centerLeft
                          : Alignment.centerRight,
                      end: hingeOnRight
                          ? Alignment.centerRight
                          : Alignment.centerLeft,
                      colors: [
                        Colors.black.withValues(alpha: 0.0),
                        Colors.black.withValues(alpha: 0.22),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          flex: 4, // 2 cols × 2 — comme l’accueil
          child: wing(
            indices: BoardgameShelfConfig.leftIndices,
            cols: 2,
            hinge: Alignment.centerRight,
            rotY: -0.30,
            hingeOnRight: true,
          ),
        ),
        const SizedBox(width: 3),
        Expanded(
          flex: 9,
          child: _panel(
            BoardgameShelfConfig.centerIndices,
            cols: 4,
            rows: 4,
          ),
        ),
        const SizedBox(width: 3),
        Expanded(
          flex: 4,
          child: wing(
            indices: BoardgameShelfConfig.rightIndices,
            cols: 2,
            hinge: Alignment.centerLeft,
            rotY: 0.30,
            hingeOnRight: false,
          ),
        ),
      ],
    );
  }

  Widget _mobilePager() {
    final pages = [
      (BoardgameShelfConfig.leftIndices, 2, 4, 'Gauche'),
      (BoardgameShelfConfig.centerIndices, 4, 4, 'Centre'),
      (BoardgameShelfConfig.rightIndices, 2, 4, 'Droite'),
    ];
    return Column(
      children: [
        Expanded(
          child: PageView.builder(
            controller: _pageCtrl,
            itemCount: 3,
            onPageChanged: (i) => setState(() => _page = i),
            itemBuilder: (_, i) {
              final p = pages[i];
              return _panel(p.$1, cols: p.$2, rows: p.$3, lockRef: true);
            },
          ),
        ),
        const SizedBox(height: 6),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            for (var i = 0; i < 3; i++) ...[
              if (i > 0) const SizedBox(width: 10),
              Text(
                pages[i].$4,
                style: TextStyle(
                  color: i == _page
                      ? const Color(0xFFF59E0B)
                      : Colors.white.withValues(alpha: 0.4),
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }

  Widget _panel(
    List<int> indices, {
    required int cols,
    required int rows,
    bool lockRef = false,
  }) {
    return KallaxSquareGrid(
      cols: cols,
      rows: rows,
      wood: _wood,
      lockToReferenceGrid: lockRef,
      plank: 5.5,
      outerPad: 7,
      outerRadius: 4,
      cellBuilder: (context, r, c) {
        final index = indices[r * cols + c];
        return KallaxNiche(
          wood: _wood,
          child: _cellContent(index),
        );
      },
    );
  }

  Widget _cellContent(int index) {
    final id = index < widget.config.cubbyItemIds.length
        ? widget.config.cubbyItemIds[index]
        : null;
    final item = id == null ? null : widget.itemsById[id];
    final preview = index < widget.config.cubbyPreviews.length
        ? widget.config.cubbyPreviews[index]
        : null;
    final title = item?.title ?? preview?.title;
    final imageUrl = item?.imageUrl ?? preview?.imageUrl;

    VoidCallback? onTap;
    if (item != null && widget.onOpenItem != null) {
      onTap = () => widget.onOpenItem!(item);
    } else if (preview != null &&
        preview.id.isNotEmpty &&
        widget.onOpenPreview != null) {
      onTap = () => widget.onOpenPreview!(preview);
    }

    final art = imageUrl != null && imageUrl.isNotEmpty
        ? Align(
            alignment: Alignment.bottomCenter,
            child: AspectRatio(
              aspectRatio: 1,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(3),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.4),
                      blurRadius: 3,
                      offset: const Offset(0, 1),
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(3),
                  child: BggNetworkImage(
                    url: imageUrl,
                    fit: BoxFit.contain,
                    boxedCover: true,
                    compact: true,
                    cacheWidth: 180,
                  ),
                ),
              ),
            ),
          )
        : Center(
            child: title != null && title.isNotEmpty
                ? Text(
                    title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.45),
                      fontSize: 9,
                    ),
                  )
                : Icon(
                    Icons.inventory_2_outlined,
                    size: 16,
                    color: Colors.white.withValues(alpha: 0.2),
                  ),
          );

    if (onTap == null) return art;
    return GestureDetector(onTap: onTap, child: art);
  }
}
