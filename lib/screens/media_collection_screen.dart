import 'package:flutter/material.dart';

import '../models/collection_category.dart';
import '../widgets/category_hub_header.dart';
import '../widgets/collection_import_sheets.dart';
import '../widgets/media_hub_body.dart';
import '../widgets/media_quick_search_sheet.dart';
import 'home_screen.dart';
import 'item_detail_screen.dart';
import 'media_catalog_grid_screen.dart';

/// Hub Vinyles / musique — écran signature (test avant autres cats).
class MediaCollectionScreen extends StatelessWidget {
  const MediaCollectionScreen({super.key});

  static final _accent = Colors.teal.shade700;

  void _openHome(
    BuildContext context, {
    String? screenTitle,
    bool openWishlist = false,
  }) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (ctx) => HomeScreen(
          category: CollectionCategory.media,
          screenTitle: screenTitle ??
              (openWishlist ? 'Wishlist musique' : 'Tous les albums'),
          initialWishlistTab: openWishlist,
        ),
      ),
    );
  }

  void _openDiscover(BuildContext context) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => const MediaCatalogGridScreen(
          source: MediaCatalogSource.discover,
          title: 'Découvrir des albums',
        ),
      ),
    );
  }

  void _openCatalogHit(BuildContext context, Map<String, String> hit) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => HomeScreen(
          category: CollectionCategory.media,
          screenTitle: hit['title'] ?? 'Album',
          pendingCatalogHit: hit,
        ),
      ),
    );
  }

  Future<void> _openSearch(BuildContext context) async {
    final hit = await showMediaQuickSearchSheet(context);
    if (hit != null && context.mounted) {
      _openCatalogHit(context, hit);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          CategoryHubHeader(
            title: 'Vinyles & musique',
            accentColor: _accent,
          ),
          Expanded(
            child: MediaHubBody(
              accent: _accent,
              onCollection: () =>
                  _openHome(context, screenTitle: 'Tous les albums'),
              onWishlist: () => _openHome(
                context,
                openWishlist: true,
                screenTitle: 'Wishlist musique',
              ),
              onDiscover: () => _openDiscover(context),
              onSearch: () => _openSearch(context),
              onImport: () => showDiscogsImportSheet(context),
              onOpenOwned: (item) => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => ItemDetailScreen(item: item),
                ),
              ),
              onOpenSpotlight: (hit) => _openCatalogHit(context, hit),
            ),
          ),
        ],
      ),
    );
  }
}
