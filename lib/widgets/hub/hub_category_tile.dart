import 'package:flutter/material.dart';

/// Tuile hub sombre, inspirée de la ludothèque Jeux de société.
class HubCategoryTile extends StatefulWidget {
  final String label;
  final IconData icon;
  final Color color;
  final String countLabel;
  final String? wishLabel;
  final String? extraLabel;
  final bool compact;
  final VoidCallback onTap;

  const HubCategoryTile({
    super.key,
    required this.label,
    required this.icon,
    required this.color,
    required this.countLabel,
    this.wishLabel,
    this.extraLabel,
    this.compact = false,
    required this.onTap,
  });

  @override
  State<HubCategoryTile> createState() => _HubCategoryTileState();
}

class _HubCategoryTileState extends State<HubCategoryTile> {
  bool _hover = false;

  static const _fill = Color(0xFF16161B);
  static const _fillHover = Color(0xFF1C1C22);

  @override
  Widget build(BuildContext context) {
    final compact = widget.compact;
    final iconSize = compact ? 26.0 : 34.0;
    final haloPad = compact ? 10.0 : 14.0;
    final borderColor = _hover
        ? widget.color.withValues(alpha: 0.72)
        : Colors.white.withValues(alpha: 0.08);

    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        curve: Curves.easeOut,
        decoration: BoxDecoration(
          color: _hover ? _fillHover : _fill,
          borderRadius: BorderRadius.circular(compact ? 16 : 20),
          border: Border.all(color: borderColor, width: _hover ? 1.4 : 1),
          boxShadow: _hover
              ? [
                  BoxShadow(
                    color: widget.color.withValues(alpha: 0.18),
                    blurRadius: 18,
                    spreadRadius: 0,
                  ),
                ]
              : null,
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: widget.onTap,
            borderRadius: BorderRadius.circular(compact ? 16 : 20),
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: compact ? 8 : 10,
                vertical: compact ? 10 : 12,
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    padding: EdgeInsets.all(haloPad),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(
                        colors: [
                          widget.color.withValues(alpha: _hover ? 0.34 : 0.22),
                          widget.color.withValues(alpha: 0.04),
                        ],
                      ),
                    ),
                    child: Icon(
                      widget.icon,
                      size: iconSize,
                      color: widget.color,
                    ),
                  ),
                  SizedBox(height: compact ? 8 : 10),
                  Text(
                    widget.label,
                    maxLines: compact ? 1 : 2,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                      fontSize: compact ? 12.5 : 14,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    widget.countLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: compact ? 11 : 12,
                      fontWeight: FontWeight.w600,
                      color: widget.color.withValues(alpha: 0.92),
                    ),
                  ),
                  if (widget.wishLabel != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      widget.wishLabel!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 10.5,
                        color: Colors.amber.shade200,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                  if (widget.extraLabel != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      widget.extraLabel!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: compact ? 10 : 10.5,
                        color: Colors.green.shade300,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
