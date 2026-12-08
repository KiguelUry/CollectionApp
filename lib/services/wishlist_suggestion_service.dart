import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/collection_category.dart';
import '../utils/boardgame_genres.dart';
import '../utils/collection_item_filters.dart';
import 'anilist_manga_service.dart';
import 'friend_service.dart';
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
      category == CollectionCategory.book;

  Future<List<WishlistSuggestion>> fetchSuggestions(
    CollectionCategory category, {
    int limit = 5,
  }) async {
    if (!supports(category)) return const [];
    if (category == CollectionCategory.boardgame) {
      return fetchBoardgameSuggestions(limit: limit);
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

    final myRows = await _client
        .from('collection_items')
        .select('title, is_wishlist, metadata')
        .eq('category', category.dbValue)
        .or('added_by.eq.$userId,location_user_id.eq.$userId');

    final ownedTitles = <String>{};
    for (final row in myRows as List) {
      final t = (row['title'] as String?)?.trim().toLowerCase();
      if (t != null && t.isNotEmpty) ownedTitles.add(t);
    }

    final genreScores = <String, int>{};
    final candidates = <Map<String, dynamic>>[];

    for (final friendId in friendIds) {
      try {
        if (!await _friends.canViewFriendCollection(friendId)) continue;
        final rows = await _friends.fetchFriendCollectionItems(friendId);
        for (final item in rows) {
          if (item.category != category) continue;
          if (item.isWishlist || !isActiveCollectionItem(item)) continue;
          if ((item.rating ?? 0) < minRating) continue;

          if (preferGenres && category == CollectionCategory.boardgame) {
            final genres = boardgameGenresFromMetadata(item.metadata);
            for (final g in genres) {
              genreScores[g] = (genreScores[g] ?? 0) + 1;
            }
          }

          final key = item.title.trim().toLowerCase();
          if (ownedTitles.contains(key)) continue;

          candidates.add({
            'title': item.title,
            'image_url': item.imageUrl,
            'rating': item.rating,
            'metadata': item.metadata,
            'genres': preferGenres
                ? boardgameGenresFromMetadata(item.metadata)
                : const <String>[],
          });
        }
      } catch (_) {
        continue;
      }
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
      final key = title.trim().toLowerCase();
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
        reason =
            'Un ami l’a noté ${(c['rating'] as double?)?.toStringAsFixed(1) ?? '4'}+.';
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

    final myRows = await _client
        .from('collection_items')
        .select('title')
        .eq('category', category.dbValue)
        .or('added_by.eq.$userId,location_user_id.eq.$userId');
    final owned = <String>{
      for (final row in myRows as List)
        if ((row['title'] as String?)?.trim().isNotEmpty == true)
          (row['title'] as String).trim().toLowerCase(),
    };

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
          if (title.isEmpty || owned.contains(title.toLowerCase())) continue;
          out.add(
            WishlistSuggestion(
              title: title,
              imageUrl: m.coverUrl,
              reason: 'Manga tendance sur AniList',
              category: category,
              metadata: {
                if (m.anilistId != null) 'anilist_id': m.anilistId,
                'import_source': 'anilist_trending',
                if (m.author != null) 'author': m.author,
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
