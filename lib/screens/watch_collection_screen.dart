import 'package:flutter/material.dart';

import '../models/collection_category.dart';
import '../widgets/category_type_hub.dart';
import '../widgets/discovery_hub_scaffold.dart';
import '../widgets/watch_quick_search_sheet.dart';
import 'collection_change_history_screen.dart';
import 'home_screen.dart';

/// Hub montres — même DA que Jeux de société.
class WatchCollectionScreen extends StatelessWidget {
  const WatchCollectionScreen({super.key});

  static final _accent = Colors.blueGrey.shade700;

  void _openSearch(BuildContext context) {
    showWatchQuickSearchSheet(
      context,
      accent: _accent,
      onManualEntry: () => _openHome(context),
    ).then((hit) {
      if (hit == null || !context.mounted) return;
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (ctx) => HomeScreen(
            category: CollectionCategory.watch,
            screenTitle: hit['title'] ?? 'Montre',
            pendingCatalogHit: hit,
          ),
        ),
      );
    });
  }

  void _openHome(
    BuildContext context, {
    String? screenTitle,
    bool openWishlist = false,
  }) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (ctx) => HomeScreen(
          category: CollectionCategory.watch,
          screenTitle: screenTitle ??
              (openWishlist ? 'Wishlist montres' : 'Montres'),
          initialWishlistTab: openWishlist,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return DiscoveryHubScaffold(
      title: 'Montres',
      accent: _accent,
      watermark: Icons.watch_rounded,
      subtitle:
          'Marque, modèle, référence — fiche précise pour chaque pièce.',
      searchBar: DiscoveryHubSearchTap(
        hint: 'Ajouter une montre',
        subtitle: 'Saisie guidée · marque & modèle',
        accent: _accent,
        icon: Icons.watch_outlined,
        onTap: () => _openSearch(context),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openSearch(context),
        backgroundColor: _accent,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: const Text('Ajouter'),
      ),
      onClassicList: () => _openHome(context),
      featuredItem: CategoryTypeHubItem(
        label: 'Ma collection',
        description: 'Ta collection et ta wishlist',
        icon: Icons.view_module_rounded,
        color: _accent,
        onTap: () => _openHome(context),
      ),
      items: [
        CategoryTypeHubItem(
          label: 'Wishlist',
          description: 'Montres à choper',
          icon: Icons.favorite_outline_rounded,
          color: Colors.pink.shade400,
          onTap: () => _openHome(
            context,
            openWishlist: true,
            screenTitle: 'Wishlist montres',
          ),
        ),
        CategoryTypeHubItem(
          label: 'Habillée',
          description: 'Classique, habillée',
          icon: Icons.diamond_outlined,
          color: Colors.blueGrey.shade900,
          onTap: () => _openHome(context, screenTitle: 'Habillée'),
        ),
        CategoryTypeHubItem(
          label: 'Sport & plongée',
          description: 'Chronographe, diver',
          icon: Icons.scuba_diving_rounded,
          color: Colors.teal.shade700,
          onTap: () => _openHome(context, screenTitle: 'Sport'),
        ),
        CategoryTypeHubItem(
          label: 'Bracelet & autre',
          description: 'Accessoires horlogers',
          icon: Icons.link_rounded,
          color: Colors.brown.shade600,
          onTap: () => _openHome(context, screenTitle: 'Accessoires'),
        ),
        CategoryTypeHubItem(
          label: 'Modifs',
          description: 'Historiques ajouts / lieux',
          icon: Icons.restore_rounded,
          color: Colors.blueGrey.shade700,
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => const CollectionChangeHistoryScreen(
                category: CollectionCategory.watch,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
