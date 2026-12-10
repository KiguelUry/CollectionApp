import 'package:flutter/material.dart';

import '../models/category_metadata.dart';
import '../models/collection_category.dart';
import '../models/media_format_ui.dart';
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
  static const _styles = <String>[
    'Rock',
    'Hip Hop',
    'Electronic',
    'Jazz',
    'Pop',
    'Soul',
    'Punk',
    'Techno',
  ];

  late final TextEditingController _searchController;
  late MediaFormat _format = widget.format;
  String? _style;
  int _page = 1;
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
      _load(resetPage: true);
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _load({bool resetPage = false}) async {
    if (resetPage) _page = 1;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final rows = switch (widget.source) {
        MediaCatalogSource.discover => await MediaCatalogService.discover(
            format: _format,
            page: _page,
            style: _style,
          ),
        MediaCatalogSource.search => await MediaCatalogService.searchReleases(
            _searchController.text.trim(),
            format: _format,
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

  void _refreshDiscover() {
    setState(() => _page = (_page % 12) + 1);
    _load();
  }

  void _openHit(Map<String, String> hit) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => HomeScreen(
          category: CollectionCategory.media,
          screenTitle: hit['title'] ?? _format.label,
          fixedMediaFormat: _format,
          pendingCatalogHit: hit,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDiscover = widget.source == MediaCatalogSource.discover;

    return Scaffold(
      appBar: AppAppBar(
        title: widget.title,
        showBackButton: true,
        actions: [
          IconButton(
            tooltip: isDiscover ? 'Autre sélection' : 'Actualiser',
            onPressed: _loading
                ? null
                : (isDiscover ? _refreshDiscover : () => _load()),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: Column(
        children: [
          if (isDiscover) ...[
            SizedBox(
              height: 44,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                children: [
                  for (final f in MediaFormat.values)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: FilterChip(
                        label: Text(f.label, style: const TextStyle(fontSize: 12)),
                        selected: _format == f,
                        showCheckmark: false,
                        avatar: Icon(f.icon, size: 16, color: f.color),
                        onSelected: (_) {
                          if (_format == f) return;
                          setState(() => _format = f);
                          _load(resetPage: true);
                        },
                      ),
                    ),
                ],
              ),
            ),
            SizedBox(
              height: 40,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
                children: [
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: FilterChip(
                      label: const Text('Tous styles', style: TextStyle(fontSize: 12)),
                      selected: _style == null,
                      showCheckmark: false,
                      onSelected: (_) {
                        if (_style == null) return;
                        setState(() => _style = null);
                        _load(resetPage: true);
                      },
                    ),
                  ),
                  for (final s in _styles)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: FilterChip(
                        label: Text(s, style: const TextStyle(fontSize: 12)),
                        selected: _style == s,
                        showCheckmark: false,
                        onSelected: (_) {
                          setState(() => _style = s);
                          _load(resetPage: true);
                        },
                      ),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
              child: Text(
                MediaCatalogService.discogsEnabled
                    ? 'Sélection Discogs · page $_page · ${_format.label}'
                        '${_style != null ? ' · $_style' : ''}'
                    : 'Configure DISCOGS_TOKEN pour la découverte.',
                style: TextStyle(
                  fontSize: 11,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ],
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
                                    : 'Aucun résultat — change de style ou rafraîchis.',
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
