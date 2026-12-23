import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models/category_metadata.dart';
import '../models/collection_category.dart';
import '../models/collection_item.dart';
import '../services/collection_refresh.dart';
import '../services/inventory_service.dart';
import '../services/media_catalog_service.dart';
import '../services/media_journal_service.dart';
import '../services/vinyl_wall_service.dart';
import '../utils/app_haptics.dart';
import '../utils/collection_item_scope.dart';
import '../utils/media_catalog_clean.dart';
import '../utils/media_listen.dart';
import 'bgg_network_image.dart';
import 'vinyl_wall/vinyl_wall_home.dart';

/// Hub musique : orbit extravagant + blocs qui remplissent (pas de rails PC).
class MediaHubBody extends StatefulWidget {
  final Color accent;
  final VoidCallback onCollection;
  final VoidCallback onWishlist;
  final VoidCallback onDiscover;
  final VoidCallback onSearch;
  final VoidCallback onImport;
  final VoidCallback onJournal;
  final VoidCallback onLists;
  final VoidCallback onListenQueue;
  final void Function(CollectionItem item) onOpenOwned;
  final void Function(Map<String, String> hit) onOpenSpotlight;
  final void Function(String artist)? onOpenArtist;
  final double? maxContentWidth;

  const MediaHubBody({
    super.key,
    required this.accent,
    required this.onCollection,
    required this.onWishlist,
    required this.onDiscover,
    required this.onSearch,
    required this.onImport,
    required this.onJournal,
    required this.onLists,
    required this.onListenQueue,
    required this.onOpenOwned,
    required this.onOpenSpotlight,
    this.onOpenArtist,
    this.maxContentWidth,
  });

  @override
  State<MediaHubBody> createState() => _MediaHubBodyState();
}

class _MediaHubBodyState extends State<MediaHubBody>
    with TickerProviderStateMixin {
  late final AnimationController _spinSlow;
  late final AnimationController _spinFast;
  List<CollectionItem> _owned = [];
  List<Map<String, String>> _spotlight = [];
  List<MediaJournalEntry> _journalTeaser = const [];
  bool _loading = true;

  /// Inventaire du mur : reste `null` tant qu'aucune lecture n'a réussi.
  VinylWallSnapshot? _wall;

  @override
  void initState() {
    super.initState();
    CollectionRefresh.instance.addListener(_reloadWall);
    _spinSlow = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 22),
    )..repeat();
    _spinFast = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 14),
    )..repeat();
    _load();
  }

  @override
  void dispose() {
    CollectionRefresh.instance.removeListener(_reloadWall);
    _spinSlow.dispose();
    _spinFast.dispose();
    super.dispose();
  }

  /// Après un ajout ou une suppression : met le mur à jour sans remélanger
  /// les disques de la page.
  Future<void> _reloadWall() async {
    try {
      final userId = CollectionItemScope.currentUserId;
      final rows = await InventoryService().fetchRows(
        category: CollectionCategory.media.dbValue,
      );
      if (!mounted) return;
      setState(() => _wall = VinylWallSnapshot.fromRows(rows, userId));
    } catch (_) {}
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      // 1) Inventory d’abord → orbit + favoris tout de suite.
      final userId = CollectionItemScope.currentUserId;
      final rows = await InventoryService().fetchRows(
        category: CollectionCategory.media.dbValue,
      );
      final owned = rows
          .map(CollectionItem.fromJson)
          .where((i) => !i.isWishlist && !i.isSold)
          .toList();
      owned.shuffle();
      if (!mounted) return;
      setState(() {
        _owned = owned;
        _wall = VinylWallSnapshot.fromRows(rows, userId);
        _loading = false;
      });

      // 2) Discogs + teaser journal en parallèle (ne bloque plus le 1er paint).
      final futures = <Future<void>>[
        () async {
          if (!MediaCatalogService.discogsEnabled) return;
          try {
            final spotlight =
                await MediaCatalogService.discover(limit: 12);
            if (!mounted) return;
            setState(() => _spotlight = spotlight);
          } catch (_) {}
        }(),
        () async {
          try {
            final teaser =
                await MediaJournalService.instance.loadHubTeaser(max: 3);
            if (!mounted) return;
            setState(() => _journalTeaser = teaser);
          } catch (_) {}
        }(),
      ];
      await Future.wait(futures);
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// Jusqu’à 5 URLs distinctes (hero + 4 satellites).
  List<String> get _distinctCovers {
    final out = <String>[];
    final seen = <String>{};
    void add(String? u) {
      final t = u?.trim() ?? '';
      if (t.isEmpty || !seen.add(t)) return;
      out.add(t);
    }

    for (final i in _owned) {
      add(i.imageUrl);
      if (out.length >= 5) return out;
    }
    for (final h in _spotlight) {
      add(h['image_url']);
      if (out.length >= 5) return out;
    }
    return out;
  }

  bool get _preferCd {
    var cd = 0;
    var vinyl = 0;
    for (final i in _owned) {
      final f = MediaFormat.fromDbValue(i.metadata?['format']?.toString());
      if (f == MediaFormat.cd) {
        cd++;
      } else if (f == MediaFormat.vinyl) {
        vinyl++;
      }
    }
    return cd > vinyl;
  }

  _HubPulse get _pulse {
    var vinyl = 0, cd = 0, cassette = 0, favs = 0, listens = 0;
    for (final i in _owned) {
      switch (MediaFormat.fromDbValue(i.metadata?['format']?.toString())) {
        case MediaFormat.vinyl:
          vinyl++;
        case MediaFormat.cd:
          cd++;
        case MediaFormat.cassette:
          cassette++;
      }
      if (i.isFavorite) favs++;
      listens += mediaListenCount(i.metadata);
    }
    return _HubPulse(
      albums: _owned.length,
      vinyl: vinyl,
      cd: cd,
      cassette: cassette,
      favorites: favs,
      listens: listens,
    );
  }

  CollectionItem? get _featured {
    if (_owned.isEmpty) return null;
    final withArt = _owned
        .where(
          (i) =>
              (i.metadata?['artist']?.toString().trim().isNotEmpty ?? false) &&
              (i.imageUrl?.trim().isNotEmpty ?? false),
        )
        .toList();
    if (withArt.isNotEmpty) return withArt.first;
    return _owned.first;
  }

  List<CollectionItem> get _recentListens {
    final scored = <CollectionItem>[];
    for (final i in _owned) {
      if (mediaListenCount(i.metadata) > 0) scored.add(i);
    }
    scored.sort((a, b) {
      final la = a.metadata?['last_listened']?.toString() ?? '';
      final lb = b.metadata?['last_listened']?.toString() ?? '';
      return lb.compareTo(la);
    });
    return scored.take(4).toList();
  }

  List<CollectionItem> get _favorites {
    return _owned.where((i) => i.isFavorite).take(6).toList();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final narrow = MediaQuery.sizeOf(context).width < 600;
    final covers = _distinctCovers;
    final useCd = _preferCd;
    final pulse = _pulse;
    final featured = _featured;

    // Hero = covers[0] ; satellites = covers distinctes (jamais le même que le centre).
    String? coverAt(int i) => i < covers.length ? covers[i] : null;
    final spotlightCover = _spotlight
        .map((h) => h['image_url']?.trim())
        .whereType<String>()
        .where((u) => u.isNotEmpty && u != coverAt(0))
        .cast<String?>()
        .followedBy([null])
        .first;

    final actions = [
      _DiscAction(
        label: 'Wishlist',
        color: Colors.pink.shade400,
        icon: Icons.favorite_rounded,
        coverUrl: coverAt(1),
        onTap: widget.onWishlist,
      ),
      _DiscAction(
        label: 'Découvrir',
        color: Colors.red.shade600,
        icon: Icons.local_fire_department_rounded,
        coverUrl: coverAt(2) ?? spotlightCover,
        onTap: widget.onDiscover,
      ),
      _DiscAction(
        label: 'Chercher',
        color: widget.accent,
        icon: Icons.qr_code_scanner_rounded,
        coverUrl: coverAt(3),
        onTap: widget.onSearch,
      ),
      _DiscAction(
        label: 'Import',
        color: Colors.blueGrey.shade600,
        icon: Icons.download_rounded,
        // Pas coverAt(0) (= hero) — sinon même vinyle que « Ma collection ».
        coverUrl: coverAt(4) ?? coverAt(1) ?? spotlightCover,
        onTap: widget.onImport,
      ),
    ];

    final screenW = MediaQuery.sizeOf(context).width;
    final useOrbit = screenW >= 380;
    final desktopHub = screenW >= 900;
    final clusterW = !narrow
        ? (desktopHub ? 460.0 : (screenW >= 1100 ? 500.0 : 440.0))
        : (screenW - 24).clamp(280.0, 360.0);
    final heroSize = narrow
        ? (useOrbit ? 156.0 : 168.0)
        : (desktopHub ? 188.0 : 220.0);
    final actionSize = narrow
        ? (useOrbit ? 72.0 : 76.0)
        : (desktopHub ? 86.0 : 100.0);
    final sectionGap = desktopHub ? 10.0 : 16.0;

    return RefreshIndicator(
      onRefresh: _load,
      child: VinylWallHome(
        data: _wall,
        onOpenItem: widget.onOpenOwned,
        padding: EdgeInsets.fromLTRB(12, desktopHub ? 4 : 12, 12, desktopHub ? 16 : 36),
        maxContentWidth: widget.maxContentWidth ?? 1200,
        header: Center(
            child: useOrbit
                ? _VinylOrbitCluster(
                    width: clusterW,
                    heroSize: heroSize,
                    actionSize: actionSize,
                    accent: widget.accent,
                    spinHero: _spinSlow,
                    spinActions: _spinFast,
                    centerImageUrl: coverAt(0),
                    isCd: useCd,
                    onCollection: () {
                      AppHaptics.selection();
                      widget.onCollection();
                    },
                    actions: actions,
                    compact: desktopHub,
                  )
                : _VinylGridCluster(
                    heroSize: heroSize,
                    actionSize: actionSize,
                    accent: widget.accent,
                    spinHero: _spinSlow,
                    spinActions: _spinFast,
                    centerImageUrl: coverAt(0),
                    isCd: useCd,
                    onCollection: () {
                      AppHaptics.selection();
                      widget.onCollection();
                    },
                    actions: actions,
                  ),
        ),
        children: [
          SizedBox(height: desktopHub ? 8 : 20),
          if (_loading && _owned.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 24),
              child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
            )
          else ...[
            _PulseStrip(pulse: pulse, accent: widget.accent),
            SizedBox(height: sectionGap),
            if (featured != null) ...[
              _FeaturedArtistCard(
                item: featured,
                accent: widget.accent,
                onOpenAlbum: () => widget.onOpenOwned(featured),
                onOpenArtist: () {
                  final a = cleanDiscogsArtistName(
                    featured.metadata?['artist']?.toString() ?? '',
                  );
                  if (a.isNotEmpty && widget.onOpenArtist != null) {
                    widget.onOpenArtist!(a);
                  } else {
                    widget.onOpenOwned(featured);
                  }
                },
              ),
              SizedBox(height: sectionGap),
            ],
            _JournalTeaserBlock(
              accent: widget.accent,
              entries: _journalTeaser,
              onOpen: widget.onJournal,
            ),
            SizedBox(height: sectionGap),
            if (_favorites.isNotEmpty) ...[
              _MiniAlbumGrid(
                title: 'Favoris',
                accent: Colors.pink.shade400,
                items: _favorites,
                onOpen: widget.onOpenOwned,
                onSeeAll: widget.onCollection,
              ),
              SizedBox(height: sectionGap),
            ],
            if (_recentListens.isNotEmpty) ...[
              _MiniAlbumGrid(
                title: 'Écoutés récemment',
                accent: widget.accent,
                items: _recentListens,
                onOpen: widget.onOpenOwned,
                onSeeAll: widget.onCollection,
              ),
              SizedBox(height: sectionGap),
            ],
            _ShortcutRow(
              accent: widget.accent,
              scheme: scheme,
              onLists: widget.onLists,
              onJournal: widget.onJournal,
              onListenQueue: widget.onListenQueue,
            ),
          ],
        ],
      ),
    );
  }
}

class _HubPulse {
  final int albums;
  final int vinyl;
  final int cd;
  final int cassette;
  final int favorites;
  final int listens;

  const _HubPulse({
    required this.albums,
    required this.vinyl,
    required this.cd,
    required this.cassette,
    required this.favorites,
    required this.listens,
  });
}

class _PulseStrip extends StatelessWidget {
  final _HubPulse pulse;
  final Color accent;

  const _PulseStrip({required this.pulse, required this.accent});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final cells = <(String, String, IconData)>[
      ('${pulse.albums}', 'Albums', Icons.library_music_rounded),
      if (pulse.vinyl > 0) ('${pulse.vinyl}', 'Vinyles', Icons.album),
      if (pulse.cd > 0) ('${pulse.cd}', 'CD', Icons.album_outlined),
      if (pulse.cassette > 0)
        ('${pulse.cassette}', 'K7', Icons.surround_sound_outlined),
      ('${pulse.favorites}', 'Favoris', Icons.favorite_rounded),
      if (pulse.listens > 0)
        ('${pulse.listens}', 'Écoutes', Icons.headphones_rounded),
    ];

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        gradient: LinearGradient(
          colors: [
            accent.withValues(alpha: 0.14),
            scheme.surfaceContainerHighest.withValues(alpha: 0.55),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Row(
        children: [
          for (final c in cells)
            Expanded(
              child: Column(
                children: [
                  Icon(c.$3, size: 18, color: accent),
                  const SizedBox(height: 4),
                  Text(
                    c.$1,
                    style: TextStyle(
                      fontWeight: FontWeight.w900,
                      fontSize: 18,
                      color: scheme.onSurface,
                    ),
                  ),
                  Text(
                    c.$2,
                    style: TextStyle(
                      fontSize: 10,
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

class _FeaturedArtistCard extends StatelessWidget {
  final CollectionItem item;
  final Color accent;
  final VoidCallback onOpenAlbum;
  final VoidCallback onOpenArtist;

  const _FeaturedArtistCard({
    required this.item,
    required this.accent,
    required this.onOpenAlbum,
    required this.onOpenArtist,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final artist = cleanDiscogsArtistName(
      item.metadata?['artist']?.toString() ?? '',
    );
    final year = item.metadata?['year']?.toString() ?? '';

    return Material(
      color: scheme.surfaceContainerLow,
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onOpenArtist,
        child: SizedBox(
          height: 132,
          child: Row(
            children: [
              AspectRatio(
                aspectRatio: 1,
                child: item.imageUrl != null && item.imageUrl!.isNotEmpty
                    ? BggNetworkImage(url: item.imageUrl!, fit: BoxFit.cover)
                    : ColoredBox(
                        color: accent.withValues(alpha: 0.2),
                        child: Icon(Icons.album, color: accent, size: 40),
                      ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Cette semaine',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: accent,
                          letterSpacing: 0.4,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        artist.isEmpty ? item.title : artist,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontWeight: FontWeight.w900,
                          fontSize: 17,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        [
                          item.title,
                          if (year.isNotEmpty) year,
                        ].join(' · '),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      const Spacer(),
                      TextButton(
                        onPressed: onOpenAlbum,
                        style: TextButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          foregroundColor: accent,
                        ),
                        child: const Text('Ouvrir l’album'),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _JournalTeaserBlock extends StatelessWidget {
  final Color accent;
  final List<MediaJournalEntry> entries;
  final VoidCallback onOpen;

  const _JournalTeaserBlock({
    required this.accent,
    required this.entries,
    required this.onOpen,
  });

  IconData _icon(MediaJournalKind k) => switch (k) {
        MediaJournalKind.rollingStone => Icons.emoji_events_outlined,
        MediaJournalKind.award => Icons.military_tech_rounded,
        MediaJournalKind.concert => Icons.nightlife_rounded,
      };

  Color _color(MediaJournalKind k) => switch (k) {
        MediaJournalKind.rollingStone => Colors.amber.shade800,
        MediaJournalKind.award => Colors.deepPurple.shade400,
        MediaJournalKind.concert => Colors.pink.shade400,
      };

  String _label(MediaJournalKind k) => switch (k) {
        MediaJournalKind.rollingStone => 'RS',
        MediaJournalKind.award => 'Award',
        MediaJournalKind.concert => 'Live',
      };

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Text(
              'Journal',
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
            ),
            const Spacer(),
            TextButton(onPressed: onOpen, child: const Text('Ouvrir')),
          ],
        ),
        const SizedBox(height: 8),
        if (entries.isEmpty)
          Material(
            color: scheme.surfaceContainerHighest.withValues(alpha: 0.55),
            borderRadius: BorderRadius.circular(14),
            child: InkWell(
              onTap: onOpen,
              borderRadius: BorderRadius.circular(14),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Text(
                  'Fil perso : tes albums dans le Top 500 RS, awards et '
                  'concerts liés à ta collection — pas le classement entier.',
                  style: TextStyle(
                    fontSize: 12,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
            ),
          )
        else
          for (final e in entries) ...[
            Material(
              color: scheme.surfaceContainerLow,
              borderRadius: BorderRadius.circular(12),
              child: InkWell(
                onTap: onOpen,
                borderRadius: BorderRadius.circular(12),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  child: Row(
                    children: [
                      Icon(_icon(e.kind), color: _color(e.kind), size: 22),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _label(e.kind),
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                                color: _color(e.kind),
                              ),
                            ),
                            Text(
                              e.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 13,
                              ),
                            ),
                            if (e.subtitle != null)
                              Text(
                                e.subtitle!,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11,
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                          ],
                        ),
                      ),
                      Icon(Icons.chevron_right_rounded, color: accent),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
          ],
      ],
    );
  }
}

class _MiniAlbumGrid extends StatelessWidget {
  final String title;
  final Color accent;
  final List<CollectionItem> items;
  final void Function(CollectionItem) onOpen;
  final VoidCallback onSeeAll;

  const _MiniAlbumGrid({
    required this.title,
    required this.accent,
    required this.items,
    required this.onOpen,
    required this.onSeeAll,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Text(
              title,
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
            ),
            const Spacer(),
            TextButton(onPressed: onSeeAll, child: const Text('Tout voir')),
          ],
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 148,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: items.length,
            separatorBuilder: (_, _) => const SizedBox(width: 10),
            itemBuilder: (context, i) {
              final item = items[i];
              final artist = cleanDiscogsArtistName(
                item.metadata?['artist']?.toString() ?? '',
              );
              return SizedBox(
                width: 110,
                child: Material(
                  color: Theme.of(context).colorScheme.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(12),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () => onOpen(item),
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
                                  color: accent.withValues(alpha: 0.15),
                                  child: Icon(Icons.album, color: accent),
                                ),
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(6, 6, 6, 8),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                item.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              if (artist.isNotEmpty)
                                Text(
                                  artist,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 10,
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onSurfaceVariant,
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
            },
          ),
        ),
      ],
    );
  }
}

class _ShortcutRow extends StatelessWidget {
  final Color accent;
  final ColorScheme scheme;
  final VoidCallback onLists;
  final VoidCallback onJournal;
  final VoidCallback onListenQueue;

  const _ShortcutRow({
    required this.accent,
    required this.scheme,
    required this.onLists,
    required this.onJournal,
    required this.onListenQueue,
  });

  @override
  Widget build(BuildContext context) {
    Widget chip(String label, IconData icon, Color color, VoidCallback onTap) {
      return Expanded(
        child: Material(
          color: scheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(14),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(14),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
              child: Column(
                children: [
                  Icon(icon, color: color, size: 22),
                  const SizedBox(height: 4),
                  Text(
                    label,
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 11,
                      color: color,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Row(
      children: [
        chip('À écouter', Icons.headphones_rounded, accent, onListenQueue),
        const SizedBox(width: 6),
        chip('Listes', Icons.view_agenda_rounded, Colors.blueGrey.shade600,
            onLists),
        const SizedBox(width: 6),
        chip('Journal', Icons.auto_stories_rounded, Colors.deepPurple.shade400,
            onJournal),
      ],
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

class _VinylOrbitCluster extends StatelessWidget {
  final double width;
  final double heroSize;
  final double actionSize;
  final Color accent;
  final Animation<double> spinHero;
  final Animation<double> spinActions;
  final String? centerImageUrl;
  final bool isCd;
  final VoidCallback onCollection;
  final List<_DiscAction> actions;
  final bool compact;

  const _VinylOrbitCluster({
    required this.width,
    required this.heroSize,
    required this.actionSize,
    required this.accent,
    required this.spinHero,
    required this.spinActions,
    required this.onCollection,
    required this.actions,
    required this.isCd,
    this.centerImageUrl,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final slotW = actionSize + (compact ? 20 : 28);
    final slotH = actionSize + (compact ? 18 : 26);
    final orbitR = compact
        ? (width * 0.30).clamp(heroSize * 0.56, width * 0.32)
        : (width * 0.34).clamp(heroSize * 0.62, width * 0.36);
    final height = math.max(
      heroSize + (compact ? 22 : 36) + slotH * 0.55,
      orbitR * 2 + slotH + (compact ? 0 : 12),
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
            left: cx - orbitR - 8,
            top: cy - orbitR - 8,
            child: IgnorePointer(
              child: Container(
                width: (orbitR + 8) * 2,
                height: (orbitR + 8) * 2,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: accent.withValues(alpha: 0.18),
                      blurRadius: 36,
                      spreadRadius: 4,
                    ),
                  ],
                ),
              ),
            ),
          ),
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
                    color: accent.withValues(alpha: 0.22),
                    width: 1.4,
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
                spin: spinActions,
                phase: i * 0.18,
                label: actions[i].label,
                color: actions[i].color,
                icon: actions[i].icon,
                coverUrl: actions[i].coverUrl,
                size: actionSize,
                isCd: isCd && i.isOdd,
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
                  spin: spinHero,
                  size: heroSize,
                  centerImageUrl: centerImageUrl,
                  isCd: isCd,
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

class _VinylGridCluster extends StatelessWidget {
  final double heroSize;
  final double actionSize;
  final Color accent;
  final Animation<double> spinHero;
  final Animation<double> spinActions;
  final String? centerImageUrl;
  final bool isCd;
  final VoidCallback onCollection;
  final List<_DiscAction> actions;

  const _VinylGridCluster({
    required this.heroSize,
    required this.actionSize,
    required this.accent,
    required this.spinHero,
    required this.spinActions,
    required this.onCollection,
    required this.actions,
    required this.isCd,
    this.centerImageUrl,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _VinylHero(
          accent: accent,
          spin: spinHero,
          size: heroSize,
          centerImageUrl: centerImageUrl,
          isCd: isCd,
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
            for (var i = 0; i < actions.length; i++)
              _SpinningActionDisc(
                spin: spinActions,
                phase: i * 0.18,
                label: actions[i].label,
                color: actions[i].color,
                icon: actions[i].icon,
                coverUrl: actions[i].coverUrl,
                size: actionSize,
                isCd: isCd && i.isOdd,
                onTap: () {
                  AppHaptics.selection();
                  actions[i].onTap();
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
  final bool isCd;
  final VoidCallback onTap;

  const _VinylHero({
    required this.accent,
    required this.spin,
    required this.size,
    required this.onTap,
    required this.isCd,
    this.centerImageUrl,
  });

  @override
  Widget build(BuildContext context) {
    final labelRatio = isCd ? 0.52 : 0.32;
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
            child: DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: accent.withValues(alpha: 0.35),
                    blurRadius: 22,
                    spreadRadius: 1,
                  ),
                ],
              ),
              child: CustomPaint(
                painter: _DiscPainter(accent: accent, isCd: isCd),
                child: Center(
                  child: ClipOval(
                    child: SizedBox(
                      width: size * labelRatio,
                      height: size * labelRatio,
                      child: centerImageUrl != null
                          ? BggNetworkImage(
                              url: centerImageUrl!,
                              width: size * labelRatio,
                              height: size * labelRatio,
                              fit: BoxFit.cover,
                            )
                          : ColoredBox(
                              color: accent,
                              child: Icon(
                                isCd
                                    ? Icons.album_outlined
                                    : Icons.library_music_rounded,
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
      ),
    );
  }
}

class _SpinningActionDisc extends StatelessWidget {
  final Animation<double> spin;
  final double phase;
  final String label;
  final Color color;
  final IconData icon;
  final String? coverUrl;
  final double size;
  final bool isCd;
  final VoidCallback onTap;

  const _SpinningActionDisc({
    required this.spin,
    required this.phase,
    required this.label,
    required this.color,
    required this.icon,
    required this.onTap,
    required this.size,
    required this.isCd,
    this.coverUrl,
  });

  @override
  Widget build(BuildContext context) {
    final labelSize = size >= 90 ? 13.0 : 11.0;
    final iconSize = size * 0.22;
    final coverRatio = isCd ? 0.58 : 0.38;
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
                  angle: (spin.value + phase) * 2 * math.pi,
                  child: child,
                ),
                child: CustomPaint(
                  painter: _DiscPainter(accent: color, isCd: isCd),
                  child: Center(
                    child: ClipOval(
                      child: SizedBox(
                        width: size * coverRatio,
                        height: size * coverRatio,
                        child: coverUrl != null && coverUrl!.isNotEmpty
                            ? BggNetworkImage(
                                url: coverUrl!,
                                width: size * coverRatio,
                                height: size * coverRatio,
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

class _DiscPainter extends CustomPainter {
  final Color accent;
  final bool isCd;

  _DiscPainter({required this.accent, required this.isCd});

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2);
    final r = size.width / 2;

    if (isCd) {
      final disc = Paint()
        ..shader = SweepGradient(
          colors: [
            const Color(0xFFD0D4DA),
            const Color(0xFF8A93A0),
            const Color(0xFFE8ECF2),
            const Color(0xFF6E7888),
            const Color(0xFFD0D4DA),
          ],
        ).createShader(Rect.fromCircle(center: c, radius: r));
      canvas.drawCircle(c, r, disc);
      final inner = Paint()..color = const Color(0xFF2A2E36);
      canvas.drawCircle(c, r * 0.22, inner);
      final hole = Paint()..color = const Color(0xFF111318);
      canvas.drawCircle(c, r * 0.08, hole);
    } else {
      final disc = Paint()
        ..shader = RadialGradient(
          colors: const [
            Color(0xFF2A2A2A),
            Color(0xFF111111),
            Color(0xFF1C1C1C),
          ],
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
    }

    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = isCd ? 2.0 : 2.5
      ..color = accent.withValues(alpha: 0.7);
    canvas.drawCircle(c, r - 1.5, ring);
  }

  @override
  bool shouldRepaint(covariant _DiscPainter oldDelegate) =>
      oldDelegate.accent != accent || oldDelegate.isCd != isCd;
}
