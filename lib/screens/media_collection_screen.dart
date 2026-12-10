import 'package:flutter/material.dart';

import '../models/category_metadata.dart';
import '../models/collection_category.dart';
import '../models/media_format_ui.dart';
import '../services/media_catalog_service.dart';
import '../widgets/category_type_hub.dart';
import '../widgets/discovery_hub_scaffold.dart';
import '../widgets/media_quick_search_sheet.dart';
import 'collection_change_history_screen.dart';
import 'home_screen.dart';
import 'media_catalog_grid_screen.dart';

/// Hub Vinyles / CD / K7 — même DA que Jeux de société.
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

  void _openDiscover(BuildContext context, {MediaFormat? format}) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => MediaCatalogGridScreen(
          source: MediaCatalogSource.discover,
          title: format == null
              ? 'Découvrir des albums'
              : 'Découvrir · ${format.label}',
          format: format ?? MediaFormat.vinyl,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return DiscoveryHubScaffold(
      title: 'Vinyles & musique',
      accent: _accent,
      watermark: Icons.album_rounded,
      subtitle:
          'Parcours Discogs, retrouve tes presses et ajoute un album en un tap.',
      searchBar: DiscoveryHubSearchTap(
        hint: 'Rechercher un album',
        subtitle: 'Artiste, titre, scan EAN…',
        accent: _accent,
        icon: Icons.album_rounded,
        onTap: () => showMediaQuickSearchSheet(context),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => showMediaQuickSearchSheet(context),
        backgroundColor: _accent,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: const Text('Ajouter'),
      ),
      onClassicList: () =>
          _openHome(context, screenTitle: 'Tous les albums'),
      featuredItem: CategoryTypeHubItem(
        label: 'Ma collection',
        description: 'Tous tes albums · ouvre la grille',
        icon: Icons.library_music_rounded,
        color: _accent,
        onTap: () => _openHome(context, screenTitle: 'Tous les albums'),
      ),
      secondaryFeaturedItem: CategoryTypeHubItem(
        label: 'Wishlist',
        description: 'Albums à choper',
        icon: Icons.favorite_rounded,
        color: Colors.pink.shade400,
        onTap: () => _openHome(
          context,
          openWishlist: true,
          screenTitle: 'Wishlist musique',
        ),
      ),
      items: [
        CategoryTypeHubItem(
          label: 'Découvrir',
          description: MediaCatalogService.discogsEnabled
              ? 'Tendances Discogs · styles'
              : 'Recherche (Discogs non configuré)',
          icon: Icons.local_fire_department,
          color: Colors.red,
          onTap: () => _openDiscover(context),
        ),
        for (final format in MediaFormat.values)
          CategoryTypeHubItem(
            label: format.label,
            description: 'Ma collection · ${format.label}',
            icon: format.icon,
            color: format.color,
            onTap: () => _openHome(context, format: format),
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
                category: CollectionCategory.media,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
