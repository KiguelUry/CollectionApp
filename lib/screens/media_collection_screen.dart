import 'package:flutter/material.dart';

import '../models/category_metadata.dart';
import '../models/collection_category.dart';
import '../utils/media_quick_add.dart';
import '../widgets/category_hub_header.dart';
import '../widgets/collection_import_sheets.dart';
import '../widgets/media_hub_body.dart';
import '../widgets/media_quick_search_sheet.dart';
import 'book/user_lists_hub_screen.dart';
import 'home_screen.dart';
import 'item_detail_screen.dart';
import 'media_artist_overview_screen.dart';
import 'media_catalog_grid_screen.dart';
import 'media_journal_screen.dart';
import 'media_listen_queue_screen.dart';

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

  Future<void> _openCatalogHit(
    BuildContext context,
    Map<String, String> hit,
  ) async {
    final added = await quickAddMediaFromHit(
      context,
      hit,
      format: MediaFormat.fromDbValue(hit['format']),
    );
    if (added && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${hit['title'] ?? 'Album'} ajouté'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _openSearch(BuildContext context, {bool scanNow = false}) async {
    final hit = await showMediaQuickSearchSheet(context, scanNow: scanNow);
    if (hit != null && context.mounted) {
      await _openCatalogHit(context, hit);
    }
  }

  void _openArtist(BuildContext context, String artist) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => MediaArtistOverviewScreen(initialQuery: artist),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      // Ajout en un geste : la caméra s'ouvre tout de suite.
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openSearch(context, scanNow: true),
        backgroundColor: _accent,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.qr_code_scanner_rounded),
        label: const Text('Scanner'),
      ),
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
              maxContentWidth: 1200,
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
              onJournal: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const MediaJournalScreen()),
              ),
              onLists: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const UserListsHubScreen()),
              ),
              onListenQueue: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => const MediaListenQueueScreen(),
                ),
              ),
              onOpenOwned: (item) => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => ItemDetailScreen(item: item),
                ),
              ),
              onOpenSpotlight: (hit) => _openCatalogHit(context, hit),
              onOpenArtist: (artist) => _openArtist(context, artist),
            ),
          ),
        ],
      ),
    );
  }
}
