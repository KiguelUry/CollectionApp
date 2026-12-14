import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models/collection_category.dart';
import '../models/collection_item.dart';
import '../services/inventory_service.dart';
import '../utils/app_haptics.dart';
import 'bgg_network_image.dart';

/// Hub jeux de société — orbit de boîtes (même esprit que les vinyles).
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

class _BoardgameHubBodyState extends State<BoardgameHubBody>
    with SingleTickerProviderStateMixin {
  late final AnimationController _spin;
  List<CollectionItem> _owned = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _spin = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 28),
    )..repeat();
    _load();
  }

  @override
  void dispose() {
    _spin.dispose();
    super.dispose();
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

  List<String> get _covers {
    final out = <String>[];
    final seen = <String>{};
    for (final i in _owned) {
      final u = i.imageUrl?.trim() ?? '';
      if (u.isEmpty || !seen.add(u)) continue;
      out.add(u);
      if (out.length >= 5) break;
    }
    return out;
  }

  List<CollectionItem> get _favorites =>
      _owned.where((i) => i.isFavorite).take(8).toList();

  @override
  Widget build(BuildContext context) {
    final covers = _covers;
    String? coverAt(int i) => i < covers.length ? covers[i] : null;
    final screenW = MediaQuery.sizeOf(context).width;
    final narrow = screenW < 600;
    final clusterW = !narrow
        ? (screenW >= 1100 ? 500.0 : 440.0)
        : (screenW - 24).clamp(280.0, 360.0);
    final heroSize = narrow ? 150.0 : 200.0;
    final actionSize = narrow ? 68.0 : 92.0;

    final actions = [
      _BgAction(
        label: 'Wishlist',
        color: Colors.pink.shade400,
        icon: Icons.favorite_rounded,
        coverUrl: coverAt(1),
        onTap: widget.onWishlist,
      ),
      _BgAction(
        label: 'Découvrir',
        color: Colors.deepOrange.shade400,
        icon: Icons.auto_awesome,
        coverUrl: coverAt(2),
        onTap: widget.onDiscover,
      ),
      _BgAction(
        label: 'Parties',
        color: Colors.indigo.shade400,
        icon: Icons.history_edu,
        coverUrl: coverAt(3),
        onTap: widget.onPlays,
      ),
      _BgAction(
        label: 'Chercher',
        color: Colors.teal.shade400,
        icon: Icons.search_rounded,
        coverUrl: coverAt(4) ?? coverAt(1),
        onTap: widget.onSearch,
      ),
    ];

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 36),
        children: [
          Center(
            child: _BoardgameOrbit(
              width: clusterW,
              heroSize: heroSize,
              actionSize: actionSize,
              accent: widget.accent,
              spin: _spin,
              centerImageUrl: coverAt(0),
              onCollection: () {
                AppHaptics.selection();
                widget.onCollection();
              },
              actions: actions,
            ),
          ),
          const SizedBox(height: 20),
          if (_loading && _owned.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 24),
              child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
            )
          else ...[
            _Pulse(
              albums: _owned.length,
              favorites: _owned.where((i) => i.isFavorite).length,
              accent: widget.accent,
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
                        color: Theme.of(context)
                            .colorScheme
                            .surfaceContainerLow,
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
}

class _BgAction {
  final String label;
  final Color color;
  final IconData icon;
  final String? coverUrl;
  final VoidCallback onTap;

  const _BgAction({
    required this.label,
    required this.color,
    required this.icon,
    required this.onTap,
    this.coverUrl,
  });
}

class _Pulse extends StatelessWidget {
  final int albums;
  final int favorites;
  final Color accent;

  const _Pulse({
    required this.albums,
    required this.favorites,
    required this.accent,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: accent.withValues(alpha: 0.12),
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            _stat('$albums', 'Jeux', Icons.casino_rounded),
            _stat('$favorites', 'Favoris', Icons.favorite_rounded),
          ],
        ),
      ),
    );
  }

  Widget _stat(String n, String label, IconData icon) {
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

class _BoardgameOrbit extends StatelessWidget {
  final double width;
  final double heroSize;
  final double actionSize;
  final Color accent;
  final Animation<double> spin;
  final String? centerImageUrl;
  final VoidCallback onCollection;
  final List<_BgAction> actions;

  const _BoardgameOrbit({
    required this.width,
    required this.heroSize,
    required this.actionSize,
    required this.accent,
    required this.spin,
    required this.onCollection,
    required this.actions,
    this.centerImageUrl,
  });

  @override
  Widget build(BuildContext context) {
    final slotW = actionSize + 28;
    final slotH = actionSize + 28;
    final orbitR = (width * 0.34).clamp(heroSize * 0.62, width * 0.36);
    final height = math.max(
      heroSize + 36 + slotH * 0.55,
      orbitR * 2 + slotH + 12,
    );
    final cx = width / 2;
    final cy = height / 2 - 4;
    const angles = <double>[-2.55, -0.60, 0.60, 2.55];

    return SizedBox(
      width: width,
      height: height,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            left: cx - orbitR,
            top: cy - orbitR,
            child: IgnorePointer(
              child: Container(
                width: orbitR * 2,
                height: orbitR * 2,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: accent.withValues(alpha: 0.25),
                    width: 1.4,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: accent.withValues(alpha: 0.14),
                      blurRadius: 28,
                      spreadRadius: 2,
                    ),
                  ],
                ),
              ),
            ),
          ),
          for (var i = 0; i < actions.length && i < angles.length; i++)
            Positioned(
              left: cx + math.cos(angles[i]) * orbitR - slotW / 2,
              top: cy + math.sin(angles[i]) * orbitR - slotH / 2,
              width: slotW,
              child: _BoxAction(
                spin: spin,
                phase: i * 0.2,
                action: actions[i],
                size: actionSize,
              ),
            ),
          Positioned(
            left: cx - heroSize / 2,
            top: cy - heroSize / 2 - 6,
            width: heroSize,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _HeroBox(
                  accent: accent,
                  size: heroSize,
                  imageUrl: centerImageUrl,
                  onTap: onCollection,
                ),
                const SizedBox(height: 6),
                Text(
                  'Ma collection',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: width >= 400 ? 16 : 14,
                    color: accent,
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

class _HeroBox extends StatelessWidget {
  final Color accent;
  final double size;
  final String? imageUrl;
  final VoidCallback onTap;

  const _HeroBox({
    required this.accent,
    required this.size,
    required this.onTap,
    this.imageUrl,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Ink(
          width: size,
          height: size,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: accent, width: 2.5),
            boxShadow: [
              BoxShadow(
                color: accent.withValues(alpha: 0.35),
                blurRadius: 18,
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(15),
            child: imageUrl != null && imageUrl!.isNotEmpty
                ? BggNetworkImage(url: imageUrl!, fit: BoxFit.cover)
                : ColoredBox(
                    color: accent.withValues(alpha: 0.2),
                    child: Icon(
                      Icons.casino_rounded,
                      size: size * 0.35,
                      color: accent,
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}

class _BoxAction extends StatelessWidget {
  final Animation<double> spin;
  final double phase;
  final _BgAction action;
  final double size;

  const _BoxAction({
    required this.spin,
    required this.phase,
    required this.action,
    required this.size,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: spin,
      builder: (context, child) {
        final t = (spin.value + phase) % 1.0;
        final bob = math.sin(t * math.pi * 2) * 3;
        return Transform.translate(
          offset: Offset(0, bob),
          child: child,
        );
      },
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: () {
                AppHaptics.selection();
                action.onTap();
              },
              borderRadius: BorderRadius.circular(14),
              child: Ink(
                width: size,
                height: size,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: action.color, width: 2),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      if (action.coverUrl != null &&
                          action.coverUrl!.isNotEmpty)
                        BggNetworkImage(
                          url: action.coverUrl!,
                          fit: BoxFit.cover,
                        )
                      else
                        ColoredBox(
                          color: action.color.withValues(alpha: 0.2),
                        ),
                      ColoredBox(
                        color: Colors.black.withValues(alpha: 0.28),
                      ),
                      Center(
                        child: Icon(action.icon, color: Colors.white, size: 26),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            action.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              color: action.color,
            ),
          ),
        ],
      ),
    );
  }
}
