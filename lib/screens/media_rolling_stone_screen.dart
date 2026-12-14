import 'package:flutter/material.dart';

import '../models/collection_category.dart';
import '../models/collection_item.dart';
import '../services/inventory_service.dart';
import '../services/rolling_stone_catalog.dart';
import '../utils/media_catalog_clean.dart';
import '../widgets/app_app_bar.dart';

/// Classement Rolling Stone 500 (dataset local) + badge « dans ma collec ».
class MediaRollingStoneScreen extends StatefulWidget {
  const MediaRollingStoneScreen({super.key});

  @override
  State<MediaRollingStoneScreen> createState() =>
      _MediaRollingStoneScreenState();
}

class _MediaRollingStoneScreenState extends State<MediaRollingStoneScreen> {
  bool _loading = true;
  List<({int rank, String artist, String album})> _entries = const [];
  Set<int> _ownedRanks = {};
  String _query = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final all = await RollingStoneCatalog.allEntries();
      final ownedRanks = <int>{};
      try {
        final rows = await InventoryService().fetchRows(
          category: CollectionCategory.media.dbValue,
        );
        for (final row in rows) {
          final item = CollectionItem.fromJson(row);
          if (item.isWishlist || item.isSold) continue;
          final artist = cleanDiscogsArtistName(
            item.metadata?['artist']?.toString() ?? '',
          );
          final rank = await RollingStoneCatalog.rankFor(
            artist: artist,
            title: item.title,
          );
          if (rank != null) ownedRanks.add(rank);
        }
      } catch (_) {}
      if (!mounted) return;
      setState(() {
        _entries = all;
        _ownedRanks = ownedRanks;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final q = _query.trim().toLowerCase();
    final filtered = q.isEmpty
        ? _entries
        : _entries
            .where(
              (e) =>
                  e.album.toLowerCase().contains(q) ||
                  e.artist.toLowerCase().contains(q) ||
                  '${e.rank}'.contains(q),
            )
            .toList();

    return Scaffold(
      appBar: const AppAppBar(
        title: 'Top 500 Rolling Stone',
        showBackButton: true,
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                  child: Text(
                    'Classement entier (dataset local 2023). '
                    '${_ownedRanks.length} album${_ownedRanks.length > 1 ? 's' : ''} '
                    'de ta collection y figurent.',
                    style: TextStyle(
                      fontSize: 12,
                      color: scheme.onSurfaceVariant,
                      height: 1.35,
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                  child: TextField(
                    decoration: const InputDecoration(
                      prefixIcon: Icon(Icons.search_rounded),
                      hintText: 'Chercher artiste, album, rang…',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                    onChanged: (v) => setState(() => _query = v),
                  ),
                ),
                Expanded(
                  child: ListView.builder(
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 28),
                    itemCount: filtered.length,
                    itemBuilder: (context, i) {
                      final e = filtered[i];
                      final owned = _ownedRanks.contains(e.rank);
                      return ListTile(
                        dense: true,
                        leading: SizedBox(
                          width: 36,
                          child: Text(
                            '#${e.rank}',
                            style: TextStyle(
                              fontWeight: FontWeight.w900,
                              color: owned
                                  ? Colors.amber.shade700
                                  : scheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                        title: Text(
                          e.album,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: owned ? Colors.amber.shade200 : null,
                          ),
                        ),
                        subtitle: Text(
                          e.artist,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        trailing: owned
                            ? Icon(
                                Icons.check_circle_rounded,
                                color: Colors.amber.shade700,
                                size: 20,
                              )
                            : null,
                      );
                    },
                  ),
                ),
              ],
            ),
    );
  }
}
