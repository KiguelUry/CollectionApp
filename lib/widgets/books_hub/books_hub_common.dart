import 'package:flutter/material.dart';

import '../collection_cover_image.dart';
import 'books_hub_data.dart';

/// Actions de l'accueil Livres, fournies par l'écran.
class BooksHubActions {
  const BooksHubActions({
    required this.open,
    required this.openSeries,
    required this.searchCatalog,
    required this.scanIsbn,
    required this.markRead,
  });

  final ValueChanged<BooksHubDestination> open;
  final ValueChanged<BooksHubSeries> openSeries;
  final void Function(String? query) searchCatalog;
  final VoidCallback scanIsbn;
  final void Function(BooksHubSeries series, int number) markRead;
}

/// Couleurs de reliure : stables pour une même série.
abstract final class BooksHubPalette {
  static const _cloth = [
    Color(0xFF8E3B46),
    Color(0xFF2F5D62),
    Color(0xFF3D4E81),
    Color(0xFF9C6B30),
    Color(0xFF5E4B7E),
    Color(0xFF2E6B47),
    Color(0xFFA24E32),
    Color(0xFF35607F),
    Color(0xFF7A3E65),
    Color(0xFF4F5D2F),
    Color(0xFF1F6F6B),
    Color(0xFF6B4F4F),
  ];

  static const gold = Color(0xFFF2C14E);
  static const paper = Color(0xFFF1E7D0);

  static int hash(String value) {
    var h = 7;
    for (final unit in value.codeUnits) {
      h = (h * 31 + unit) & 0x3fffffff;
    }
    return h;
  }

  static Color cloth(String key) => _cloth[hash(key) % _cloth.length];
}

/// Zone cliquable avec curseur main, soulèvement au survol et au focus.
class BooksHubTappable extends StatefulWidget {
  const BooksHubTappable({
    super.key,
    required this.onTap,
    required this.child,
    this.lift = const Offset(0, -3),
    this.radius = 10,
    this.tooltip,
  });

  final VoidCallback onTap;
  final Widget child;
  final Offset lift;
  final double radius;
  final String? tooltip;

  @override
  State<BooksHubTappable> createState() => _BooksHubTappableState();
}

class _BooksHubTappableState extends State<BooksHubTappable> {
  bool _hovered = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final animate = !MediaQuery.disableAnimationsOf(context);
    final active = _hovered || _focused;
    final offset = active && animate ? widget.lift : Offset.zero;
    Widget result = Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: widget.onTap,
        mouseCursor: SystemMouseCursors.click,
        borderRadius: BorderRadius.circular(widget.radius),
        hoverColor: Colors.transparent,
        onHover: (v) => setState(() => _hovered = v),
        onFocusChange: (v) => setState(() => _focused = v),
        child: AnimatedContainer(
          duration: animate ? const Duration(milliseconds: 140) : Duration.zero,
          curve: Curves.easeOut,
          transform: Matrix4.translationValues(offset.dx, offset.dy, 0),
          foregroundDecoration: BoxDecoration(
            borderRadius: BorderRadius.circular(widget.radius),
            border: Border.all(
              color: active
                  ? Theme.of(context).colorScheme.onSurface.withValues(
                        alpha: 0.45,
                      )
                  : Colors.transparent,
            ),
          ),
          child: widget.child,
        ),
      ),
    );
    if (widget.tooltip != null) {
      result = Tooltip(
        message: widget.tooltip!,
        waitDuration: const Duration(milliseconds: 350),
        child: result,
      );
    }
    return result;
  }
}

class BooksHubSectionTitle extends StatelessWidget {
  const BooksHubSectionTitle(
    this.label, {
    super.key,
    required this.icon,
    this.caption,
    this.trailing,
  });

  final String label;
  final IconData icon;
  final String? caption;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(icon, size: 20, color: theme.colorScheme.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  label,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              // Le lien garde sa taille, puis rétrécit si les caractères sont agrandis.
              if (trailing != null)
                Flexible(
                  fit: FlexFit.loose,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: trailing,
                  ),
                ),
            ],
          ),
          if (caption != null)
            Padding(
              padding: const EdgeInsets.only(left: 28, top: 2),
              child: Text(
                caption!,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class BooksHubLink extends StatelessWidget {
  const BooksHubLink({super.key, required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return TextButton(
      onPressed: onTap,
      style: TextButton.styleFrom(
        enabledMouseCursor: SystemMouseCursors.click,
        visualDensity: VisualDensity.compact,
      ),
      child: Text(label),
    );
  }
}

/// Couverture réelle, ou reliure dessinée quand aucune image n'existe.
class BooksHubCover extends StatelessWidget {
  const BooksHubCover({
    super.key,
    required this.url,
    required this.title,
    required this.colorKey,
    required this.width,
    required this.height,
  });

  final String? url;
  final String title;
  final String colorKey;
  final double width;
  final double height;

  @override
  Widget build(BuildContext context) {
    final color = BooksHubPalette.cloth(colorKey);
    final drawn = Container(
      width: width,
      height: height,
      padding: EdgeInsets.all(width * 0.09),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(5),
        gradient: LinearGradient(
          colors: [
            Color.lerp(color, Colors.black, 0.35)!,
            color,
            Color.lerp(color, Colors.white, 0.12)!,
          ],
          stops: const [0.0, 0.14, 1.0],
        ),
      ),
      alignment: Alignment.center,
      child: Text(
        title,
        textAlign: TextAlign.center,
        maxLines: 3,
        overflow: TextOverflow.ellipsis,
        textScaler: TextScaler.noScaling,
        style: TextStyle(
          color: BooksHubPalette.paper,
          fontSize: (width * 0.14).clamp(8.0, 13.0),
          height: 1.15,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
    final link = url?.trim();
    if (link == null || link.isEmpty) return drawn;
    return SizedBox(
      width: width,
      height: height,
      child: CollectionCoverImage(
        url: link,
        width: width,
        height: height,
        bookCover: true,
        compact: true,
        placeholder: drawn,
      ),
    );
  }
}

/// Planche de bois sous une rangée de livres.
class BooksHubPlank extends StatelessWidget {
  const BooksHubPlank({super.key, this.height = 12});

  final double height;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      height: height,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(3),
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: dark
              ? const [Color(0xFF9A6E47), Color(0xFF6B482C), Color(0xFF3D2819)]
              : const [Color(0xFFD6A872), Color(0xFFB27F4E), Color(0xFF845A34)],
          stops: const [0.0, 0.3, 1.0],
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x66000000),
            blurRadius: 8,
            offset: Offset(0, 5),
          ),
        ],
      ),
    );
  }
}
