import 'package:flutter/material.dart';

import '../models/boardgame_shelf_config.dart';
import '../models/collection_item.dart';
import 'bgg_network_image.dart';

/// Armoire 24 cases en lecture seule (profil / amis).
class BoardgameShelfShowcase extends StatefulWidget {
  const BoardgameShelfShowcase({
    super.key,
    required this.config,
    required this.itemsById,
    this.onOpenItem,
    this.title = 'Armoire ludothèque',
  });

  final BoardgameShelfConfig config;
  final Map<String, CollectionItem> itemsById;
  final void Function(CollectionItem item)? onOpenItem;
  final String title;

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

  Color get _woodLight {
    switch (widget.config.woodTheme) {
      case 'lightOak':
        return const Color(0xFFC99D68);
      case 'darkWalnut':
        return const Color(0xFF5A3B28);
      case 'anthracite':
        return const Color(0xFF3F3F46);
      default:
        return const Color(0xFF8C5A34);
    }
  }

  Color get _woodDark {
    switch (widget.config.woodTheme) {
      case 'lightOak':
        return const Color(0xFF8C663B);
      case 'darkWalnut':
        return const Color(0xFF2C1B12);
      case 'anthracite':
        return const Color(0xFF27272A);
      default:
        return const Color(0xFF4E2F18);
    }
  }

  @override
  Widget build(BuildContext context) {
    final filled = widget.config.cubbyItemIds.whereType<String>().length;
    if (filled == 0) return const SizedBox.shrink();

    final width = MediaQuery.sizeOf(context).width;
    final isMobile = width < 640;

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
                '$filled / 32',
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.45),
                  fontSize: 12,
                ),
              ),
          ],
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: isMobile ? 360 : 320,
          child: isMobile ? _mobilePager() : _desktopU(),
        ),
      ],
    );
  }

  Widget _desktopU() {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          flex: 2,
          child: Transform(
            alignment: Alignment.centerRight,
            transform: Matrix4.identity()
              ..setEntry(3, 2, 0.00055)
              ..rotateY(-0.14),
            child: _panel(
              BoardgameShelfConfig.leftIndices,
              cols: 2,
              rows: 4,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          flex: 4,
          child: _panel(
            BoardgameShelfConfig.centerIndices,
            cols: 4,
            rows: 4,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          flex: 2,
          child: Transform(
            alignment: Alignment.centerLeft,
            transform: Matrix4.identity()
              ..setEntry(3, 2, 0.00055)
              ..rotateY(0.14),
            child: _panel(
              BoardgameShelfConfig.rightIndices,
              cols: 2,
              rows: 4,
            ),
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
              return _panel(p.$1, cols: p.$2, rows: p.$3);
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

  Widget _panel(List<int> indices, {required int cols, required int rows}) {
    return Container(
      padding: const EdgeInsets.all(7),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [_woodLight, _woodDark],
        ),
      ),
      child: Column(
        children: [
          for (var r = 0; r < rows; r++) ...[
            if (r > 0) const SizedBox(height: 4),
            Expanded(
              child: Row(
                children: [
                  for (var c = 0; c < cols; c++) ...[
                    if (c > 0) const SizedBox(width: 4),
                    Expanded(child: _cell(indices[r * cols + c])),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _cell(int index) {
    final id = index < widget.config.cubbyItemIds.length
        ? widget.config.cubbyItemIds[index]
        : null;
    final item = id == null ? null : widget.itemsById[id];
    return Material(
      color: const Color(0xFF1A120C),
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: item == null || widget.onOpenItem == null
            ? null
            : () => widget.onOpenItem!(item),
        child: Padding(
          padding: const EdgeInsets.all(3),
          child: item?.imageUrl != null && item!.imageUrl!.isNotEmpty
              ? ClipRRect(
                  borderRadius: BorderRadius.circular(5),
                  child: BggNetworkImage(
                    url: item.imageUrl!,
                    fit: BoxFit.contain,
                    boxedCover: true,
                    compact: true,
                    cacheWidth: 180,
                  ),
                )
              : Center(
                  child: Icon(
                    Icons.inventory_2_outlined,
                    size: 16,
                    color: Colors.white.withValues(alpha: 0.2),
                  ),
                ),
        ),
      ),
    );
  }
}
