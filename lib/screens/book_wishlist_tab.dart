import 'dart:async';

import 'package:flutter/material.dart';

import '../constants/book_accent.dart';
import '../models/book_series.dart';
import '../models/book_volume.dart';
import '../models/collection_category.dart';
import '../models/collection_item.dart';
import '../services/book_series_service.dart';
import '../services/collection_refresh.dart';
import '../services/image_resume_service.dart';
import '../services/friend_loan_lookup.dart';
import '../utils/book_friend_ownership.dart';
import '../utils/book_series_normalizer.dart';
import '../utils/book_collection_visibility.dart';
import '../utils/collection_grid_layout.dart';
import '../utils/friend_catalog_match.dart';
import '../widgets/book_friends_who_have.dart';
import '../widgets/book_series_tile.dart';
import '../widgets/book_series_unfollow_button.dart';
import '../widgets/collection_cover_image.dart';
import '../widgets/wishlist_suggestions_banner.dart';
import 'book_series_detail_screen.dart';

/// Wishlist livres : séries entières + électrons libres (tomes précis).
class BookWishlistTab extends StatefulWidget {
  const BookWishlistTab({super.key});

  @override
  State<BookWishlistTab> createState() => _BookWishlistTabState();
}

class _BookWishlistTabState extends State<BookWishlistTab> {
  final _service = BookSeriesService();
  bool _loading = true;
  List<_WishSeries> _series = [];
  List<_WishSeries> _discover = [];
  List<_FreeElectron> _electrons = [];
  List<FriendCatalogHit> _friendCatalog = [];

  @override
  void initState() {
    super.initState();
    CollectionRefresh.instance.addListener(_onCollectionRefresh);
    _load();
  }

  @override
  void dispose() {
    CollectionRefresh.instance.removeListener(_onCollectionRefresh);
    super.dispose();
  }

  void _onCollectionRefresh() {
    if (mounted) _load();
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() => _loading = true);
    try {
      final bundle = await _service.fetchCollectionBundle();
      final seriesOut = <_WishSeries>[];
      final discover = <_WishSeries>[];
      final electrons = <_FreeElectron>[];
      for (final series in bundle.series) {
        final volumes = bundle.volumesBySeries[series.id] ?? const [];
        final items = bundle.itemsBySeries[series.id] ?? const [];
        final stats = _service.computeStats(
          series: series,
          volumes: volumes,
          items: items,
        );
        final wishItems =
            items.where((i) => i.isWishlist && !i.isSold).toList();
        final ownedCount = items
            .where((i) => !i.isWishlist && !i.isSold)
            .length;
        if (wishItems.isEmpty &&
            !series.wishlistEntireSeries &&
            !bookSeriesIsDiscoverOnly(ownedCount: ownedCount)) {
          continue;
        }

        if (series.wishlistEntireSeries ||
            (ownedCount == 0 && wishItems.isNotEmpty)) {
          seriesOut.add(_WishSeries(series: series, stats: stats));
        } else if (bookSeriesIsDiscoverOnly(ownedCount: ownedCount)) {
          discover.add(_WishSeries(series: series, stats: stats));
        }

        if (ownedCount > 0) {
          for (final item in wishItems) {
            BookVolume? vol;
            for (final v in volumes) {
              if (v.id == item.volumeId) {
                vol = v;
                break;
              }
            }
            if (vol == null) continue;
            electrons.add(
              _FreeElectron(series: series, volume: vol, item: item),
            );
          }
        }
      }
      if (!mounted) return;
      setState(() {
        _series = seriesOut;
        _discover = discover;
        _electrons = electrons;
        _loading = false;
      });
      unawaited(_loadFriends());
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _loadFriends() async {
    try {
      final catalog = await FriendLoanLookup().visibleCatalog();
      if (!mounted) return;
      setState(() => _friendCatalog = catalog);
    } catch (_) {
      if (!mounted) return;
      setState(() => _friendCatalog = []);
    }
  }

  List<BookFriendOwnerHit> _friendsForSeries(String seriesName) {
    return matchFriendsWhoOwnBook(
      seriesName: seriesName,
      catalog: _friendCatalog,
    );
  }

  List<BookFriendOwnerHit> _friendsForVolume(_FreeElectron e) {
    return matchFriendsWhoOwnBook(
      seriesName: e.series.name,
      catalog: _friendCatalog,
      volumeItem: e.item,
      volumeNumber: e.volume.volumeNumber.round(),
    );
  }

  Future<void> _openFriendHits(List<BookFriendOwnerHit> hits) async {
    if (hits.isEmpty || !mounted) return;
    await showBookFriendsSheet(context, hits);
  }

  Future<void> _unfollowSeries(_WishSeries entry) async {
    if (entry.stats.ownedCount > 0) return;
    final ok = await confirmRemoveSeriesFromWishlist(
      context,
      seriesName: BookSeriesNormalizer.displaySeriesName(entry.series.name),
    );
    if (!ok || !mounted) return;
    try {
      await _service.deleteSeriesAndOwnedVolumes(entry.series.id);
      if (mounted) await _load();
    } catch (e) {
      debugPrint('Retrait wishlist: $e');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Impossible de retirer la série : $e')),
      );
    }
  }

  Future<void> _buyElectron(_FreeElectron e) async {
    final slot = BookVolumeSlot(
      volume: e.volume,
      item: e.item,
      status: BookVolumeStatus.wishlist,
    );
    try {
      await _service.toggleVolumeOwned(
        series: e.series,
        slot: slot,
        owned: true,
      );
    } catch (err) {
      debugPrint('Achat électron: $err');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Impossible de marquer le tome acheté : $err')),
      );
      return;
    }
    if (!mounted) return;
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    final empty = _series.isEmpty && _discover.isEmpty && _electrons.isEmpty;
    return RefreshIndicator(
      onRefresh: () async {
        await ImageResumeService.instance.retryFailedCovers();
        await _load();
      },
      color: BookAccent.primary,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 80),
        children: [
          const WishlistSuggestionsBanner(category: CollectionCategory.book),
          if (empty)
            const Padding(
              padding: EdgeInsets.fromLTRB(8, 24, 8, 8),
              child: Center(
                child: Text(
                  'Wishlist vide — ajoute une série, un tome, ou une suggestion.',
                  textAlign: TextAlign.center,
                ),
              ),
            ),
          if (_series.isNotEmpty) ...[
            const Text(
              'Séries en wishlist',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
            ),
            const SizedBox(height: 8),
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: _series.length,
              gridDelegate: CollectionGridLayout.bookSeriesDelegateFor(context),
              itemBuilder: (ctx, i) {
                final e = _series[i];
                final friends = _friendsForSeries(e.series.name);
                final badge = bookFriendCardBadgeLabel(friends);
                return BookSeriesTile(
                  series: e.series,
                  stats: e.stats,
                  wishlistMode: true,
                  friendBadgeLabel: badge,
                  friendAvatarUrl: friends.isEmpty
                      ? null
                      : friends.first.hit.friend.avatarUrl,
                  friendAccentColor: friends.isEmpty
                      ? null
                      : friends.first.hit.friend.accentColor,
                  onFriendBadgeTap:
                      friends.isEmpty ? null : () => _openFriendHits(friends),
                  onTap: () async {
                    await Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) =>
                            BookSeriesDetailScreen(seriesId: e.series.id),
                      ),
                    );
                    if (mounted) _load();
                  },
                  onLongPress: () => _unfollowSeries(e),
                );
              },
            ),
          ],
          if (_discover.isNotEmpty) ...[
            const SizedBox(height: 20),
            const Text(
              'Suivies · à découvrir',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
            ),
            const SizedBox(height: 4),
            Text(
              'Séries à 0 tome possédé.',
              style: TextStyle(color: Colors.grey.shade500, fontSize: 12),
            ),
            const SizedBox(height: 8),
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: _discover.length,
              gridDelegate: CollectionGridLayout.bookSeriesDelegateFor(context),
              itemBuilder: (ctx, i) {
                final e = _discover[i];
                final friends = _friendsForSeries(e.series.name);
                final badge = bookFriendCardBadgeLabel(friends);
                return BookSeriesTile(
                  series: e.series,
                  stats: e.stats,
                  wishlistMode: true,
                  friendBadgeLabel: badge,
                  friendAvatarUrl: friends.isEmpty
                      ? null
                      : friends.first.hit.friend.avatarUrl,
                  friendAccentColor: friends.isEmpty
                      ? null
                      : friends.first.hit.friend.accentColor,
                  onFriendBadgeTap:
                      friends.isEmpty ? null : () => _openFriendHits(friends),
                  onTap: () async {
                    await Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) =>
                            BookSeriesDetailScreen(seriesId: e.series.id),
                      ),
                    );
                    if (mounted) _load();
                  },
                  onLongPress: () => _unfollowSeries(e),
                );
              },
            ),
          ],
          if (_electrons.isNotEmpty) ...[
            const SizedBox(height: 20),
            const Text(
              'Électrons libres',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
            ),
            const SizedBox(height: 4),
            Text(
              'Tomes précis à acheter dans des séries déjà commencées',
              style: TextStyle(color: Colors.grey.shade500, fontSize: 12),
            ),
            const SizedBox(height: 8),
            for (final e in _electrons) ...[
              Card(
                child: ListTile(
                  leading: SizedBox(
                    width: 40,
                    height: 58,
                    child: e.volume.coverUrl != null
                        ? CollectionCoverImage(
                            url: e.volume.coverUrl!,
                            bookCover: true,
                            fit: BoxFit.cover,
                          )
                        : const ColoredBox(color: Color(0xFFA855F7)),
                  ),
                  title: Text(
                    '${BookSeriesNormalizer.displaySeriesName(e.series.name)} — Tome ${e.volume.displayNumber}',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Text(
                    bookFriendCardBadgeLabel(_friendsForVolume(e)) == null
                        ? '♡ Wishlist'
                        : '♡ Wishlist · ${bookFriendCardBadgeLabel(_friendsForVolume(e))}',
                  ),
                  trailing: FilledButton(
                    onPressed: () => _buyElectron(e),
                    style: FilledButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      backgroundColor: const Color(0xFF10B981),
                    ),
                    child: const Text('✓ Acheté'),
                  ),
                  onTap: () async {
                    await Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) =>
                            BookSeriesDetailScreen(seriesId: e.series.id),
                      ),
                    );
                    if (mounted) _load();
                  },
                  onLongPress: () => _openFriendHits(_friendsForVolume(e)),
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }
}

class _WishSeries {
  final BookSeries series;
  final BookSeriesStats stats;
  const _WishSeries({required this.series, required this.stats});
}

class _FreeElectron {
  final BookSeries series;
  final BookVolume volume;
  final CollectionItem item;
  const _FreeElectron({
    required this.series,
    required this.volume,
    required this.item,
  });
}
