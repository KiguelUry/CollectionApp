import 'package:flutter/material.dart';

import '../models/category_metadata.dart';
import '../models/collection_category.dart';
import '../services/movie_catalog_service.dart';
import '../theme/category_hub_theme.dart';
import '../widgets/catalog_search_sheet.dart';
import '../widgets/category_catalog_hub_body.dart';
import '../widgets/category_hub_header.dart';
import '../widgets/category_type_hub.dart';
import 'collection_change_history_screen.dart';
import 'home_screen.dart';
import 'movie_catalog_grid_screen.dart';

/// Hub films physiques — collection / formats / wishlist / découverte TMDB.
class MovieCollectionScreen extends StatelessWidget {
  const MovieCollectionScreen({super.key});

  static final _accent = Colors.pink.shade700;
  static final _theme = CategoryHubTheme.movie(_accent);

  void _openSearch(
    BuildContext context, {
    MoviePhysicalFormat? format,
  }) {
    showCatalogSearchSheet(
      context,
      title: 'Rechercher un film',
      hint: 'Titre (Blu-ray, DVD…)',
      apiHint: MovieCatalogService.catalogLabel,
      search: MovieCatalogService.search,
      accent: _accent,
      onManualEntry: () => _openHome(context, format: format),
    ).then((hit) {
      if (hit == null || !context.mounted) return;
      final enriched = Map<String, String>.from(hit);
      if (format != null) {
        enriched['physical_format'] = format.dbValue;
      }
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (ctx) => HomeScreen(
            category: CollectionCategory.movie,
            screenTitle: enriched['title'] ?? format?.label ?? 'Film',
            fixedMovieFormat: format,
            pendingCatalogHit: enriched,
          ),
        ),
      );
    });
  }

  void _openHome(
    BuildContext context, {
    MoviePhysicalFormat? format,
    String? screenTitle,
    bool openWishlist = false,
  }) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (ctx) => HomeScreen(
          category: CollectionCategory.movie,
          screenTitle: screenTitle ??
              (openWishlist
                  ? 'Wishlist films'
                  : (format?.label ?? 'Films')),
          fixedMovieFormat: format,
          initialWishlistTab: openWishlist,
        ),
      ),
    );
  }

  void _openGrid(
    BuildContext context, {
    required MovieCatalogSource source,
    required String title,
  }) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => MovieCatalogGridScreen(
          source: source,
          title: title,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openSearch(context),
        backgroundColor: _accent,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: const Text('Ajouter'),
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          CategoryHubHeader(title: 'Films', accentColor: _accent),
          Expanded(
            child: CategoryCatalogHubBody(
              hubTitle: 'Films',
              theme: _theme,
              onSearch: () => _openSearch(context),
              items: [
                CategoryTypeHubItem(
                  label: 'Ma collection',
                  description: 'Tous mes supports physiques',
                  icon: Icons.video_library_rounded,
                  color: _accent,
                  onTap: () => _openHome(context, screenTitle: 'Films'),
                ),
                CategoryTypeHubItem(
                  label: 'Découvrir',
                  description: MovieCatalogService.tmdbEnabled
                      ? 'Tendances TMDB de la semaine'
                      : 'Recherche (TMDB non configuré)',
                  icon: Icons.explore_outlined,
                  color: Colors.deepPurple.shade400,
                  onTap: () => _openGrid(
                    context,
                    source: MovieCatalogSource.discover,
                    title: 'Découvrir des films',
                  ),
                ),
                CategoryTypeHubItem(
                  label: 'Wishlist',
                  description: 'Films à choper',
                  icon: Icons.favorite_outline_rounded,
                  color: Colors.pink.shade400,
                  onTap: () => _openHome(
                    context,
                    openWishlist: true,
                    screenTitle: 'Wishlist films',
                  ),
                ),
                CategoryTypeHubItem(
                  label: MoviePhysicalFormat.bluray.label,
                  description: 'Haute définition',
                  icon: Icons.high_quality_rounded,
                  color: Colors.blueGrey.shade600,
                  onTap: () => _openHome(
                    context,
                    format: MoviePhysicalFormat.bluray,
                  ),
                ),
                CategoryTypeHubItem(
                  label: MoviePhysicalFormat.dvd.label,
                  description: 'DVD & coffrets',
                  icon: Icons.inventory_2_outlined,
                  color: Colors.blueGrey.shade400,
                  onTap: () => _openHome(
                    context,
                    format: MoviePhysicalFormat.dvd,
                  ),
                ),
                CategoryTypeHubItem(
                  label: MoviePhysicalFormat.steelbook.label,
                  description: 'Éditions métal',
                  icon: Icons.workspace_premium_outlined,
                  color: Colors.amber.shade800,
                  onTap: () => _openHome(
                    context,
                    format: MoviePhysicalFormat.steelbook,
                  ),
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
                        category: CollectionCategory.movie,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
