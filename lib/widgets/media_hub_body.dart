import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models/collection_category.dart';
import '../models/collection_item.dart';
import '../services/inventory_service.dart';
import '../services/media_catalog_service.dart';
import '../utils/app_haptics.dart';
import '../utils/media_catalog_clean.dart';
import 'bgg_network_image.dart';
import 'catalog/catalog_item_tile.dart';

/// Hub musique : disque central + actions disque + rails collection / spotlight.
class MediaHubBody extends StatefulWidget {
  final Color accent;
  final VoidCallback onCollection;
  final VoidCallback onWishlist;
  final VoidCallback onDiscover;
  final VoidCallback onSearch;
  final VoidCallback onImport;
  final void Function(CollectionItem item) onOpenOwned;
  final void Function(Map<String, String> hit) onOpenSpotlight;

  const MediaHubBody({
    super.key,
    required this.accent,
    required this.onCollection,
    required this.onWishlist,
    required this.onDiscover,
    required this.onSearch,
    required this.onImport,
    required this.onOpenOwned,
    required this.onOpenSpotlight,
  });

  @override
  State<MediaHubBody> createState() => _MediaHubBodyState();
}

class _MediaHubBodyState extends State<MediaHubBody>
    with SingleTickerProviderStateMixin {
  late final AnimationController _spin;
  List<CollectionItem> _owned = [];
  List<Map<String, String>> _spotlight = [];
  bool _loadingRails = true;

  @override
  void initState() {
    super.initState();
    _spin = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 18),
    )..repeat();
    _loadRails();
  }

  @override
  void dispose() {
    _spin.dispose();
    super.dispose();
  }

  Future<void> _loadRails() async {
    setState(() => _loadingRails = true);
    try {
      final rows = await InventoryService().fetchRows(
        category: CollectionCategory.media.dbValue,
      );
      final owned = rows
          .map(CollectionItem.fromJson)
          .where((i) => !i.isWishlist && !i.isSold)
          .toList();
      owned.shuffle();
      List<Map<String, String>> spotlight = [];
      if (MediaCatalogService.discogsEnabled) {
        spotlight = await MediaCatalogService.discover(limit: 12);
      }
      if (!mounted) return;
      setState(() {
        _owned = owned.take(16).toList();
        _spotlight = spotlight;
        _loadingRails = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loadingRails = false);
    }
  }

  String? get _coverSample {
    for (final i in _owned) {
      final u = i.imageUrl?.trim();
      if (u != null && u.isNotEmpty) return u;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final narrow = MediaQuery.sizeOf(context).width < 600;
    final sample = _coverSample;

    final actions = [
      _DiscAction(
        label: 'Wishlist',
        color: Colors.pink.shade400,
        icon: Icons.favorite_rounded,
        coverUrl: sample,
        onTap: widget.onWishlist,
      ),
      _DiscAction(
        label: 'Découvrir',
        color: Colors.red.shade600,
        icon: Icons.local_fire_department_rounded,
        coverUrl: _spotlight.isNotEmpty ? _spotlight.first['image_url'] : sample,
        onTap: widget.onDiscover,
      ),
      _DiscAction(
        label: 'Chercher',
        color: widget.accent,
        icon: Icons.qr_code_scanner_rounded,
        coverUrl: sample,
        onTap: widget.onSearch,
      ),
      _DiscAction(
        label: 'Import',
        color: Colors.blueGrey.shade600,
        icon: Icons.download_rounded,
        coverUrl: sample,
        onTap: widget.onImport,
      ),
    ];

    final screenW = MediaQuery.sizeOf(context).width;
    // GSM étroit : grille 2×2 (labels lisibles). Orbit dès ~380px utiles.
    final useOrbit = screenW >= 380;
    final clusterW = !narrow
        ? (screenW >= 1100 ? 480.0 : 420.0)
        : (screenW - 24).clamp(280.0, 340.0);
    final heroSize = narrow ? (useOrbit ? 148.0 : 160.0) : 210.0;
    final actionSize = narrow ? (useOrbit ? 68.0 : 72.0) : 96.0;

    return RefreshIndicator(
      onRefresh: _loadRails,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 28),
        children: [
          Center(
            child: useOrbit
                ? _VinylOrbitCluster(
                    width: clusterW,
                    heroSize: heroSize,
                    actionSize: actionSize,
                    accent: widget.accent,
                    spin: _spin,
                    centerImageUrl: sample,
                    onCollection: () {
                      AppHaptics.selection();
                      widget.onCollection();
                    },
                    actions: actions,
                  )
                : _VinylGridCluster(
                    heroSize: heroSize,
                    actionSize: actionSize,
                    accent: widget.accent,
                    spin: _spin,
                    centerImageUrl: sample,
                    onCollection: () {
                      AppHaptics.selection();
                      widget.onCollection();
                    },
                    actions: actions,
                  ),
          ),
          const SizedBox(height: 22),
          _SectionTitle(
            title: 'Dans ta collection',
            onSeeAll: widget.onCollection,
          ),
          const SizedBox(height: 8),
          _HubAlbumRail(
            height: _railHeight(context),
            loading: _loadingRails && _owned.isEmpty,
            emptyMessage: 'Aucun album encore — cherche ou scanne.',
            emptyColor: scheme.onSurfaceVariant,
            itemCount: _owned.length,
            itemBuilder: (context, i, tileW) {
              final item = _owned[i];
              final artist = cleanDiscogsArtistName(
                item.metadata?['artist']?.toString() ?? '',
              );
              return SizedBox(
                width: tileW,
                child: CatalogItemTile(
                  name: item.title,
                  imageUrl: item.imageUrl,
                  subtitle: artist.isEmpty ? null : artist,
                  accent: widget.accent,
                  owned: true,
                  minimalStyle: true,
                  placeholderIcon: Icons.album_outlined,
                  onTap: () => widget.onOpenOwned(item),
                ),
              );
            },
          ),
          const SizedBox(height: 20),
          _SectionTitle(
            title: 'Coup de projecteur',
            onSeeAll: widget.onDiscover,
          ),
          const SizedBox(height: 8),
          _HubAlbumRail(
            height: _railHeight(context),
            loading: _loadingRails && _spotlight.isEmpty,
            emptyMessage: MediaCatalogService.discogsEnabled
                ? 'Rien à afficher pour l’instant.'
                : 'Configure Discogs pour le projecteur.',
            emptyColor: scheme.onSurfaceVariant,
            itemCount: _spotlight.length,
            itemBuilder: (context, i, tileW) {
              final hit = _spotlight[i];
              return SizedBox(
                width: tileW,
                child: CatalogItemTile(
                  name: hit['title'] ?? '',
                  imageUrl: hit['image_url'],
                  subtitle: hit['artist'],
                  accent: Colors.red.shade600,
                  minimalStyle: true,
                  placeholderIcon: Icons.album_outlined,
                  onTap: () => widget.onOpenSpotlight(hit),
                  onQuickAdd: () => widget.onOpenSpotlight(hit),
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  /// Largeur pour ~3–5 couvertures visibles (plus grandes sur PC).
  static double _tileWidth(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    const pad = 40.0;
    const gap = 14.0;
    final visible = w >= 1400
        ? 5.0
        : w >= 1100
            ? 4.5
            : w >= 800
                ? 3.8
                : w >= 600
                    ? 3.3
                    : 2.7;
    final raw = (w - pad - gap * (visible - 1)) / visible;
    return raw.clamp(132.0, 280.0);
  }

  static double _railHeight(BuildContext context) {
    final tile = _tileWidth(context);
    return tile + 44;
  }
}

class _HubAlbumRail extends StatelessWidget {
  final double height;
  final bool loading;
  final String emptyMessage;
  final Color emptyColor;
  final int itemCount;
  final Widget Function(BuildContext context, int index, double tileW)
      itemBuilder;

  const _HubAlbumRail({
    required this.height,
    required this.loading,
    required this.emptyMessage,
    required this.emptyColor,
    required this.itemCount,
    required this.itemBuilder,
  });

  @override
  Widget build(BuildContext context) {
    final tileW = _MediaHubBodyState._tileWidth(context);
    return SizedBox(
      height: height,
      child: loading
          ? const Center(child: CircularProgressIndicator(strokeWidth: 2))
          : itemCount == 0
              ? Center(
                  child: Text(
                    emptyMessage,
                    style: TextStyle(color: emptyColor, fontSize: 13),
                  ),
                )
              : ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: itemCount,
                  separatorBuilder: (_, _) => const SizedBox(width: 14),
                  itemBuilder: (context, i) => itemBuilder(context, i, tileW),
                ),
    );
  }
}

class _DiscAction {
  final String label;
  final Color color;
  final IconData icon;
  final String? coverUrl;
  final VoidCallback onTap;

  const _DiscAction({
    required this.label,
    required this.color,
    required this.icon,
    required this.onTap,
    this.coverUrl,
  });
}

class _SectionTitle extends StatelessWidget {
  final String title;
  final VoidCallback onSeeAll;

  const _SectionTitle({required this.title, required this.onSeeAll});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Text(
          title,
          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
        ),
        const Spacer(),
        TextButton(
          onPressed: onSeeAll,
          child: const Text('Tout voir'),
        ),
      ],
    );
  }
}

/// Disque central + 4 actions en rondade (plus grands, plus serrés).
class _VinylOrbitCluster extends StatelessWidget {
  final double width;
  final double heroSize;
  final double actionSize;
  final Color accent;
  final Animation<double> spin;
  final String? centerImageUrl;
  final VoidCallback onCollection;
  final List<_DiscAction> actions;

  const _VinylOrbitCluster({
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
    // Slot action = disque + label (évite textes croqués).
    final slotW = actionSize + 28;
    final slotH = actionSize + 26;
    final orbitR = (width * 0.34).clamp(heroSize * 0.62, width * 0.36);
    final height = math.max(
      heroSize + 36 + slotH * 0.55,
      orbitR * 2 + slotH + 12,
    );
    final cx = width / 2;
    final cy = height / 2 - 4;

    // NW / NE / SE / SW — un peu plus haut pour libérer « Ma collection ».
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
                    color: accent.withValues(alpha: 0.14),
                    width: 1.2,
                  ),
                ),
              ),
            ),
          ),
          for (var i = 0; i < actions.length && i < angles.length; i++)
            Positioned(
              left: cx + math.cos(angles[i]) * orbitR - slotW / 2,
              top: cy + math.sin(angles[i]) * orbitR - slotH / 2,
              width: slotW,
              child: _SpinningActionDisc(
                spin: spin,
                label: actions[i].label,
                color: actions[i].color,
                icon: actions[i].icon,
                coverUrl: actions[i].coverUrl,
                size: actionSize,
                onTap: () {
                  AppHaptics.selection();
                  actions[i].onTap();
                },
              ),
            ),
          Positioned(
            left: cx - heroSize / 2,
            top: cy - heroSize / 2 - 6,
            width: heroSize,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _VinylHero(
                  accent: accent,
                  spin: spin,
                  size: heroSize,
                  centerImageUrl: centerImageUrl,
                  onTap: onCollection,
                ),
                const SizedBox(height: 6),
                Text(
                  'Ma collection',
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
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

/// Fallback GSM très étroit : hero + grille 2×2 (labels complets).
class _VinylGridCluster extends StatelessWidget {
  final double heroSize;
  final double actionSize;
  final Color accent;
  final Animation<double> spin;
  final String? centerImageUrl;
  final VoidCallback onCollection;
  final List<_DiscAction> actions;

  const _VinylGridCluster({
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
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _VinylHero(
          accent: accent,
          spin: spin,
          size: heroSize,
          centerImageUrl: centerImageUrl,
          onTap: onCollection,
        ),
        const SizedBox(height: 8),
        Text(
          'Ma collection',
          style: TextStyle(
            fontWeight: FontWeight.w800,
            fontSize: 15,
            color: accent,
          ),
        ),
        const SizedBox(height: 14),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 18,
          runSpacing: 12,
          children: [
            for (final a in actions)
              _SpinningActionDisc(
                spin: spin,
                label: a.label,
                color: a.color,
                icon: a.icon,
                coverUrl: a.coverUrl,
                size: actionSize,
                onTap: () {
                  AppHaptics.selection();
                  a.onTap();
                },
              ),
          ],
        ),
      ],
    );
  }
}

class _VinylHero extends StatelessWidget {
  final Color accent;
  final Animation<double> spin;
  final double size;
  final String? centerImageUrl;
  final VoidCallback onTap;

  const _VinylHero({
    required this.accent,
    required this.spin,
    required this.size,
    required this.onTap,
    this.centerImageUrl,
  });

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onTap,
        child: SizedBox(
          width: size,
          height: size,
          child: AnimatedBuilder(
            animation: spin,
            builder: (context, child) => Transform.rotate(
              angle: spin.value * 2 * math.pi,
              child: child,
            ),
            child: CustomPaint(
              painter: _VinylPainter(accent: accent),
              child: Center(
                child: ClipOval(
                  child: SizedBox(
                    width: size * 0.32,
                    height: size * 0.32,
                    child: centerImageUrl != null
                        ? BggNetworkImage(
                            url: centerImageUrl!,
                            width: size * 0.32,
                            height: size * 0.32,
                            fit: BoxFit.cover,
                          )
                        : ColoredBox(
                            color: accent,
                            child: const Icon(
                              Icons.library_music_rounded,
                              color: Colors.white,
                              size: 28,
                            ),
                          ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SpinningActionDisc extends StatelessWidget {
  final Animation<double> spin;
  final String label;
  final Color color;
  final IconData icon;
  final String? coverUrl;
  final double size;
  final VoidCallback onTap;

  const _SpinningActionDisc({
    required this.spin,
    required this.label,
    required this.color,
    required this.icon,
    required this.onTap,
    required this.size,
    this.coverUrl,
  });

  @override
  Widget build(BuildContext context) {
    final labelSize = size >= 90 ? 13.0 : 11.0;
    final iconSize = size * 0.22;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: size,
              height: size,
              child: AnimatedBuilder(
                animation: spin,
                builder: (context, child) => Transform.rotate(
                  angle: spin.value * 2 * math.pi,
                  child: child,
                ),
                child: CustomPaint(
                  painter: _VinylPainter(accent: color),
                  child: Center(
                    child: ClipOval(
                      child: SizedBox(
                        width: size * 0.38,
                        height: size * 0.38,
                        child: coverUrl != null && coverUrl!.isNotEmpty
                            ? BggNetworkImage(
                                url: coverUrl!,
                                width: size * 0.38,
                                height: size * 0.38,
                                fit: BoxFit.cover,
                              )
                            : ColoredBox(
                                color: color,
                                child: Icon(
                                  icon,
                                  color: Colors.white,
                                  size: iconSize,
                                ),
                              ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              label,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: labelSize,
                fontWeight: FontWeight.w800,
                color: color,
                height: 1.1,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _VinylPainter extends CustomPainter {
  final Color accent;

  _VinylPainter({required this.accent});

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2);
    final r = size.width / 2;
    final disc = Paint()
      ..shader = RadialGradient(
        colors: const [Color(0xFF2A2A2A), Color(0xFF111111), Color(0xFF1C1C1C)],
        stops: const [0.15, 0.55, 1],
      ).createShader(Rect.fromCircle(center: c, radius: r));
    canvas.drawCircle(c, r, disc);
    final groove = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = Colors.white.withValues(alpha: 0.06);
    for (var i = 3; i < 14; i++) {
      canvas.drawCircle(c, r * (i / 16), groove);
    }
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5
      ..color = accent.withValues(alpha: 0.65);
    canvas.drawCircle(c, r - 1.5, ring);
  }

  @override
  bool shouldRepaint(covariant _VinylPainter oldDelegate) =>
      oldDelegate.accent != accent;
}
