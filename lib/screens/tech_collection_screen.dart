import 'package:flutter/material.dart';

import '../models/collection_category.dart';
import '../models/tech_subcategory.dart';
import '../widgets/category_type_hub.dart';
import '../widgets/discovery_hub_scaffold.dart';
import 'collection_change_history_screen.dart';
import 'home_screen.dart';

/// Hub High-Tech — même DA que Jeux de société.
class TechCollectionScreen extends StatelessWidget {
  const TechCollectionScreen({super.key});

  static const _accent = Color(0xFF3949AB);

  void _openHomeAll(BuildContext context, {bool openWishlist = false}) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (ctx) => HomeScreen(
          category: CollectionCategory.tech,
          screenTitle: openWishlist ? 'Wishlist High-Tech' : 'High-Tech',
          initialWishlistTab: openWishlist,
        ),
      ),
    );
  }

  void _openHome(BuildContext context, {required TechSubcategory sub}) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (ctx) => HomeScreen(
          category: CollectionCategory.tech,
          screenTitle: sub.label,
          fixedTechSubcategory: sub,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return DiscoveryHubScaffold(
      title: 'High-Tech',
      accent: _accent,
      watermark: Icons.devices_other_rounded,
      subtitle:
          'Casques, consoles, smartphones, TV — fiches techniques & garanties.',
      searchBar: DiscoveryHubSearchTap(
        hint: 'Voir toute la collection',
        subtitle: 'Saisie manuelle · pas de catalogue externe',
        accent: _accent,
        icon: Icons.add_circle_outline_rounded,
        onTap: () => _openHomeAll(context),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openHomeAll(context),
        backgroundColor: _accent,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: const Text('Ajouter'),
      ),
      onClassicList: () => _openHomeAll(context),
      featuredItem: CategoryTypeHubItem(
        label: 'Ma collection',
        description: 'Ta collection et ta wishlist',
        icon: Icons.view_module_rounded,
        color: _accent,
        onTap: () => _openHomeAll(context),
      ),
      items: [
        CategoryTypeHubItem(
          label: 'Wishlist',
          description: 'Gadgets à choper',
          icon: Icons.favorite_outline_rounded,
          color: Colors.pink.shade400,
          onTap: () => _openHomeAll(context, openWishlist: true),
        ),
        for (final sub in TechSubcategory.values)
          CategoryTypeHubItem(
            label: sub.label,
            description: sub.description,
            icon: sub.icon,
            color: sub.color,
            onTap: () => _openHome(context, sub: sub),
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
                category: CollectionCategory.tech,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
