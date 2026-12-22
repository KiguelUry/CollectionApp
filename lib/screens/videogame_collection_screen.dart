import 'package:flutter/material.dart';

import '../models/collection_category.dart';
import '../models/videogame_platform.dart';
import '../widgets/category_type_hub.dart';
import '../widgets/collection_import_sheets.dart';
import '../widgets/discovery_hub_scaffold.dart';
import 'collection_change_history_screen.dart';
import 'home_screen.dart';
import 'videogame_catalog_grid_screen.dart';
import 'videogame_play_queue_screen.dart';
import 'videogame_ranking_screen.dart';

/// Hub jeux vidéo — même DA que Jeux de société.
class VideogameCollectionScreen extends StatelessWidget {
  const VideogameCollectionScreen({super.key});

  static final _accent = Colors.green.shade700;

  void _openCollection(
    BuildContext context, {
    VideogamePlatform? platform,
    bool openWishlist = false,
  }) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (ctx) => HomeScreen(
          category: CollectionCategory.videogame,
          screenTitle: openWishlist
              ? 'Wishlist jeux vidéo'
              : (platform?.label ?? 'Mes jeux vidéo'),
          accentOverride: _accent,
          fixedVideogamePlatform: platform,
          initialWishlistTab: openWishlist,
        ),
      ),
    );
  }

  void _openGrid(
    BuildContext context, {
    required VideogameCatalogSource source,
    required String title,
  }) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (ctx) => VideogameCatalogGridScreen(
          source: source,
          title: title,
        ),
      ),
    );
  }

  void _openConsoleFilter(BuildContext context) async {
    final platform = await showModalBottomSheet<VideogamePlatform>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Filtrer par console',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final p in VideogamePlatform.values)
                    if (p != VideogamePlatform.pc)
                      ActionChip(
                        avatar: Icon(p.icon, size: 18),
                        label: Text(p.label),
                        onPressed: () => Navigator.pop(ctx, p),
                      ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    if (platform != null && context.mounted) {
      _openCollection(context, platform: platform);
    }
  }

  @override
  Widget build(BuildContext context) {
    return DiscoveryHubScaffold(
      title: 'Jeux vidéo',
      accent: _accent,
      watermark: Icons.sports_esports_rounded,
      subtitle:
          'Découvre, note et classe tes jeux — comme pour les jeux de société.',
      searchBar: DiscoveryHubSearchTap(
        hint: 'Rechercher un jeu',
        subtitle: 'RAWG + Steam',
        accent: _accent,
        icon: Icons.videogame_asset_rounded,
        onTap: () => _openGrid(
          context,
          source: VideogameCatalogSource.search,
          title: 'Rechercher un jeu',
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openGrid(
          context,
          source: VideogameCatalogSource.search,
          title: 'Rechercher un jeu',
        ),
        backgroundColor: _accent,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: const Text('Ajouter'),
      ),
      onClassicList: () => _openCollection(context),
      featuredItem: CategoryTypeHubItem(
        label: 'Mes jeux vidéo',
        description: 'Ta collection et ta wishlist',
        icon: Icons.view_module_rounded,
        color: _accent,
        onTap: () => _openCollection(context),
      ),
      items: [
        CategoryTypeHubItem(
          label: 'Wishlist',
          description: 'Jeux à choper',
          icon: Icons.favorite_outline_rounded,
          color: Colors.pink.shade400,
          onTap: () => _openCollection(context, openWishlist: true),
        ),
        CategoryTypeHubItem(
          label: 'À jouer',
          description: 'Backlog & en cours',
          icon: Icons.playlist_play_rounded,
          color: Colors.lightGreen.shade700,
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => const VideogamePlayQueueScreen(),
            ),
          ),
        ),
        CategoryTypeHubItem(
          label: 'Import Steam',
          description: 'Bibliothèque Steam',
          icon: Icons.download_rounded,
          color: Colors.blueGrey.shade600,
          onTap: () => showSteamImportSheet(context),
        ),
        CategoryTypeHubItem(
          label: 'Populaires',
          description: 'Les mieux notés sur RAWG',
          icon: Icons.local_fire_department,
          color: Colors.red,
          onTap: () => _openGrid(
            context,
            source: VideogameCatalogSource.popular,
            title: 'Populaires',
          ),
        ),
        CategoryTypeHubItem(
          label: 'Ajouts des amis',
          description: 'Ce que tes potes ont ajouté',
          icon: Icons.people_outline,
          color: Colors.teal,
          onTap: () => _openGrid(
            context,
            source: VideogameCatalogSource.friends,
            title: 'Ajouts des amis',
          ),
        ),
        CategoryTypeHubItem(
          label: 'Mon classement',
          description: 'Notes, avis et % de finition',
          icon: Icons.emoji_events_rounded,
          color: Colors.amber.shade800,
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const VideogameRankingScreen()),
          ),
        ),
        CategoryTypeHubItem(
          label: 'PC & Steam',
          description: 'Filtrer ta collection PC',
          icon: Icons.computer_rounded,
          color: Colors.blue.shade700,
          onTap: () =>
              _openCollection(context, platform: VideogamePlatform.pc),
        ),
        CategoryTypeHubItem(
          label: 'Consoles',
          description: 'PlayStation, Xbox, Switch…',
          icon: Icons.gamepad_rounded,
          color: Colors.orange.shade800,
          onTap: () => _openConsoleFilter(context),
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
                category: CollectionCategory.videogame,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
