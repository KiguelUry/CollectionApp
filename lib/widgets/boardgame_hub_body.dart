import 'package:flutter/material.dart';

import '../models/collection_category.dart';
import '../models/collection_item.dart';
import '../services/inventory_service.dart';
import '../utils/app_haptics.dart';
import 'bgg_network_image.dart';
import 'hub_hands_random_player.dart';

/// Hub jeux — hero mains illustrées (clips IA aléatoires) + actions.
class BoardgameHubBody extends StatefulWidget {
  final Color accent;
  final VoidCallback onCollection;
  final VoidCallback onWishlist;
  final VoidCallback onDiscover;
  final VoidCallback onSearch;
  final VoidCallback onPlays;
  final void Function(CollectionItem item) onOpenOwned;

  const BoardgameHubBody({
    super.key,
    required this.accent,
    required this.onCollection,
    required this.onWishlist,
    required this.onDiscover,
    required this.onSearch,
    required this.onPlays,
    required this.onOpenOwned,
  });

  @override
  State<BoardgameHubBody> createState() => _BoardgameHubBodyState();
}

class _BoardgameHubBodyState extends State<BoardgameHubBody> {
  List<CollectionItem> _owned = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final rows = await InventoryService().fetchRows(
        category: CollectionCategory.boardgame.dbValue,
      );
      final owned = rows
          .map(CollectionItem.fromJson)
          .where((i) => !i.isWishlist && !i.isSold)
          .toList();
      owned.shuffle();
      if (!mounted) return;
      setState(() {
        _owned = owned;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  List<CollectionItem> get _favorites =>
      _owned.where((i) => i.isFavorite).take(8).toList();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 36),
        children: [
          const HubHandsRandomPlayer(),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.center,
            children: [
              _ActionChip(
                label: 'Ma collection',
                icon: Icons.casino_rounded,
                color: widget.accent,
                onTap: () {
                  AppHaptics.selection();
                  widget.onCollection();
                },
              ),
              _ActionChip(
                label: 'Wishlist',
                icon: Icons.favorite_rounded,
                color: Colors.pink.shade400,
                onTap: () {
                  AppHaptics.selection();
                  widget.onWishlist();
                },
              ),
              _ActionChip(
                label: 'Découvrir',
                icon: Icons.auto_awesome,
                color: Colors.deepOrange.shade400,
                onTap: () {
                  AppHaptics.selection();
                  widget.onDiscover();
                },
              ),
              _ActionChip(
                label: 'Chercher',
                icon: Icons.search_rounded,
                color: Colors.teal.shade400,
                onTap: () {
                  AppHaptics.selection();
                  widget.onSearch();
                },
              ),
              _ActionChip(
                label: 'Parties',
                icon: Icons.history_edu,
                color: Colors.indigo.shade400,
                onTap: () {
                  AppHaptics.selection();
                  widget.onPlays();
                },
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (_loading && _owned.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 24),
              child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
            )
          else ...[
            Material(
              color: widget.accent.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(14),
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                child: Row(
                  children: [
                    _stat(
                      '${_owned.length}',
                      'Jeux',
                      Icons.casino_rounded,
                      widget.accent,
                    ),
                    _stat(
                      '${_owned.where((i) => i.isFavorite).length}',
                      'Favoris',
                      Icons.favorite_rounded,
                      widget.accent,
                    ),
                  ],
                ),
              ),
            ),
            if (_favorites.isNotEmpty) ...[
              const SizedBox(height: 16),
              Row(
                children: [
                  const Text(
                    'Favoris',
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                  ),
                  const Spacer(),
                  TextButton(
                    onPressed: widget.onCollection,
                    child: const Text('Tout voir'),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              SizedBox(
                height: 132,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: _favorites.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 10),
                  itemBuilder: (context, i) {
                    final item = _favorites[i];
                    return SizedBox(
                      width: 100,
                      child: Material(
                        color: scheme.surfaceContainerLow,
                        borderRadius: BorderRadius.circular(12),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          onTap: () => widget.onOpenOwned(item),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Expanded(
                                child: item.imageUrl != null &&
                                        item.imageUrl!.isNotEmpty
                                    ? BggNetworkImage(
                                        url: item.imageUrl!,
                                        fit: BoxFit.cover,
                                      )
                                    : ColoredBox(
                                        color: widget.accent
                                            .withValues(alpha: 0.15),
                                        child: Icon(
                                          Icons.casino_rounded,
                                          color: widget.accent,
                                        ),
                                      ),
                              ),
                              Padding(
                                padding: const EdgeInsets.all(6),
                                child: Text(
                                  item.title,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }

  Widget _stat(String n, String label, IconData icon, Color accent) {
    return Expanded(
      child: Row(
        children: [
          Icon(icon, size: 18, color: accent),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(n, style: const TextStyle(fontWeight: FontWeight.w900)),
              Text(label, style: const TextStyle(fontSize: 11)),
            ],
          ),
        ],
      ),
    );
  }
}

class _ActionChip extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  const _ActionChip({
    required this.label,
    required this.icon,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: color.withValues(alpha: 0.16),
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 18, color: color),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 13,
                  color: color,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
