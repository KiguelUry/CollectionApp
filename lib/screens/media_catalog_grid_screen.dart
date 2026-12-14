import 'package:flutter/material.dart';

import '../models/category_metadata.dart';
import '../models/collection_category.dart';
import '../models/collection_item.dart';
import '../models/media_format_ui.dart';
import '../services/inventory_service.dart';
import '../services/media_catalog_service.dart';
import '../utils/collection_grid_layout.dart';
import '../utils/media_catalog_clean.dart';
import '../utils/media_quick_add.dart';
import '../widgets/app_app_bar.dart';
import '../widgets/bgg_network_image.dart';
import '../widgets/catalog/catalog_item_tile.dart';
import '../widgets/ui/empty_state.dart';
import '../widgets/ui/loading_placeholder.dart';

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
  late MediaFormat _format = widget.format;
  Map<String, List<Map<String, String>>> _rails = {};
  List<Map<String, String>> _rows = [];
  bool _loading = true;
  String? _error;

  bool get _isDiscover => widget.source == MediaCatalogSource.discover;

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
      if (_isDiscover) {
        var seedArtists = <String>[];
        var ownedKeys = <String>{};
        try {
          final rows = await InventoryService().fetchRows(
            category: CollectionCategory.media.dbValue,
          );
          final owned = <CollectionItem>[];
          for (final row in rows) {
            final item = CollectionItem.fromJson(row);
            if (item.isWishlist || item.isSold) continue;
            owned.add(item);
            final a = cleanDiscogsArtistName(
              item.metadata?['artist']?.toString() ?? '',
            );
            if (a.isNotEmpty) seedArtists.add(a);
          }
          seedArtists = seedArtists.toSet().toList();
          ownedKeys = MediaCatalogService.ownedDiscogsKeys(owned);
        } catch (_) {}
        final rails = await MediaCatalogService.discoverRails(
          format: _format,
          seedArtists: seedArtists,
          ownedKeys: ownedKeys,
        );
        if (!mounted) return;
        setState(() {
          _rails = rails;
          _loading = false;
        });
      } else {
        final rows = await MediaCatalogService.searchReleases(
          _searchController.text.trim(),
          format: _format,
        );
        if (!mounted) return;
        setState(() {
          _rows = rows;
          _loading = false;
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = '$e';
        _loading = false;
      });
    }
  }

  Future<void> _openHit(Map<String, String> hit) async {
    final added = await quickAddMediaFromHit(
      context,
      hit,
      format: _format,
    );
    if (added && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${hit['title'] ?? 'Album'} ajouté'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppAppBar(
        title: widget.title,
        showBackButton: true,
        actions: [
          IconButton(
            tooltip: _isDiscover ? 'Autre sélection' : 'Actualiser',
            onPressed: _loading ? null : _load,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: Column(
        children: [
          if (_isDiscover)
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
                        label:
                            Text(f.label, style: const TextStyle(fontSize: 12)),
                        selected: _format == f,
                        showCheckmark: false,
                        avatar: Icon(f.icon, size: 16, color: f.color),
                        onSelected: (_) {
                          if (_format == f) return;
                          setState(() => _format = f);
                          _load();
                        },
                      ),
                    ),
                ],
              ),
            ),
          if (_isDiscover)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
              child: Text(
                MediaCatalogService.discogsEnabled
                    ? 'Rails Discogs · ${_format.label} · concerts plus tard'
                    : 'Configure DISCOGS_TOKEN pour la découverte.',
                style: TextStyle(
                  fontSize: 11,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          if (!_isDiscover)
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
                        : _isDiscover
                            ? _DiscoverRailsBody(
                                rails: _rails,
                                accent: _accent,
                                onTap: _openHit,
                              )
                            : _rows.isEmpty
                                ? EmptyState(
                                    icon: Icons.album_outlined,
                                    title: 'Rien à afficher',
                                    message:
                                        !MediaCatalogService.discogsEnabled
                                            ? 'Configure DISCOGS_TOKEN.'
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

class _DiscoverRailsBody extends StatelessWidget {
  final Map<String, List<Map<String, String>>> rails;
  final Color accent;
  final ValueChanged<Map<String, String>> onTap;

  const _DiscoverRailsBody({
    required this.rails,
    required this.accent,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    if (!MediaCatalogService.discogsEnabled) {
      return const EmptyState(
        icon: Icons.album_outlined,
        title: 'Découvrir',
        message: 'Configure DISCOGS_TOKEN pour les rails.',
      );
    }
    final entries = rails.entries.where((e) => e.value.isNotEmpty).toList();
    if (entries.isEmpty) {
      return const EmptyState(
        icon: Icons.album_outlined,
        title: 'Rien à afficher',
        message: 'Rafraîchis ou change de format.',
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.only(bottom: 24),
      itemCount: entries.length,
      itemBuilder: (context, i) {
        final e = entries[i];
        return _RailSection(
          title: e.key,
          items: e.value,
          accent: accent,
          onTap: onTap,
        );
      },
    );
  }
}

class _RailSection extends StatelessWidget {
  final String title;
  final List<Map<String, String>> items;
  final Color accent;
  final ValueChanged<Map<String, String>> onTap;

  const _RailSection({
    required this.title,
    required this.items,
    required this.accent,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: Text(
            title,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
          ),
        ),
        SizedBox(
          height: 168,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            itemCount: items.length,
            separatorBuilder: (_, _) => const SizedBox(width: 10),
            itemBuilder: (context, i) {
              final hit = items[i];
              final img = hit['image_url'] ?? '';
              final artist = hit['artist'] ?? '';
              return SizedBox(
                width: 112,
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => onTap(hit),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: AspectRatio(
                          aspectRatio: 1,
                          child: img.isNotEmpty
                              ? BggNetworkImage(url: img)
                              : ColoredBox(
                                  color: accent.withValues(alpha: 0.12),
                                  child: Icon(
                                    Icons.album_outlined,
                                    color: accent,
                                  ),
                                ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        hit['title'] ?? '',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      if (artist.isNotEmpty)
                        Text(
                          artist,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11,
                            color: Theme.of(context)
                                .colorScheme
                                .onSurfaceVariant,
                          ),
                        ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}
