import 'package:flutter/material.dart';

import '../models/collection_category.dart';
import '../models/collection_item.dart';
import '../screens/finger_team_pick_screen.dart';
import '../screens/loans_screen.dart';
import '../services/inventory_service.dart';
import '../utils/app_haptics.dart';
import 'boardgame_room/boardgame_room_hero.dart';

/// Hub jeux — Ludothèque Interactive + cartes d’accès + stats.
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
  List<CollectionItem> _wishlist = [];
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
      final all = rows.map(CollectionItem.fromJson).toList();
      final owned =
          all.where((i) => !i.isWishlist && !i.isSold).toList()..shuffle();
      final wish = all.where((i) => i.isWishlist && !i.isSold).toList();
      if (!mounted) return;
      setState(() {
        _owned = owned;
        _wishlist = wish;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  int get _favCount => _owned.where((i) => i.isFavorite).length;
  int get _playsSum =>
      _owned.fold<int>(0, (a, i) => a + (i.gamesPlayed ?? 0));
  int get _loanCount => _owned.where((i) => i.isOnLoan).length;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(0, 0, 0, 28),
        children: [
          if (_loading && _owned.isEmpty)
            const SizedBox(
              height: 400,
              child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
            )
          else
            BoardgameRoomHero(
              owned: _owned,
              onOpenItem: widget.onOpenOwned,
              onOpenFingerPick: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const FingerTeamPickScreen(),
                  ),
                );
              },
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: _AccessCard(
                        title: 'Ma collection',
                        subtitle: '${_owned.length} boîtes',
                        icon: Icons.casino_rounded,
                        color: widget.accent,
                        onTap: () {
                          AppHaptics.selection();
                          widget.onCollection();
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _AccessCard(
                        title: 'Wishlist',
                        subtitle: '${_wishlist.length} envies',
                        icon: Icons.favorite_rounded,
                        color: Colors.pink.shade400,
                        onTap: () {
                          AppHaptics.selection();
                          widget.onWishlist();
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: _AccessCard(
                        title: 'Découvrir',
                        subtitle: 'Tendances BGG',
                        icon: Icons.explore_rounded,
                        color: Colors.teal.shade400,
                        onTap: () {
                          AppHaptics.selection();
                          widget.onDiscover();
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _AccessCard(
                        title: 'Parties',
                        subtitle: 'Scores & podium',
                        icon: Icons.emoji_events_rounded,
                        color: Colors.amber.shade700,
                        onTap: () {
                          AppHaptics.selection();
                          widget.onPlays();
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    TextButton.icon(
                      onPressed: widget.onSearch,
                      icon: const Icon(Icons.search_rounded, size: 18),
                      label: const Text('Chercher'),
                    ),
                    if (_loanCount > 0)
                      TextButton.icon(
                        onPressed: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => const LoansScreen(),
                            ),
                          );
                        },
                        icon: const Icon(Icons.handshake_outlined, size: 18),
                        label: Text('Prêts ($_loanCount)'),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  [
                    '${_owned.length} Jeux',
                    '$_favCount Favoris',
                    '$_playsSum Parties',
                    if (_loanCount > 0) '$_loanCount Prêtés',
                  ].join(' · '),
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _AccessCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  const _AccessCard({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xFF1A1A1F),
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.fromLTRB(12, 14, 12, 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
          ),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: color),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 14,
                      ),
                    ),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: 11,
                        color: Colors.white.withValues(alpha: 0.55),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
