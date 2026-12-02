import 'package:flutter/material.dart';

import '../models/category_metadata.dart';
import '../models/collection_category.dart';
import '../services/media_catalog_service.dart';
import '../utils/collection_grid_layout.dart';
import '../widgets/app_app_bar.dart';
import '../widgets/catalog/catalog_item_tile.dart';
import '../widgets/ui/empty_state.dart';
import '../widgets/ui/loading_placeholder.dart';
import 'home_screen.dart';

enum MediaCatalogSource { discover, search }

/// Grille découverte / recherche albums (Discogs).
class MediaCatalogGridScreen extends StatefulWidget {
  final MediaCatalogSource source;
  final String title;
  final MediaFormat format;

  const MediaCatalogGridScreen({
    super.key,
    required this.source,
    required this.title,
    this.format = MediaFormat.vinyl,
  });

  @override
  State<MediaCatalogGridScreen> createState() => _MediaCatalogGridScreenState();
}

class _MediaCatalogGridScreenState extends State<MediaCatalogGridScreen> {
  static final _accent = Colors.teal.shade700;
  late final TextEditingController _searchController;
  List<Map<String, String>> _rows = [];
  bool _loading = true;
  String? _error;

  bool get _searchAwaiting =>
      widget.source == MediaCatalogSource.search &&
      _searchController.text.trim().length < 2;

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController();
    if (_searchAwaiting) {
      _loading = false;
    } else {
      _load();
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final rows = switch (widget.source) {
        MediaCatalogSource.discover =>
          await MediaCatalogService.discover(format: widget.format),
        MediaCatalogSource.search => await MediaCatalogService.searchReleases(
            _searchController.text.trim(),
            format: widget.format,
          ),
      };
      if (!mounted) return;
      setState(() {
        _rows = rows;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = '$e';
        _loading = false;
      });
    }
  }

  void _openHit(Map<String, String> hit) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => HomeScreen(
          category: CollectionCategory.media,
          screenTitle: hit['title'] ?? widget.format.label,
          fixedMediaFormat: widget.format,
          pendingCatalogHit: hit,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppAppBar(
        title: widget.title,
        showBackButton: true,
        actions: [
          IconButton(
            tooltip: 'Actualiser',
            onPressed: _loading ? null : _load,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: Column(
        children: [
          if (widget.source == MediaCatalogSource.search)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
              child: TextField(
                controller: _searchController,
                textInputAction: TextInputAction.search,
                onSubmitted: (_) => _load(),
                decoration: InputDecoration(
                  hintText: 'Artiste ou album',
                  isDense: true,
                  prefixIcon: const Icon(Icons.search, size: 20),
                  suffixIcon: IconButton(
                    icon: const Icon(Icons.arrow_forward),
                    onPressed: _load,
                  ),
                ),
              ),
            ),
          Expanded(
            child: _loading
                ? const LoadingPlaceholder()
                : _error != null
                    ? EmptyState(
                        icon: Icons.error_outline,
                        title: 'Erreur',
                        message: _error!,
                      )
                    : _searchAwaiting
                        ? const EmptyState(
                            icon: Icons.search,
                            title: 'Rechercher',
                            message: 'Tape au moins 2 lettres.',
                          )
                        : _rows.isEmpty
                            ? EmptyState(
                                icon: Icons.album_outlined,
                                title: 'Rien à afficher',
                                message: !MediaCatalogService.discogsEnabled
                                    ? 'Configure DISCOGS_TOKEN pour la découverte.'
                                    : 'Aucun résultat.',
                              )
                            : GridView.builder(
                                padding: const EdgeInsets.all(12),
                                gridDelegate:
                                    CollectionGridLayout.gridDelegate(
                                  context,
                                  mobileColumns: 2,
                                  childAspectRatio: 0.78,
                                ),
                                itemCount: _rows.length,
                                itemBuilder: (context, i) {
                                  final hit = _rows[i];
                                  final artist = hit['artist'] ?? '';
                                  final year = hit['year'] ?? '';
                                  return CatalogItemTile(
                                    name: hit['title'] ?? '',
                                    imageUrl: hit['image_url'],
                                    subtitle: [
                                      if (artist.isNotEmpty) artist,
                                      if (year.isNotEmpty) year,
                                    ].join(' · '),
                                    accent: _accent,
                                    owned: false,
                                    aspectRatio: 1,
                                    placeholderIcon: Icons.album_outlined,
                                    onTap: () => _openHit(hit),
                                    onQuickAdd: () => _openHit(hit),
                                  );
                                },
                              ),
          ),
        ],
      ),
    );
  }
}
