import '../models/book_series.dart';
import '../models/book_subcategory.dart';
import '../models/book_volume.dart';
import '../models/collection_item.dart';
import 'book_series_normalizer.dart';

/// Cooldown local (SharedPreferences) entre deux scans auto d’une série.
const bookSeriesResyncCooldown = Duration(hours: 24);

String bookSeriesResyncPrefsKey(String seriesId) =>
    'book_series_resync_$seriesId';

bool bookSeriesResyncCooldownElapsed({
  required DateTime? lastAt,
  DateTime? now,
  Duration ttl = bookSeriesResyncCooldown,
}) {
  if (lastAt == null) return true;
  return (now ?? DateTime.now()).difference(lastAt) >= ttl;
}

/// Série encore susceptible de recevoir de nouveaux tomes.
bool bookSeriesLooksOngoing(BookSeries series) {
  if (series.isStandalone) return false;
  final status =
      (series.metadata['catalog_status'] ?? '').toString().trim().toLowerCase();
  if (status == 'completed' ||
      status == 'finished' ||
      status == 'cancelled') {
    return false;
  }
  return true;
}

bool bookSeriesCoverIsPlaceholder(String? url) {
  final u = (url ?? '').trim().toLowerCase();
  if (u.isEmpty) return true;
  return u.contains('placeholder') ||
      u.contains('no-cover') ||
      u.contains('nocover') ||
      u.contains('image_not_available') ||
      u.contains('books.google.com/googlebooks/images/no_cover');
}

bool bookSeriesCoverIsJapaneseOriginal(String? url) {
  final u = (url ?? '').trim().toLowerCase();
  if (u.isEmpty) return false;
  return u.contains('mangadex');
}

bool bookSeriesIncomingCoverIsPreferred({
  required String? existing,
  required String incoming,
}) {
  final next = incoming.trim();
  if (next.isEmpty) return false;
  if (bookSeriesCoverIsPlaceholder(existing)) return true;
  if (bookSeriesCoverIsJapaneseOriginal(existing) &&
      !bookSeriesCoverIsJapaneseOriginal(next)) {
    return true;
  }
  return false;
}

/// Instantané catalogue (aucune écriture, aucun champ utilisateur).
class BookSeriesCatalogSnapshot {
  final int publishedCount;
  final Map<int, String> coversByVolume;
  final Map<int, String> publishedDatesByVolume;
  final String? status;
  final String? author;
  final String? seriesCoverUrl;

  const BookSeriesCatalogSnapshot({
    this.publishedCount = 0,
    this.coversByVolume = const {},
    this.publishedDatesByVolume = const {},
    this.status,
    this.author,
    this.seriesCoverUrl,
  });

  BookSeriesCatalogSnapshot merge(BookSeriesCatalogSnapshot other) {
    final covers = Map<int, String>.from(coversByVolume);
    for (final e in other.coversByVolume.entries) {
      final prev = covers[e.key];
      if (prev == null ||
          bookSeriesIncomingCoverIsPreferred(existing: prev, incoming: e.value)) {
        covers[e.key] = e.value;
      }
    }
    final dates = Map<int, String>.from(publishedDatesByVolume)
      ..addAll(other.publishedDatesByVolume);
    final count = publishedCount > other.publishedCount
        ? publishedCount
        : other.publishedCount;
    return BookSeriesCatalogSnapshot(
      publishedCount: count,
      coversByVolume: covers,
      publishedDatesByVolume: dates,
      status: other.status ?? status,
      author: (other.author != null && other.author!.trim().isNotEmpty)
          ? other.author
          : author,
      seriesCoverUrl: (seriesCoverUrl != null && seriesCoverUrl!.isNotEmpty)
          ? seriesCoverUrl
          : other.seriesCoverUrl,
    );
  }
}

/// Plan de fusion : uniquement totaux, tomes manquants et couvertures.
class BookSeriesResyncPlan {
  final int previousTotal;
  final int nextTotal;
  final List<int> missingVolumeNumbers;
  final Map<int, String> coverUpdates;
  final Map<int, String> dateUpdates;

  const BookSeriesResyncPlan({
    required this.previousTotal,
    required this.nextTotal,
    required this.missingVolumeNumbers,
    required this.coverUpdates,
    required this.dateUpdates,
  });

  int get addedVolumeCount => missingVolumeNumbers.length;

  bool get hasChanges =>
      addedVolumeCount > 0 ||
      nextTotal > previousTotal ||
      coverUpdates.isNotEmpty ||
      dateUpdates.isNotEmpty;
}

int bookSeriesStoredVolumeCount({
  required BookSeries series,
  required List<BookVolume> volumes,
}) {
  var total = series.expectedVolumeCount ?? 0;
  for (final v in volumes) {
    if (v.isHorsSerie || v.isChapterOrScan) continue;
    final n = v.volumeNumber.round();
    if (n > total) total = n;
  }
  return total;
}

/// Fusion pure : n’émet jamais d’écriture sur possédé / lu / note / prêt / lieu.
BookSeriesResyncPlan planBookSeriesResync({
  required BookSeries series,
  required List<BookVolume> volumes,
  required BookSeriesCatalogSnapshot catalog,
}) {
  final previousTotal = bookSeriesStoredVolumeCount(
    series: series,
    volumes: volumes,
  );
  final existingNums = <int>{
    for (final v in volumes)
      if (!v.isHorsSerie && !v.isChapterOrScan && v.volumeNumber >= 1)
        v.volumeNumber.round(),
  };
  var catalogCount = catalog.publishedCount;
  if (catalog.coversByVolume.isNotEmpty) {
    final coverMax =
        catalog.coversByVolume.keys.reduce((a, b) => a > b ? a : b);
    if (coverMax > catalogCount) catalogCount = coverMax;
  }
  final nextTotal = catalogCount > previousTotal ? catalogCount : previousTotal;

  final missing = <int>[];
  for (var n = 1; n <= nextTotal; n++) {
    if (!existingNums.contains(n)) missing.add(n);
  }

  final byNum = <int, BookVolume>{
    for (final v in volumes)
      if (!v.isHorsSerie) v.volumeNumber.round(): v,
  };
  final coverUpdates = <int, String>{};
  final dateUpdates = <int, String>{};
  for (final e in catalog.coversByVolume.entries) {
    if (e.key < 1 || e.key > nextTotal) continue;
    final incoming = e.value.trim();
    if (incoming.isEmpty) continue;
    final existing = byNum[e.key]?.coverUrl;
    if (bookSeriesIncomingCoverIsPreferred(
      existing: existing,
      incoming: incoming,
    )) {
      coverUpdates[e.key] = incoming;
    }
  }
  for (final e in catalog.publishedDatesByVolume.entries) {
    if (e.key < 1 || e.key > nextTotal) continue;
    final date = e.value.trim();
    if (date.isEmpty) continue;
    final current = byNum[e.key]?.metadata['published_date']?.toString().trim();
    if (current == null || current.isEmpty) {
      dateUpdates[e.key] = date;
    }
  }

  return BookSeriesResyncPlan(
    previousTotal: previousTotal,
    nextTotal: nextTotal,
    missingVolumeNumbers: missing,
    coverUpdates: coverUpdates,
    dateUpdates: dateUpdates,
  );
}

/// Copie défensive des champs utilisateur — le plan ne doit jamais les toucher.
class BookSeriesUserVolumeSnapshot {
  final String volumeId;
  final int number;
  final bool owned;
  final bool read;
  final double? rating;
  final bool onLoan;
  final String? location;
  final bool wishlist;
  final DateTime? addedAt;

  const BookSeriesUserVolumeSnapshot({
    required this.volumeId,
    required this.number,
    required this.owned,
    required this.read,
    this.rating,
    required this.onLoan,
    this.location,
    required this.wishlist,
    this.addedAt,
  });

  @override
  bool operator ==(Object other) {
    return other is BookSeriesUserVolumeSnapshot &&
        other.volumeId == volumeId &&
        other.number == number &&
        other.owned == owned &&
        other.read == read &&
        other.rating == rating &&
        other.onLoan == onLoan &&
        other.location == location &&
        other.wishlist == wishlist &&
        other.addedAt == addedAt;
  }

  @override
  int get hashCode => Object.hash(
        volumeId,
        number,
        owned,
        read,
        rating,
        onLoan,
        location,
        wishlist,
        addedAt,
      );
}

List<BookSeriesUserVolumeSnapshot> snapshotBookSeriesUserFields({
  required List<BookVolume> volumes,
  required List<CollectionItem> items,
}) {
  final itemByVolume = <String, CollectionItem>{};
  for (final item in items) {
    final vid = item.volumeId;
    if (vid == null || vid.isEmpty) continue;
    itemByVolume[vid] = item;
  }
  final out = <BookSeriesUserVolumeSnapshot>[];
  for (final v in volumes) {
    if (v.isHorsSerie) continue;
    final item = itemByVolume[v.id];
    final meta = item?.metadata ?? const <String, dynamic>{};
    out.add(
      BookSeriesUserVolumeSnapshot(
        volumeId: v.id,
        number: v.volumeNumber.round(),
        owned: item != null && !item.isWishlist && !item.isSold,
        read: v.isRead || meta['is_read'] == true,
        rating: item?.rating,
        onLoan: item?.isOnLoan ?? false,
        location: item?.locationLabel,
        wishlist: item?.isWishlist ?? false,
        addedAt: item?.createdAt,
      ),
    );
  }
  out.sort((a, b) => a.number.compareTo(b.number));
  return out;
}

String bookSeriesResyncSnackLabel(int added, {required bool silent}) {
  if (added <= 0) {
    return silent ? '' : 'Série déjà à jour';
  }
  if (added == 1) {
    return silent ? '+1 nouveau tome détecté' : '+1 nouveau tome ajouté';
  }
  return silent
      ? '+$added nouveaux tomes détectés'
      : '+$added nouveaux tomes ajoutés';
}

class BookSeriesSearchUpdateAction {
  final bool alreadyTracked;
  final int catalogCount;
  final int storedCount;

  const BookSeriesSearchUpdateAction({
    required this.alreadyTracked,
    required this.catalogCount,
    required this.storedCount,
  });

  int get delta {
    final d = catalogCount - storedCount;
    return d > 0 ? d : 0;
  }

  bool get canUpdate => alreadyTracked && delta > 0;

  String get buttonLabel {
    if (!alreadyTracked) return 'Ajouter';
    if (!canUpdate) return '✓ Ajouté';
    if (delta == 1) return 'Mettre à jour (+1 tome)';
    return 'Mettre à jour (+$delta tomes)';
  }
}

String bookWishlistSuggestionTitleKey(String title) {
  final series = BookSeriesNormalizer.displaySeriesName(title);
  return BookSeriesNormalizer.mergeKey(series.isEmpty ? title : series);
}

Set<String> bookWishlistCatalogIdsFromMetadata(Map<String, dynamic> metadata) {
  const keys = [
    'anilist_id',
    'mangadex_id',
    'google_books_id',
    'isbn',
    'isbn13',
    'isbn_13',
    'openlibrary_id',
    'olid',
  ];
  final out = <String>{};
  for (final k in keys) {
    final v = metadata[k]?.toString().trim();
    if (v != null && v.isNotEmpty) out.add('$k:$v');
  }
  return out;
}

class BookWishlistFollowIndex {
  final Set<String> titleKeys;
  final Set<String> catalogIds;

  const BookWishlistFollowIndex({
    this.titleKeys = const {},
    this.catalogIds = const {},
  });

  bool containsSuggestion({
    required String title,
    Map<String, dynamic> metadata = const {},
  }) {
    final key = bookWishlistSuggestionTitleKey(title);
    if (key.isNotEmpty && titleKeys.contains(key)) return true;
    for (final id in bookWishlistCatalogIdsFromMetadata(metadata)) {
      if (catalogIds.contains(id)) return true;
    }
    return false;
  }
}

BookWishlistFollowIndex buildBookWishlistFollowIndex({
  required Iterable<BookSeries> series,
  Iterable<CollectionItem> items = const [],
}) {
  final titles = <String>{};
  final ids = <String>{};
  for (final s in series) {
    final key = BookSeriesNormalizer.mergeKey(s.name);
    if (key.isNotEmpty) titles.add(key);
    ids.addAll(bookWishlistCatalogIdsFromMetadata(s.metadata));
  }
  for (final item in items) {
    if (item.isSold) continue;
    final parsed = BookSeriesNormalizer.parse(item.title);
    final name = parsed.seriesName ?? item.title;
    final key = BookSeriesNormalizer.mergeKey(name);
    if (key.isNotEmpty) titles.add(key);
    ids.addAll(bookWishlistCatalogIdsFromMetadata(item.metadata ?? const {}));
  }
  return BookWishlistFollowIndex(titleKeys: titles, catalogIds: ids);
}

List<T> filterBookWishlistSuggestions<T>({
  required List<T> suggestions,
  required BookWishlistFollowIndex follow,
  required String Function(T) titleOf,
  Map<String, dynamic> Function(T)? metadataOf,
}) {
  return [
    for (final s in suggestions)
      if (!follow.containsSuggestion(
        title: titleOf(s),
        metadata: metadataOf?.call(s) ?? const {},
      ))
        s,
  ];
}

class BookWishlistAddResolution {
  final String seriesName;
  final BookSubcategory subcategory;
  final int? volumeCount;
  final String? coverUrl;
  final String? author;
  final bool alreadyFollowed;

  const BookWishlistAddResolution({
    required this.seriesName,
    required this.subcategory,
    this.volumeCount,
    this.coverUrl,
    this.author,
    this.alreadyFollowed = false,
  });
}

BookSubcategory bookWishlistSubcategoryFromMetadata(
  Map<String, dynamic> metadata,
) {
  final raw =
      '${metadata['subcategory'] ?? metadata['subcategory_hint'] ?? metadata['import_source'] ?? ''}'
          .toLowerCase();
  if (raw.contains('manga') || raw.contains('anilist') || raw.contains('mangadex')) {
    return BookSubcategory.manga;
  }
  if (raw.contains('comic')) return BookSubcategory.comics;
  if (raw.contains('bd') || raw.contains('bande')) return BookSubcategory.bd;
  if (raw.contains('novel') || raw.contains('roman')) {
    return BookSubcategory.novel;
  }
  return BookSubcategory.novel;
}

int? bookWishlistVolumeCountFromMetadata(Map<String, dynamic> metadata) {
  const keys = [
    'expected_volume_count',
    'volume_count',
    'volumes',
    'estimated_volumes',
    'total_volumes',
  ];
  for (final k in keys) {
    final raw = metadata[k];
    if (raw is int && raw > 0) return raw;
    if (raw is num && raw > 0) return raw.round();
    final n = int.tryParse(raw?.toString() ?? '');
    if (n != null && n > 0) return n;
  }
  return null;
}

BookWishlistAddResolution planBookWishlistSuggestionAdd({
  required String title,
  Map<String, dynamic> metadata = const {},
  String? imageUrl,
  BookSeries? existing,
}) {
  final seriesName = BookSeriesNormalizer.displaySeriesName(title);
  if (existing != null) {
    return BookWishlistAddResolution(
      seriesName: existing.name,
      subcategory: existing.subcategory,
      volumeCount: existing.expectedVolumeCount,
      coverUrl: existing.coverUrl ?? imageUrl,
      author: existing.author,
      alreadyFollowed: true,
    );
  }
  var sub = bookWishlistSubcategoryFromMetadata(metadata);
  final hasExplicitSub = (metadata['subcategory'] ??
          metadata['subcategory_hint'] ??
          metadata['import_source'] ??
          '')
      .toString()
      .trim()
      .isNotEmpty;
  if (!hasExplicitSub) {
    final detected = BookSeriesNormalizer.detectSubcategory(
      seriesName: seriesName,
      publisher: metadata['publisher']?.toString(),
      author: metadata['author']?.toString(),
      title: title,
    );
    if (detected != null && detected != BookSubcategory.other) {
      sub = detected;
    }
  }
  return BookWishlistAddResolution(
    seriesName: seriesName.isEmpty ? title.trim() : seriesName,
    subcategory: sub,
    volumeCount: bookWishlistVolumeCountFromMetadata(metadata),
    coverUrl: imageUrl,
    author: metadata['author']?.toString(),
  );
}
