import 'package:flutter/material.dart';

import '../navigation/app_navigation.dart';
import '../theme/category_accent_theme.dart';

/// En-tête coloré pour les hubs (Livres, Cartes, Vinyles…) — sans AppBar blanc dupliqué.
class CategoryHubHeader extends StatelessWidget {
  final String title;
  final Color accentColor;
  final TabBar? tabBar;
  final List<Widget>? trailingActions;

  /// Affiche toujours retour + titre + accueil (hub Cartes, hub Jeux).
  final bool alwaysShowNavigation;

  const CategoryHubHeader({
    super.key,
    required this.title,
    required this.accentColor,
    this.tabBar,
    this.trailingActions,
    this.alwaysShowNavigation = false,
  });

  static const double toolbarHeight = 56;

  @override
  Widget build(BuildContext context) {
    final onAccent = CategoryAccentTheme.onHeader(accentColor);
    final canPop = Navigator.canPop(context);
    final showBack = alwaysShowNavigation || canPop;
    final showHome =
        alwaysShowNavigation || !AppNavigation.isOnCollectionsHome(context);

    return Material(
      color: Colors.transparent,
      child: DecoratedBox(
        decoration: CategoryAccentTheme.headerDecoration(accentColor),
        child: SafeArea(
          bottom: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: toolbarHeight,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: Row(
                    children: [
                      if (showBack)
                        _HeaderButton(
                          tooltip: 'Retour',
                          icon: Icons.arrow_back_rounded,
                          color: onAccent,
                          onPressed: () {
                            if (canPop) {
                              Navigator.maybePop(context);
                            } else {
                              AppNavigation.openCollections(context);
                            }
                          },
                        )
                      else
                        const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 18,
                            height: 1.2,
                            fontWeight: FontWeight.w800,
                            color: onAccent,
                          ),
                        ),
                      ),
                      if (showHome)
                        _HeaderButton(
                          tooltip: 'Accueil',
                          icon: Icons.home_rounded,
                          color: onAccent,
                          onPressed: () =>
                              AppNavigation.openCollections(context),
                        ),
                      ...?trailingActions,
                    ],
                  ),
                ),
              ),
              if (tabBar != null)
                TabBar(
                  controller: tabBar!.controller,
                  indicatorColor: onAccent,
                  labelColor: onAccent,
                  unselectedLabelColor: onAccent.withValues(alpha: 0.65),
                  dividerColor: Colors.transparent,
                  tabs: tabBar!.tabs,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Bouton d'en-tête : couleur et curseur fixés, indépendants du thème.
class _HeaderButton extends StatelessWidget {
  final String tooltip;
  final IconData icon;
  final Color color;
  final VoidCallback onPressed;

  const _HeaderButton({
    required this.tooltip,
    required this.icon,
    required this.color,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      mouseCursor: SystemMouseCursors.click,
      color: color,
      style: IconButton.styleFrom(
        foregroundColor: color,
        minimumSize: const Size(44, 44),
      ),
      icon: Icon(icon, color: color, size: 24),
    );
  }
}
