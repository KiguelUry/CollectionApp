import 'package:flutter/material.dart';

import '../../models/collection_category.dart';
import '../../models/collection_item.dart';
import '../../widgets/boardgame_hub_body.dart';
import '../../widgets/category_hub_header.dart';
import '../global_play_history_screen.dart';
import '../home_screen.dart';
import '../item_detail_screen.dart';
import 'boardgame_discover_screen.dart';
import 'bgg_catalog_grid_screen.dart';

/// Hub jeux de société — orbit boîtes (même esprit que les vinyles).
class BoardgameCollectionScreen extends StatelessWidget {
  const BoardgameCollectionScreen({super.key});

  static final _accent = Colors.deepOrange.shade700;

  void _openHome(
    BuildContext context, {
    String? screenTitle,
    bool openWishlist = false,
  }) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (ctx) => HomeScreen(
          category: CollectionCategory.boardgame,
          screenTitle: screenTitle ??
              (openWishlist ? 'Wishlist jeux' : 'Tous les jeux'),
          initialWishlistTab: openWishlist,
        ),
      ),
    );
  }

  void _openDiscover(BuildContext context) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => const BoardgameDiscoverScreen(owned: []),
      ),
    );
  }

  void _openSearch(BuildContext context) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => const BggCatalogGridScreen(
          source: BggCatalogSource.search,
          title: 'Chercher un jeu',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          CategoryHubHeader(
            title: 'Jeux de société',
            accentColor: _accent,
          ),
          Expanded(
            child: BoardgameHubBody(
              accent: _accent,
              onCollection: () =>
                  _openHome(context, screenTitle: 'Tous les jeux'),
              onWishlist: () => _openHome(
                context,
                openWishlist: true,
                screenTitle: 'Wishlist jeux',
              ),
              onDiscover: () => _openDiscover(context),
              onSearch: () => _openSearch(context),
              onPlays: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => const GlobalPlayHistoryScreen(),
                ),
              ),
              onOpenOwned: (CollectionItem item) => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => ItemDetailScreen(item: item),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
