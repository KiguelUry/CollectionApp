import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import '../navigation/app_navigation.dart';
import '../theme/category_accent_theme.dart';

/// En-tête coloré pour les hubs (Livres, Cartes, Vinyles…) — sans AppBar blanc dupliqué.
class CategoryHubHeader extends StatelessWidget {
  final String title;
  final Color accentColor;
  final TabBar? tabBar;
  final List<Widget>? trailingActions;
  /// Affiche toujours retour + titre + accueil (hub Cartes).
  final bool alwaysShowNavigation;

  const CategoryHubHeader({
    super.key,
    required this.title,
    required this.accentColor,
    this.tabBar,
    this.trailingActions,
    this.alwaysShowNavigation = false,
  });

  @override
  Widget build(BuildContext context) {
    final onAccent = CategoryAccentTheme.onHeader(accentColor);
    final canPop = Navigator.canPop(context);
    final showBack = alwaysShowNavigation || canPop;
    final showHome =
        alwaysShowNavigation || !AppNavigation.isOnCollectionsHome(context);

    return Material(
      color: Colors.transparent,
      child: Container(
        decoration: CategoryAccentTheme.headerDecoration(accentColor),
        child: SafeArea(
          top: !kIsWeb,
          bottom: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 4, 4, 4),
                child: SizedBox(
                  height: 48,
                  child: Row(
                    children: [
                      if (showBack)
                        IconButton(
                          tooltip: 'Retour',
                          icon: Icon(Icons.arrow_back_rounded, color: onAccent),
                          onPressed: () {
                            if (canPop) {
                              Navigator.maybePop(context);
                            } else {
                              AppNavigation.openCollections(context);
                            }
                          },
                        )
                      else
                        const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: onAccent,
                          ),
                        ),
                      ),
                      if (showHome)
                        IconButton(
                          tooltip: 'Accueil',
                          icon: Icon(Icons.home_rounded, color: onAccent),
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
