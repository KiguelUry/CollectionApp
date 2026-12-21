import '../models/collection_category.dart';
import '../models/collection_item.dart';
import '../utils/book_series_normalizer.dart';
import '../utils/friend_catalog_match.dart';
import '../utils/friend_item_overlap.dart';

/// Un ami qui possède une série / un tome livre.
class BookFriendOwnerHit {
  final FriendCatalogHit hit;
  final List<CollectionItem> volumes;

  const BookFriendOwnerHit({required this.hit, required this.volumes});

  String get username => hit.friend.username;
  int get volumeCount => volumes.length;

  String get volumesLabel {
    final nums = <String>[];
    for (final item in volumes) {
      final parsed = BookSeriesNormalizer.parse(item.title);
      if (parsed.hasVolume) {
        nums.add('T${parsed.volumeNumber!.round()}');
      }
    }
    if (nums.isEmpty) {
      return volumeCount == 1 ? '1 tome' : '$volumeCount tomes';
    }
    nums.sort();
    if (nums.length <= 6) return nums.join(', ');
    return '${nums.take(5).join(', ')}… · $volumeCount tomes';
  }
}

String? _isbnOf(CollectionItem item) {
  final meta = item.metadata ?? const <String, dynamic>{};
  for (final key in ['isbn', 'isbn13', 'isbn_13', 'isbn10']) {
    final v = meta[key]?.toString().replaceAll(RegExp(r'[^0-9Xx]'), '');
    if (v != null && v.length >= 10) return v.toUpperCase();
  }
  return null;
}

String _seriesKeyOf(CollectionItem item) {
  final metaName = item.metadata?['series_name']?.toString();
  final raw = (metaName != null && metaName.trim().isNotEmpty)
      ? metaName
      : item.title;
  return BookSeriesNormalizer.normalizeKey(
    BookSeriesNormalizer.displaySeriesName(raw),
  );
}

bool bookItemsMatchCatalog(CollectionItem mine, CollectionItem theirs) {
  if (mine.category != CollectionCategory.book ||
      theirs.category != CollectionCategory.book) {
    return catalogItemsMatch(mine, theirs);
  }
  final a = _isbnOf(mine);
  final b = _isbnOf(theirs);
  if (a != null && b != null && a == b) return true;
  final left = overlapKeysForItem(mine);
  final right = overlapKeysForItem(theirs);
  if (left.any(right.contains)) return true;
  return _seriesKeyOf(mine) == _seriesKeyOf(theirs) &&
      _seriesKeyOf(mine).isNotEmpty;
}

/// Match social « Amis qui l’ont » sur titre de série normalisé, ISBN, ids.
List<BookFriendOwnerHit> matchFriendsWhoOwnBook({
  required String seriesName,
  required Iterable<FriendCatalogHit> catalog,
  CollectionItem? volumeItem,
  int? volumeNumber,
  Iterable<String> isbns = const [],
}) {
  final wantSeries = BookSeriesNormalizer.normalizeKey(
    BookSeriesNormalizer.displaySeriesName(seriesName),
  );
  final wantIsbn = {
    for (final raw in isbns)
      raw.replaceAll(RegExp(r'[^0-9Xx]'), '').toUpperCase(),
  }..removeWhere((s) => s.length < 10);

  final byFriend = <String, List<FriendCatalogHit>>{};
  for (final hit in catalog) {
    final item = hit.item;
    if (item.category != CollectionCategory.book) continue;
    if (item.isWishlist || item.isSold) continue;

    var matched = false;
    if (volumeItem != null && bookItemsMatchCatalog(volumeItem, item)) {
      matched = true;
    }
    final isbn = _isbnOf(item);
    if (!matched && isbn != null && wantIsbn.contains(isbn)) {
      matched = true;
    }
    if (!matched && wantSeries.isNotEmpty && _seriesKeyOf(item) == wantSeries) {
      if (volumeNumber != null) {
        final parsed = BookSeriesNormalizer.parse(item.title);
        matched = parsed.hasVolume &&
            parsed.volumeNumber!.round() == volumeNumber;
      } else {
        matched = true;
      }
    }
    if (!matched) continue;
    byFriend.putIfAbsent(hit.friend.profileId, () => []).add(hit);
  }

  return [
    for (final entry in byFriend.entries)
      BookFriendOwnerHit(
        hit: entry.value.first,
        volumes: [for (final h in entry.value) h.item],
      ),
  ];
}
