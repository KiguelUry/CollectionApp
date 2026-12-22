import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/book_subcategory.dart';
import '../models/collection_category.dart';
import '../utils/boardgame_genres.dart';
import '../utils/book_series_normalizer.dart';
import '../utils/book_series_resync.dart';
import 'anilist_manga_service.dart';
import 'friend_service.dart';
import 'inventory_service.dart';
import 'media_catalog_service.dart';
import 'movie_catalog_service.dart';
import 'rawg_service.dart';

/// Suggestion « Tu pourrais ajouter… » (amis bien notés, sinon tendances catalogue).
class WishlistSuggestion {
  final String title;
  final String? imageUrl;
  final String reason;
  final String? bggId;
  final List<String> genres;
  final CollectionCategory category;
  final Map<String, dynamic> metadata;

  const WishlistSuggestion({
    required this.title,
    this.imageUrl,
    required this.reason,
    this.bggId,
    this.genres = const [],
    required this.category,
    this.metadata = const {},
  });
}

class WishlistSuggestionService {
  final _client = Supabase.instance.client;
  final _friends = FriendService();

  static bool supports(CollectionCategory category) =>
      category == CollectionCategory.boardgame ||
      category == CollectionCategory.movie ||
      category == CollectionCategory.media ||
      category == CollectionCategory.videogame ||
      category == CollectionCategory.book ||
      category == CollectionCategory.card ||
      category == CollectionCategory.lego ||
      category == CollectionCategory.miniature ||
      category == CollectionCategory.sneaker ||
      category == CollectionCategory.perfume ||
      category == CollectionCategory.spirit ||
      category == CollectionCategory.figure;

  Future<List<WishlistSuggestion>> fetchSuggestions(
    CollectionCategory category, {
    int limit = 5,
  }) async {
    if (!supports(category)) return const [];
    if (category == CollectionCategory.boardgame) {
      return fetchBoardgameSuggestions(limit: limit);
    }
    if (category == CollectionCategory.card ||
        category == CollectionCategory.lego ||
        category == CollectionCategory.miniature ||
        category == CollectionCategory.sneaker ||
        category == CollectionCategory.perfume ||
        category == CollectionCategory.spirit ||
        category == CollectionCategory.figure) {
      return _friendRatedSuggestions(category, limit: limit, minRating: 0);
    }

    final fromFriends = await _friendRatedSuggestions(category, limit: limit);
    if (fromFriends.isNotEmpty) return fromFriends;
    return _catalogFallback(category, limit: limit);
  }

  Future<List<WishlistSuggestion>> fetchBoardgameSuggestions({
    int limit = 5,
  }) async {
    final fromFriends = await _friendRatedSuggestions(
      CollectionCategory.boardgame,
      limit: limit,
      minRating: 4,
      preferGenres: true,
    );
    if (fromFriends.isNotEmpty) return fromFriends;
    return const [];
  }

  Future<List<WishlistSuggestion>> _friendRatedSuggestions(
    CollectionCategory category, {
    int limit = 5,
    double minRating = 3.5,
    bool preferGenres = false,
  }) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return [];

    final friendIds = await _friends.listFriendProfileIds();
    if (friendIds.isEmpty) return [];

    // Inventaire local (cache) plutôt qu’un SELECT dédié.
    final ownedTitles = <String>{};
    try {
      for (final item in await InventoryService().fetchOwnedItems()) {
        if (item.category != category) continue;
        final t = item.title.trim().toLowerCase();
        if (t.isNotEmpty) ownedTitles.add(t);
        if (category == CollectionCategory.book) {
          ownedTitles.add(bookWishlistSuggestionTitleKey(item.title));
        }
      }
    } catch (_) {}

    final viewable = <String>[];
    for (final friendId in friendIds) {
      try {
        if (await _friends.canViewFriendCollection(friendId)) {
          viewable.add(friendId);
        }
      } catch (_) {}
    }
    if (viewable.isEmpty) return [];

    // 1 requête légère pour tous les amis visibles (plus N× SELECT *).
    List rows;
    try {
      var query = _client
          .from('collection_items')
          .select(
            'title, image_url, rating, metadata, category, added_by, subcategory',
          )
          .eq('category', category.dbValue)
          .eq('is_wishlist', false)
          .inFilter('added_by', viewable);
      if (minRating > 0) {
        query = query.gte('rating', minRating);
      }
      rows = await query.order('rating', ascending: false).limit(80) as List;
    } catch (_) {
      return [];
    }

    final genreScores = <String, int>{};
    final candidates = <Map<String, dynamic>>[];

    for (final raw in rows) {
      final map = Map<String, dynamic>.from(raw as Map);
      var title = (map['title'] as String?)?.trim() ?? '';
      if (title.isEmpty) continue;
      if (category == CollectionCategory.book) {
        final seriesName = BookSeriesNormalizer.displaySeriesName(title);
        if (seriesName.isNotEmpty) title = seriesName;
      }
      final key = title.toLowerCase();
      if (ownedTitles.contains(key)) continue;
      if (category == CollectionCategory.book &&
          ownedTitles.contains(bookWishlistSuggestionTitleKey(title))) {
        continue;
      }

      final rating = (map['rating'] as num?)?.toDouble() ?? 0;
      final meta = map['metadata'] is Map
          ? Map<String, dynamic>.from(map['metadata'] as Map)
          : <String, dynamic>{};
      final genres = preferGenres && category == CollectionCategory.boardgame
          ? boardgameGenresFromMetadata(meta)
          : const <String>[];
      if (preferGenres) {
        for (final g in genres) {
          genreScores[g] = (genreScores[g] ?? 0) + 1;
        }
      }

      if (category == CollectionCategory.book) {
        final sub = map['subcategory']?.toString();
        if (sub != null && sub.isNotEmpty) {
          meta.putIfAbsent('subcategory', () => sub);
        }
        final cover = (map['image_url'] as String?)?.trim();
        if ((cover == null || cover.isEmpty)) {
          final metaCover = meta['cover_url']?.toString().trim();
          if (metaCover != null && metaCover.isNotEmpty) {
            map['image_url'] = metaCover;
          }
        }
      }

      candidates.add({
        'title': title,
        'image_url': map['image_url'] as String?,
        'rating': rating,
        'metadata': meta,
        'genres': genres,
      });
    }

    if (candidates.isEmpty) return [];

    final topGenres = genreScores.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final favoriteGenre = topGenres.isEmpty ? null : topGenres.first.key;

    candidates.sort((a, b) {
      final ra = a['rating'] as double? ?? 0;
      final rb = b['rating'] as double? ?? 0;
      return rb.compareTo(ra);
    });

    final seen = <String>{};
    final out = <WishlistSuggestion>[];

    for (final c in candidates) {
      final title = c['title'] as String;
      final key = category == CollectionCategory.book
          ? bookWishlistSuggestionTitleKey(title)
          : title.trim().toLowerCase();
      if (!seen.add(key)) continue;

      final genres = (c['genres'] as List).cast<String>();
      final meta = Map<String, dynamic>.from(
        (c['metadata'] as Map<String, dynamic>?) ?? const {},
      );
      final bggId = meta['bgg_id']?.toString();

      String reason;
      if (preferGenres &&
          favoriteGenre != null &&
          genres.any((g) => g.toLowerCase() == favoriteGenre.toLowerCase())) {
        reason =
            'Tes amis aiment le genre « $favoriteGenre » — celui-ci est bien noté chez eux.';
      } else {
        final rating = c['rating'] as double?;
        reason = rating != null && rating > 0
            ? 'Un ami l’a noté ${rating.toStringAsFixed(1)}+.'
            : 'Un ami l’a dans sa collection.';
      }

      out.add(
        WishlistSuggestion(
          title: title,
          imageUrl: c['image_url'] as String?,
          reason: reason,
          bggId: bggId,
          genres: genres,
          category: category,
          metadata: meta,
        ),
      );
      if (out.length >= limit) break;
    }

    return out;
  }

  Future<List<WishlistSuggestion>> _catalogFallback(
    CollectionCategory category, {
    int limit = 5,
  }) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return [];

    final owned = <String>{};
    try {
      for (final item in await InventoryService().fetchOwnedItems()) {
        if (item.category != category) continue;
        final t = item.title.trim().toLowerCase();
        if (t.isNotEmpty) owned.add(t);
        if (category == CollectionCategory.book) {
          owned.add(bookWishlistSuggestionTitleKey(item.title));
        }
      }
    } catch (_) {}

    final out = <WishlistSuggestion>[];

    switch (category) {
      case CollectionCategory.movie:
        final hits = await MovieCatalogService.discover();
        for (final h in hits) {
          final title = (h['title'] ?? '').trim();
          if (title.isEmpty || owned.contains(title.toLowerCase())) continue;
          out.add(
            WishlistSuggestion(
              title: title,
              imageUrl: h['image_url'] ?? h['image'],
              reason: 'Tendance / populaire en ce moment',
              category: category,
              metadata: Map<String, dynamic>.from(h)
                ..remove('title')
                ..remove('image_url')
                ..remove('image'),
            ),
          );
          if (out.length >= limit) break;
        }
      case CollectionCategory.media:
        final hits = await MediaCatalogService.discover(limit: limit + 8);
        for (final h in hits) {
          final title = (h['title'] ?? '').trim();
          if (title.isEmpty || owned.contains(title.toLowerCase())) continue;
          final artist = h['artist'] ?? '';
          final display =
              artist.isEmpty ? title : '$artist — $title';
          if (owned.contains(display.toLowerCase())) continue;
          out.add(
            WishlistSuggestion(
              title: display,
              imageUrl: h['image_url'] ?? h['image'],
              reason: 'Populaire sur Discogs',
              category: category,
              metadata: Map<String, dynamic>.from(h)
                ..remove('title')
                ..remove('image_url')
                ..remove('image'),
            ),
          );
          if (out.length >= limit) break;
        }
      case CollectionCategory.videogame:
        final hits = await RawgService.popular();
        for (final h in hits) {
          final title = (h['title'] ?? '').trim();
          if (title.isEmpty || owned.contains(title.toLowerCase())) continue;
          out.add(
            WishlistSuggestion(
              title: title,
              imageUrl: h['image_url'] ?? h['image'],
              reason: 'Populaire sur RAWG',
              category: category,
              metadata: Map<String, dynamic>.from(h)
                ..remove('title')
                ..remove('image_url')
                ..remove('image'),
            ),
          );
          if (out.length >= limit) break;
        }
      case CollectionCategory.book:
        final manga = await AnilistMangaService.trendingManga(limit: limit + 6);
        for (final m in manga) {
          final title = m.title.trim();
          if (title.isEmpty ||
              owned.contains(title.toLowerCase()) ||
              owned.contains(bookWishlistSuggestionTitleKey(title))) {
            continue;
          }
          out.add(
            WishlistSuggestion(
              title: title,
              imageUrl: m.coverUrl,
              reason: 'Manga tendance sur AniList',
              category: category,
              metadata: {
                if (m.anilistId != null) 'anilist_id': m.anilistId,
                'import_source': 'anilist_trending',
                'subcategory': BookSubcategory.manga.dbValue,
                if (m.author != null) 'author': m.author,
                if (m.volumes != null) 'volumes': m.volumes,
              },
            ),
          );
          if (out.length >= limit) break;
        }
      default:
        break;
    }

    return out;
  }
}
