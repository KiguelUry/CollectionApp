import '../../models/book_series.dart';
import '../../models/book_subcategory.dart';
import '../../models/book_volume.dart';
import '../../models/collection_item.dart';
import '../../services/books_collection_cache.dart';
import '../../utils/book_series_normalizer.dart';

/// Destinations accessibles depuis l'accueil Livres.
enum BooksHubDestination {
  collection,
  wishlist,
  readingPile,
  holes,
  discover,
  readingHub,
  lists,
  history,
}

/// État d'un emplacement de tome sur l'étagère.
enum BooksHubSlot { owned, missing, wishlist, upcoming }

class BooksHubVolume {
  const BooksHubVolume({
    required this.number,
    required this.slot,
    this.read = false,
    this.coverUrl,
    this.releaseDate,
  });

  final int number;
  final BooksHubSlot slot;
  final bool read;
  final String? coverUrl;
  final DateTime? releaseDate;

  bool get owned => slot == BooksHubSlot.owned;
}

/// Série prête à afficher : un emplacement par numéro de tome.
class BooksHubSeries {
  const BooksHubSeries({
    required this.series,
    required this.stats,
    required this.title,
    required this.author,
    required this.volumes,
    required this.touchedAt,
  });

  final BookSeries series;
  final BookSeriesStats stats;
  final String title;
  final String? author;

  /// Tomes 1..n, sans les hors-série.
  final List<BooksHubVolume> volumes;
  final DateTime? touchedAt;

  String get id => series.id;

  bool get isOneShot =>
      series.isStandalone ||
      (stats.totalSlots <= 1 &&
          (series.subcategory == BookSubcategory.novel ||
              series.subcategory == BookSubcategory.other));

  int get highestOwned {
    for (var i = volumes.length - 1; i >= 0; i--) {
      if (volumes[i].owned) return volumes[i].number;
    }
    return 0;
  }

  int get unreadOwned => volumes.where((v) => v.owned && !v.read).length;

  /// Premier tome possédé non lu — même règle que la Pile à lire.
  int? get firstOwnedUnread {
    for (final v in volumes) {
      if (v.owned && !v.read) return v.number;
    }
    return stats.nextOwnedUnread;
  }

  /// Tomes déjà parus et pas sur l'étagère.
  int get missingCount => volumes
      .where((v) => !v.owned && v.slot != BooksHubSlot.upcoming)
      .length;

  BooksHubVolume? volume(int number) =>
      number >= 1 && number <= volumes.length ? volumes[number - 1] : null;

  /// Premier trou, sinon le tome qui suit le dernier possédé.
  BooksHubVolume? get nextToFind {
    if (stats.ownedCount == 0 || isOneShot) return null;
    final top = highestOwned;
    for (final v in volumes) {
      if (v.number >= top) break;
      if (!v.owned && v.slot != BooksHubSlot.upcoming) return v;
    }
    for (var n = top + 1; n <= volumes.length; n++) {
      final v = volumes[n - 1];
      if (!v.owned && v.slot != BooksHubSlot.upcoming) return v;
    }
    return null;
  }

  bool get nextToFindIsGap {
    final next = nextToFind;
    return next != null && next.number < highestOwned;
  }
}

/// Étagère compacte : tomes 1..dernier possédé, puis au plus le tome suivant.
class BooksShelfStrip {
  const BooksShelfStrip({
    required this.core,
    this.next,
    this.remaining = 0,
  });

  /// Possédés + trous internes (T1 → dernier possédé).
  final List<BooksHubVolume> core;

  /// Case discrète `+ T.(N+1)` si la série continue.
  final BooksHubVolume? next;

  /// Tomes encore après le suivant.
  final int remaining;
}

BooksShelfStrip booksShelfStrip(BooksHubSeries series) {
  final last = series.highestOwned;
  if (last <= 0 || series.volumes.isEmpty) {
    return const BooksShelfStrip(core: []);
  }
  final core = [
    for (final v in series.volumes)
      if (v.number <= last) v,
  ];
  BooksHubVolume? next;
  var remaining = 0;
  if (last < series.volumes.length) {
    next = series.volume(last + 1);
    remaining = series.volumes.length - last - 1;
  }
  return BooksShelfStrip(core: core, next: next, remaining: remaining);
}

class BooksHubRecent {
  const BooksHubRecent({
    required this.item,
    required this.series,
    required this.addedAt,
    this.number,
    this.coverUrl,
  });

  final CollectionItem item;
  final BooksHubSeries series;
  final DateTime addedAt;
  final int? number;
  final String? coverUrl;
}

class BooksHubRelease {
  const BooksHubRelease({required this.series, required this.volume});

  final BooksHubSeries series;
  final BooksHubVolume volume;
}

/// Tout ce que l'accueil affiche, calculé depuis la collection chargée.
class BooksHubData {
  const BooksHubData._({
    required this.all,
    required this.shelf,
    required this.oneShots,
    required this.reading,
    required this.pile,
    required this.toFind,
    required this.recent,
    required this.upcoming,
  });

  final List<BooksHubSeries> all;

  /// Séries à plusieurs tomes dont au moins un est possédé.
  final List<BooksHubSeries> shelf;

  /// Romans et albums uniques possédés.
  final List<BooksHubSeries> oneShots;

  /// Au moins un tome lu et un tome possédé encore à lire.
  final List<BooksHubSeries> reading;

  /// Séries avec des tomes possédés non lus (pas encore entamées d'abord).
  final List<BooksHubSeries> pile;
  final List<BooksHubSeries> toFind;
  final List<BooksHubRecent> recent;
  final List<BooksHubRelease> upcoming;

  int get ownedVolumes => all.fold(0, (sum, s) => sum + s.stats.ownedCount);
  int get seriesCount => shelf.length;
  int get completeCount => shelf.where((s) => s.stats.isComplete).length;
  int get readVolumes => all.fold(0, (sum, s) => sum + s.stats.readCount);
  int get unreadCount => all.fold(0, (sum, s) => sum + s.unreadOwned);
  int get gapCount => all.fold(0, (sum, s) => sum + s.stats.holeCount);
  int get followedWithoutVolume =>
      all.where((s) => s.stats.ownedCount == 0).length;
  bool get hasOwned => shelf.isNotEmpty || oneShots.isNotEmpty;

  /// Recherche locale : titre de série ou auteur.
  List<BooksHubSeries> search(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return const [];
    return [
      for (final s in all)
        if (s.title.toLowerCase().contains(q) ||
            (s.author?.toLowerCase().contains(q) ?? false))
          s,
    ];
  }

  factory BooksHubData.fromEntries(List<CachedSeriesEntry> entries) {
    final all = <BooksHubSeries>[];
    final recent = <BooksHubRecent>[];
    final upcoming = <BooksHubRelease>[];

    for (final entry in entries) {
      final built = _buildSeries(entry);
      all.add(built);

      for (final v in built.volumes) {
        if (v.slot == BooksHubSlot.upcoming) {
          upcoming.add(BooksHubRelease(series: built, volume: v));
        }
      }

      final volumeById = {for (final v in entry.volumes) v.id: v};
      for (final item in entry.items) {
        final added = item.createdAt;
        if (item.isWishlist || item.isSold || added == null) continue;
        final volume = volumeById[item.volumeId];
        recent.add(
          BooksHubRecent(
            item: item,
            series: built,
            addedAt: added,
            number: volume == null || volume.isHorsSerie
                ? null
                : volume.volumeNumber.round(),
            coverUrl: _firstUrl([
              item.imageUrl,
              volume?.coverUrl,
              entry.series.coverUrl,
            ]),
          ),
        );
      }
    }

    int byTitle(BooksHubSeries a, BooksHubSeries b) =>
        a.title.toLowerCase().compareTo(b.title.toLowerCase());

    int byRecent(BooksHubSeries a, BooksHubSeries b) {
      final at = a.touchedAt;
      final bt = b.touchedAt;
      if (at != null && bt != null) {
        final cmp = bt.compareTo(at);
        if (cmp != 0) return cmp;
      } else if (at != null) {
        return -1;
      } else if (bt != null) {
        return 1;
      }
      return byTitle(a, b);
    }

    all.sort(byRecent);
    recent.sort((a, b) => b.addedAt.compareTo(a.addedAt));
    upcoming.sort((a, b) {
      final ad = a.volume.releaseDate;
      final bd = b.volume.releaseDate;
      if (ad == null || bd == null) return ad == null ? 1 : -1;
      return ad.compareTo(bd);
    });

    final owned = all.where((s) => s.stats.ownedCount > 0).toList();
    final shelf = owned.where((s) => !s.isOneShot).toList();
    // Les séries à trous remontent en tête d'étagère.
    final ordered = [
      ...shelf.where((s) => s.stats.holeCount > 0),
      ...shelf.where((s) => s.stats.holeCount == 0),
    ];
    final unread = all.where((s) => s.unreadOwned > 0).toList();

    return BooksHubData._(
      all: all,
      shelf: ordered,
      oneShots: owned.where((s) => s.isOneShot).toList()..sort(byTitle),
      reading: unread.where((s) => s.stats.readCount > 0).toList(),
      pile: [
        // Séries jamais commencées, puis lectures en cours.
        ...unread.where((s) => s.stats.readCount == 0 && !s.isOneShot),
        ...unread.where((s) => s.stats.readCount == 0 && s.isOneShot),
        ...unread.where((s) => s.stats.readCount > 0),
      ],
      toFind: [
        ...owned.where((s) => s.nextToFindIsGap),
        ...owned.where((s) => s.nextToFind != null && !s.nextToFindIsGap),
      ],
      recent: recent,
      upcoming: upcoming,
    );
  }

  static BooksHubSeries _buildSeries(CachedSeriesEntry entry) {
    final series = entry.series;
    final total = entry.stats.totalSlots.clamp(0, 2000);
    final active = entry.items.where((i) => !i.isSold).toList();

    final byNumber = <int, List<BookVolume>>{};
    for (final v in entry.volumes) {
      if (v.isHorsSerie) continue;
      byNumber.putIfAbsent(v.volumeNumber.round(), () => []).add(v);
    }
    final ownedIds = <String>{};
    final wishIds = <String>{};
    final readIds = <String>{};
    for (final i in active) {
      final id = i.volumeId;
      if (id == null) continue;
      (i.isWishlist ? wishIds : ownedIds).add(id);
      if (i.isRead) readIds.add(id);
    }

    final volumes = <BooksHubVolume>[];
    for (var n = 1; n <= total; n++) {
      final matches = byNumber[n] ?? const <BookVolume>[];
      final owned = matches.any((v) => ownedIds.contains(v.id));
      final upcoming = !owned && matches.any((v) => v.isUpcoming);
      final wished = series.wishlistEntireSeries ||
          matches.any((v) => wishIds.contains(v.id));
      String? cover;
      DateTime? release;
      for (final v in matches) {
        cover ??= v.coverUrl;
        release ??= v.publishedDate;
      }
      volumes.add(
        BooksHubVolume(
          number: n,
          slot: owned
              ? BooksHubSlot.owned
              : upcoming
                  ? BooksHubSlot.upcoming
                  : wished
                      ? BooksHubSlot.wishlist
                      : BooksHubSlot.missing,
          read: matches.any((v) => v.isRead || readIds.contains(v.id)),
          coverUrl: cover,
          releaseDate: release,
        ),
      );
    }

    var author = series.author;
    DateTime? touched = series.updatedAt ?? series.createdAt;
    for (final i in active) {
      final a = i.metadata?['author']?.toString().trim();
      if (author == null && a != null && a.isNotEmpty) author = a;
      final added = i.createdAt;
      if (added != null && (touched == null || added.isAfter(touched))) {
        touched = added;
      }
    }

    return BooksHubSeries(
      series: series,
      stats: entry.stats,
      title: BookSeriesNormalizer.displaySeriesName(series.name),
      author: author,
      volumes: volumes,
      touchedAt: touched,
    );
  }

  static String? _firstUrl(List<String?> urls) {
    for (final url in urls) {
      if (url != null && url.trim().isNotEmpty) return url.trim();
    }
    return null;
  }
}
