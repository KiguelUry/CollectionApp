import 'package:flutter/material.dart';

import '../models/collection_category.dart';
import '../models/lego_build_kind.dart';
import '../services/lego_catalog_service.dart';
import '../widgets/catalog_search_sheet.dart';
import '../widgets/category_type_hub.dart';
import '../widgets/discovery_hub_scaffold.dart';
import 'collection_change_history_screen.dart';
import 'home_screen.dart';
import 'lego_build_queue_screen.dart';

/// Hub Lego & maquettes — même DA que Jeux de société.
class LegoCollectionScreen extends StatelessWidget {
  const LegoCollectionScreen({super.key});

  static final _accent = Colors.red.shade700;

  void _openSearch(BuildContext context) {
    showCatalogSearchSheet(
      context,
      title: 'Rechercher un set Lego',
      hint: 'Nom ou n° de set (ex: 75192)',
      apiHint: LegoCatalogService.catalogLabel,
      search: LegoCatalogService.search,
      accent: _accent,
      onManualEntry: () => _openHome(context),
    ).then((hit) {
      if (hit == null || !context.mounted) return;
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (ctx) => HomeScreen(
            category: CollectionCategory.lego,
            screenTitle: hit['title'] ?? 'Lego',
            pendingCatalogHit: hit,
          ),
        ),
      );
    });
  }

  void _openHome(
    BuildContext context, {
    String? screenTitle,
    LegoBuildKind? kind,
    bool openWishlist = false,
  }) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (ctx) => HomeScreen(
          category: CollectionCategory.lego,
          screenTitle: screenTitle ??
              (openWishlist ? 'Wishlist Lego' : 'Lego & maquettes'),
          fixedLegoKind: kind,
          initialWishlistTab: openWishlist,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return DiscoveryHubScaffold(
      title: 'Lego & maquettes',
      accent: _accent,
      watermark: Icons.extension_rounded,
      subtitle:
          'Sets officiels, Creator, maquettes — cherche par n° ou nom de set.',
      searchBar: DiscoveryHubSearchTap(
        hint: 'Rechercher un set',
        subtitle: LegoCatalogService.catalogLabel,
        accent: _accent,
        icon: Icons.grid_view_rounded,
        onTap: () => _openSearch(context),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openSearch(context),
        backgroundColor: _accent,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: const Text('Ajouter'),
      ),
      onClassicList: () =>
          _openHome(context, screenTitle: 'Tous les sets'),
      featuredItem: CategoryTypeHubItem(
        label: 'Tous les sets',
        description: 'Ta collection et ta wishlist',
        icon: Icons.view_module_rounded,
        color: _accent,
        onTap: () => _openHome(context, screenTitle: 'Tous les sets'),
      ),
      items: [
        CategoryTypeHubItem(
          label: 'Wishlist',
          description: 'Sets à choper',
          icon: Icons.favorite_outline_rounded,
          color: Colors.pink.shade400,
          onTap: () => _openHome(
            context,
            openWishlist: true,
            screenTitle: 'Wishlist Lego',
          ),
        ),
        CategoryTypeHubItem(
          label: 'À monter',
          description: 'Progression % des sets / maquettes',
          icon: Icons.handyman_outlined,
          color: Colors.amber.shade800,
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const LegoBuildQueueScreen()),
          ),
        ),
        for (final kind in LegoBuildKind.values)
          CategoryTypeHubItem(
            label: kind.label,
            description: kind.description,
            icon: kind.icon,
            color: kind.color,
            onTap: () => _openHome(
              context,
              screenTitle: kind.label,
              kind: kind,
            ),
          ),
        CategoryTypeHubItem(
          label: 'Rechercher',
          description: 'Toute la base Rebrickable / Wiki',
          icon: Icons.travel_explore,
          color: Colors.blueGrey,
          onTap: () => _openSearch(context),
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
                category: CollectionCategory.lego,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
