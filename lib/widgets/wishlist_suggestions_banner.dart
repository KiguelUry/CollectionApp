import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/book_subcategory.dart';
import '../models/book_volume.dart';
import '../models/collection_category.dart';
import '../models/collection_item.dart';
import '../services/book_series_service.dart';
import '../services/books_collection_cache.dart';
import '../services/collection_refresh.dart';
import '../services/wishlist_suggestion_service.dart';
import '../utils/whereabouts_persistence.dart';
import 'bgg_network_image.dart';

/// Bandeau « Tu pourrais ajouter… » sur l’onglet wishlist.
/// Suggestions média repliées tant que l’utilisateur ne les ouvre pas.
bool wishlistSuggestionsStartExpanded(CollectionCategory category) =>
    category != CollectionCategory.media;

String mediaWishlistSuggestionsTitle(int count) =>
    'Suggestions Discogs ($count)';

class WishlistSuggestionsBanner extends StatefulWidget {
  final CollectionCategory category;
  /// Injecte des suggestions (tests) sans appel réseau.
  final List<WishlistSuggestion>? debugSuggestions;

  const WishlistSuggestionsBanner({
    super.key,
    required this.category,
    this.debugSuggestions,
  });

  @override
  State<WishlistSuggestionsBanner> createState() =>
      _WishlistSuggestionsBannerState();
}

class _WishlistSuggestionsBannerState extends State<WishlistSuggestionsBanner> {
  WishlistSuggestionService? _service;
  List<WishlistSuggestion> _suggestions = [];
  bool _loading = true;
  late bool _expanded;
  final Set<String> _adding = {};

  @override
  void initState() {
    super.initState();
    _expanded = wishlistSuggestionsStartExpanded(widget.category);
    _load();
  }

  @override
  void didUpdateWidget(covariant WishlistSuggestionsBanner oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.category != widget.category) {
      _loading = true;
      _suggestions = [];
      _load();
    }
  }

  Future<void> _load() async {
    final injected = widget.debugSuggestions;
    if (injected != null) {
      _suggestions = List<WishlistSuggestion>.from(injected);
      _loading = false;
      return;
    }
    if (!WishlistSuggestionService.supports(widget.category)) {
      if (mounted) setState(() => _loading = false);
      return;
    }
    try {
      final list = await (_service ??= WishlistSuggestionService())
          .fetchSuggestions(widget.category);
      if (mounted) setState(() => _suggestions = list);
    } catch (_) {
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String get _subtitle {
    return switch (widget.category) {
      CollectionCategory.boardgame =>
        'D’après les jeux bien notés de tes amis (genres BGG)',
      CollectionCategory.movie =>
        'Films bien notés chez tes amis, ou tendances TMDB',
      CollectionCategory.media =>
        'Albums appréciés par tes amis, ou populaires Discogs',
      CollectionCategory.videogame =>
        'Jeux bien notés chez tes amis, ou populaires RAWG',
      CollectionCategory.book =>
        'Lectures bien notées chez tes amis, ou mangas tendance',
      CollectionCategory.card =>
        'Cartes que tes amis ont déjà — idées d’échange ou de chase',
      CollectionCategory.lego =>
        'Sets que tes amis ont déjà — idées à choper',
      CollectionCategory.miniature =>
        'Kits que tes amis ont — idées d’armée / échange',
      CollectionCategory.sneaker =>
        'Paires que tes amis ont déjà',
      CollectionCategory.perfume =>
        'Flacons appréciés chez tes amis',
      CollectionCategory.spirit =>
        'Bouteilles que tes amis ont en cave',
      CollectionCategory.figure =>
        'Figurines que tes amis collectionnent',
      _ => 'Idées à choper',
    };
  }

  Future<void> _addToWishlist(WishlistSuggestion s) async {
    final key = s.title.toLowerCase();
    if (_adding.contains(key)) return;
    final userId = Supabase.instance.client.auth.currentUser?.id;
    if (userId == null) return;

    setState(() => _adding.add(key));
    try {
      if (s.category == CollectionCategory.book) {
        await _addBookSuggestion(s);
      } else {
        final meta = Map<String, dynamic>.from(s.metadata);
        if (s.bggId != null && s.bggId!.isNotEmpty) {
          meta['bgg_id'] = s.bggId;
        }
        meta['wishlist_suggestion'] = true;

        final draft = CollectionItem(
          id: '',
          title: s.title,
          category: s.category,
          imageUrl: s.imageUrl,
          isWishlist: true,
          quantity: 0,
          metadata: meta,
          locationUserId: userId,
          addedBy: userId,
        );
        await Supabase.instance.client.from('collection_items').insert(
              buildCollectionItemInsertPayload(
                item: draft,
                addedBy: userId,
                isWishlist: true,
                defaultUserId: userId,
              ),
            );
      }
      CollectionRefresh.instance.bump();
      if (!mounted) return;
      setState(() {
        _suggestions = _suggestions.where((x) => x.title != s.title).toList();
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('« ${s.title} » ajouté à la wishlist')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Impossible d’ajouter : $e')),
      );
    } finally {
      if (mounted) setState(() => _adding.remove(key));
    }
  }

  Future<void> _addBookSuggestion(WishlistSuggestion s) async {
    final books = BookSeriesService();
    final sub = _bookSubcategoryFor(s);
    final resolved = await books.resolveStandaloneBook(
      bookTitle: s.title,
      subcategory: sub,
      coverUrl: s.imageUrl,
    );
    final series = await books.fetchSeriesById(resolved.seriesId);
    if (series == null) {
      throw StateError('Série introuvable après création');
    }
    final volumes = await books.fetchVolumes(resolved.seriesId);
    final volume = volumes.cast<BookVolume?>().firstWhere(
          (v) => v?.id == resolved.volumeId,
          orElse: () => volumes.isEmpty ? null : volumes.first,
        );
    if (volume == null) {
      throw StateError('Tome introuvable après création');
    }
    final meta = Map<String, dynamic>.from(series.metadata);
    meta['wishlist_suggestion'] = true;
    for (final e in s.metadata.entries) {
      meta.putIfAbsent(e.key, () => e.value);
    }
    await books.updateSeries(series.copyWith(metadata: meta));
    await books.toggleVolumeWishlist(
      series: series,
      slot: BookVolumeSlot(
        volume: volume,
        status: BookVolumeStatus.missing,
      ),
      wishlist: true,
    );
    BooksCollectionCache.instance.markStale();
  }

  BookSubcategory _bookSubcategoryFor(WishlistSuggestion s) {
    final raw = '${s.metadata['subcategory'] ?? s.metadata['import_source']}'
        .toLowerCase();
    if (raw.contains('manga') || raw.contains('anilist')) {
      return BookSubcategory.manga;
    }
    if (raw.contains('comic')) return BookSubcategory.comics;
    if (raw.contains('bd')) return BookSubcategory.bd;
    return BookSubcategory.novel;
  }

  @override
  Widget build(BuildContext context) {
    if (!WishlistSuggestionService.supports(widget.category)) {
      return const SizedBox.shrink();
    }
    if (_loading) return const SizedBox.shrink();
    if (_suggestions.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      child: Card(
        color: Theme.of(context).colorScheme.primaryContainer.withValues(
              alpha: 0.35,
            ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ListTile(
              dense: true,
              leading: const Icon(Icons.lightbulb_outline),
              title: Text(
                widget.category == CollectionCategory.media
                    ? mediaWishlistSuggestionsTitle(_suggestions.length)
                    : 'Tu pourrais ajouter…',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              subtitle: widget.category == CollectionCategory.media && !_expanded
                  ? null
                  : Text(
                      _subtitle,
                      style: const TextStyle(fontSize: 12),
                    ),
              trailing: IconButton(
                icon: Icon(_expanded ? Icons.expand_less : Icons.expand_more),
                onPressed: () => setState(() => _expanded = !_expanded),
              ),
              onTap: () => setState(() => _expanded = !_expanded),
            ),
            if (_expanded &&
                (widget.category == CollectionCategory.book ||
                    widget.category == CollectionCategory.media))
              SizedBox(
                height: 92,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                  itemCount: _suggestions.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 8),
                  itemBuilder: (context, i) {
                    final s = _suggestions[i];
                    final busy = _adding.contains(s.title.toLowerCase());
                    return SizedBox(
                      width: 280,
                      child: Material(
                        color: Theme.of(context)
                            .colorScheme
                            .surface
                            .withValues(alpha: 0.55),
                        borderRadius: BorderRadius.circular(12),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: busy ? null : () => _addToWishlist(s),
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(8, 8, 4, 8),
                            child: Row(
                              children: [
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(6),
                                  child: SizedBox(
                                    width: widget.category ==
                                            CollectionCategory.media
                                        ? 52
                                        : 42,
                                    height: widget.category ==
                                            CollectionCategory.media
                                        ? 52
                                        : 62,
                                    child: s.imageUrl != null
                                        ? BggNetworkImage(url: s.imageUrl!)
                                        : ColoredBox(
                                            color: Colors.grey.shade800,
                                            child: Icon(widget.category.icon),
                                          ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Text(
                                        s.title,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                          fontSize: 13,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        s.reason,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(fontSize: 11),
                                      ),
                                    ],
                                  ),
                                ),
                                busy
                                    ? const Padding(
                                        padding: EdgeInsets.all(8),
                                        child: SizedBox(
                                          width: 18,
                                          height: 18,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                          ),
                                        ),
                                      )
                                    : IconButton(
                                        tooltip: 'Ajouter à la wishlist',
                                        visualDensity: VisualDensity.compact,
                                        icon: const Icon(
                                          Icons.favorite_border,
                                          size: 20,
                                        ),
                                        onPressed: () => _addToWishlist(s),
                                      ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              )
            else if (_expanded)
              ..._suggestions.map(
                (s) {
                  final busy = _adding.contains(s.title.toLowerCase());
                  return ListTile(
                    dense: true,
                    leading: s.imageUrl != null
                        ? ClipRRect(
                            borderRadius: BorderRadius.circular(6),
                            child: SizedBox(
                              width: 40,
                              height: 40,
                              child: BggNetworkImage(url: s.imageUrl!),
                            ),
                          )
                        : Icon(widget.category.icon),
                    title: Text(
                      s.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(
                      s.reason,
                      style: const TextStyle(fontSize: 11),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: busy
                        ? const SizedBox(
                            width: 24,
                            height: 24,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : IconButton(
                            tooltip: 'Ajouter à la wishlist',
                            icon: const Icon(Icons.favorite_border),
                            onPressed: () => _addToWishlist(s),
                          ),
                    onTap: busy ? null : () => _addToWishlist(s),
                  );
                },
              ),
          ],
        ),
      ),
    );
  }
}
