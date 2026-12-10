import 'package:flutter/material.dart';

import '../models/category_metadata.dart';
import '../models/collection_category.dart';
import '../widgets/category_hub_header.dart';
import '../widgets/collection_import_sheets.dart';
import '../widgets/media_hub_body.dart';
import '../widgets/media_quick_search_sheet.dart';
import 'collection_change_history_screen.dart';
import 'home_screen.dart';
import 'media_catalog_grid_screen.dart';

/// Hub Vinyles / musique — écran signature (test avant autres cats).
class MediaCollectionScreen extends StatelessWidget {
  const MediaCollectionScreen({super.key});

  static final _accent = Colors.teal.shade700;

  void _openHome(
    BuildContext context, {
    MediaFormat? format,
    String? screenTitle,
    bool openWishlist = false,
  }) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (ctx) => HomeScreen(
          category: CollectionCategory.media,
          screenTitle: screenTitle ??
              (openWishlist
                  ? 'Wishlist musique'
                  : (format?.label ?? 'Tous les albums')),
          fixedMediaFormat: format,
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
              onSearch: () => showMediaQuickSearchSheet(context),
              onFormat: (f) => _openHome(context, format: f),
              onImport: () => showDiscogsImportSheet(context),
              onHistory: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => const CollectionChangeHistoryScreen(
                    category: CollectionCategory.media,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
