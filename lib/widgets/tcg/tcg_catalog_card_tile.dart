import 'package:flutter/material.dart';

import '../bgg_network_image.dart';

/// Tuile catalogue sombre (même DA que Mes cartes).
class TcgCatalogCardTile extends StatefulWidget {
  final String name;
  final String? imageUrl;
  final String? subtitle;
  final Color accent;
  final bool owned;
  final bool inWishlist;
  final bool selected;
  final bool selectionMode;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final VoidCallback? onQuickAdd;
  final VoidCallback? onQuickWishlist;

  const TcgCatalogCardTile({
    super.key,
    required this.name,
    this.imageUrl,
    this.subtitle,
    required this.accent,
    this.owned = false,
    this.inWishlist = false,
    this.selected = false,
    this.selectionMode = false,
    required this.onTap,
    this.onLongPress,
    this.onQuickAdd,
    this.onQuickWishlist,
  });

  @override
  State<TcgCatalogCardTile> createState() => _TcgCatalogCardTileState();
}

class _TcgCatalogCardTileState extends State<TcgCatalogCardTile> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: widget.onTap,
          onLongPress: widget.onLongPress,
          borderRadius: BorderRadius.circular(12),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            decoration: BoxDecoration(
              color: _hover ? const Color(0xFF1C1C22) : const Color(0xFF16161B),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: widget.selected
                    ? widget.accent
                    : _hover
                        ? Colors.white.withValues(alpha: 0.22)
                        : Colors.white.withValues(alpha: 0.08),
                width: widget.selected || _hover ? 1.3 : 1,
              ),
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(8, 8, 8, 4),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        Align(
                          alignment: Alignment.center,
                          child: AspectRatio(
                            aspectRatio: 63 / 88,
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(8),
                              child: widget.imageUrl != null &&
                                      widget.imageUrl!.isNotEmpty
                                  ? BggNetworkImage(
                                      url: widget.imageUrl!,
                                      fit: BoxFit.contain,
                                    )
                                  : ColoredBox(
                                      color: const Color(0xFF1C1C22),
                                      child: Icon(
                                        Icons.style,
                                        color: widget.accent
                                            .withValues(alpha: 0.45),
                                      ),
                                    ),
                            ),
                          ),
                        ),
                        if (widget.selectionMode)
                          Positioned(
                            top: 4,
                            left: 4,
                            child: Icon(
                              widget.selected
                                  ? Icons.check_circle
                                  : Icons.circle_outlined,
                              color: widget.selected
                                  ? widget.accent
                                  : Colors.white54,
                              size: 20,
                            ),
                          ),
                        if (widget.onQuickWishlist != null &&
                            !widget.selectionMode)
                          Positioned(
                            top: 2,
                            left: 2,
                            child: Material(
                              color: widget.inWishlist
                                  ? Colors.red.shade600
                                  : Colors.black.withValues(alpha: 0.45),
                              shape: const CircleBorder(),
                              child: InkWell(
                                onTap: widget.onQuickWishlist,
                                customBorder: const CircleBorder(),
                                child: Padding(
                                  padding: const EdgeInsets.all(4),
                                  child: Icon(
                                    widget.inWishlist
                                        ? Icons.favorite
                                        : Icons.favorite_border,
                                    size: 14,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        if (!widget.selectionMode &&
                            (widget.onQuickAdd != null || widget.owned))
                          Positioned(
                            top: 2,
                            right: 2,
                            child: widget.owned && widget.onQuickAdd == null
                                ? Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: Colors.green.shade700,
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: const Text(
                                      '✓ Possédée',
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontSize: 9,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  )
                                : Material(
                                    color: widget.owned
                                        ? Colors.green.shade700
                                        : widget.accent,
                                    shape: const CircleBorder(),
                                    child: InkWell(
                                      onTap: widget.onQuickAdd,
                                      customBorder: const CircleBorder(),
                                      child: Padding(
                                        padding: const EdgeInsets.all(4),
                                        child: Icon(
                                          widget.owned
                                              ? Icons.check
                                              : Icons.add,
                                          size: 14,
                                          color: Colors.white,
                                        ),
                                      ),
                                    ),
                                  ),
                          ),
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 2, 8, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          height: 1.15,
                          fontWeight: FontWeight.w700,
                          color: Colors.white.withValues(alpha: 0.94),
                        ),
                      ),
                      if (widget.subtitle != null &&
                          widget.subtitle!.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          widget.subtitle!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 10.5,
                            height: 1.15,
                            color: Colors.white.withValues(alpha: 0.55),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
