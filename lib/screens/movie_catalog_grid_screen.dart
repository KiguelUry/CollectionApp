import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/collection_category.dart';
import '../services/movie_catalog_service.dart';
import '../utils/collection_grid_layout.dart';
import '../utils/movie_quick_add.dart';
import '../widgets/app_app_bar.dart';
import '../widgets/catalog/catalog_item_tile.dart';
import '../widgets/ui/empty_state.dart';
import '../widgets/ui/loading_placeholder.dart';

enum MovieCatalogSource { discover, search }

/// Grille découverte films (TMDB tendances / recherche).
class MovieCatalogGridScreen extends StatefulWidget {
  final MovieCatalogSource source;
  final String title;
  final String? initialQuery;

  const MovieCatalogGridScreen({
    super.key,
    required this.source,
    required this.title,
    this.initialQuery,
  });

  @override
  State<MovieCatalogGridScreen> createState() => _MovieCatalogGridScreenState();
}

class _MovieCatalogGridScreenState extends State<MovieCatalogGridScreen> {
  static final _accent = Colors.pink.shade700;

  late final TextEditingController _searchController;
  List<_MovieCatalogRow> _rows = [];
  Set<String> _ownedKeys = {};
  bool _loading = true;
  String? _error;

  bool get _searchAwaitingQuery =>
      widget.source == MovieCatalogSource.search &&
      _searchController.text.trim().isEmpty &&
      (widget.initialQuery == null || widget.initialQuery!.trim().isEmpty);

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController(text: widget.initialQuery ?? '');
    if (_searchAwaitingQuery) {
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

  Future<void> _loadOwned() async {
    final userId = Supabase.instance.client.auth.currentUser?.id;
    if (userId == null) return;
    final rows = await Supabase.instance.client
        .from('collection_items')
        .select('title, metadata')
        .eq('category', CollectionCategory.movie.dbValue)
        .or('added_by.eq.$userId,location_user_id.eq.$userId')
        .eq('is_wishlist', false);
    final keys = <String>{};
    for (final r in rows as List) {
      final map = Map<String, dynamic>.from(r as Map);
      final tmdb = (map['metadata'] as Map?)?['tmdb_id']?.toString();
      if (tmdb != null && tmdb.isNotEmpty) keys.add('id:$tmdb');
      final title = map['title']?.toString().trim().toLowerCase();
      if (title != null && title.isNotEmpty) keys.add('t:$title');
    }
    if (mounted) setState(() => _ownedKeys = keys);
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await _loadOwned();
      final rows = switch (widget.source) {
        MovieCatalogSource.discover => await _loadDiscover(),
        MovieCatalogSource.search => await _loadSearch(),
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

  Future<List<_MovieCatalogRow>> _loadDiscover() async {
    final movies = await MovieCatalogService.discover();
    return movies
        .map(
          (g) => _MovieCatalogRow(
            hit: g,
            subtitle: [
              if (g['year']?.isNotEmpty == true) g['year'],
              if (g['tmdb_rating']?.isNotEmpty == true)
                '★ ${g['tmdb_rating']}',
            ].whereType<String>().join(' · '),
          ),
        )
        .toList();
  }

  Future<List<_MovieCatalogRow>> _loadSearch() async {
    final q = _searchController.text.trim();
    if (q.length < 2) return [];
    final movies = await MovieCatalogService.search(q);
    return movies
        .map(
          (g) => _MovieCatalogRow(
            hit: g,
            subtitle: [
              if (g['year']?.isNotEmpty == true) g['year'],
              if (g['tmdb_rating']?.isNotEmpty == true)
                '★ ${g['tmdb_rating']}',
            ].whereType<String>().join(' · '),
          ),
        )
        .toList();
  }

  bool _isOwned(_MovieCatalogRow row) {
    final id = row.hit['tmdb_id'];
    if (id != null && id.isNotEmpty && _ownedKeys.contains('id:$id')) {
      return true;
    }
    final t = row.hit['title']?.trim().toLowerCase();
    return t != null && t.isNotEmpty && _ownedKeys.contains('t:$t');
  }

  Future<void> _add(_MovieCatalogRow row) async {
    final ok = await quickAddMovieFromHit(context, row.hit);
    if (ok && mounted) _loadOwned();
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
          if (widget.source == MovieCatalogSource.search)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
              child: TextField(
                controller: _searchController,
                textInputAction: TextInputAction.search,
                onSubmitted: (_) => _load(),
                decoration: InputDecoration(
                  hintText: 'Titre du film',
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
                    : _searchAwaitingQuery
                        ? const EmptyState(
                            icon: Icons.search,
                            title: 'Rechercher',
                            message: 'Tape au moins 2 lettres.',
                          )
                        : _rows.isEmpty
                            ? EmptyState(
                                icon: Icons.movie_outlined,
                                title: 'Rien à afficher',
                                message: !MovieCatalogService.tmdbEnabled &&
                                        widget.source ==
                                            MovieCatalogSource.discover
                                    ? 'Configure TMDB_API_KEY pour la découverte.'
                                    : 'Aucun résultat.',
                              )
                            : GridView.builder(
                                padding: const EdgeInsets.all(12),
                                gridDelegate:
                                    CollectionGridLayout.gridDelegate(
                                  context,
                                  mobileColumns: 2,
                                  childAspectRatio: 0.68,
                                ),
                                itemCount: _rows.length,
                                itemBuilder: (context, i) {
                                  final row = _rows[i];
                                  final owned = _isOwned(row);
                                  return CatalogItemTile(
                                    name: row.hit['title'] ?? '',
                                    imageUrl: row.hit['image_url'],
                                    subtitle: row.subtitle,
                                    accent: _accent,
                                    owned: owned,
                                    aspectRatio: 2 / 3,
                                    placeholderIcon: Icons.movie_outlined,
                                    onTap: owned ? () {} : () => _add(row),
                                    onQuickAdd:
                                        owned ? null : () => _add(row),
                                  );
                                },
                              ),
          ),
        ],
      ),
    );
  }
}

class _MovieCatalogRow {
  final Map<String, String> hit;
  final String? subtitle;

  const _MovieCatalogRow({required this.hit, this.subtitle});
}
