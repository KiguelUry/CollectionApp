import 'package:flutter/material.dart';

import '../models/category_metadata.dart';
import '../models/media_format_ui.dart';
import '../services/discogs_service.dart';
import '../services/media_catalog_service.dart';
import '../utils/media_catalog_clean.dart';
import '../widgets/app_app_bar.dart';
import '../widgets/bgg_network_image.dart';
import '../widgets/ui/empty_state.dart';
import '../widgets/ui/loading_placeholder.dart';

/// Aperçu artiste : carrière (MB / Discogs) → pressages Discogs.
class MediaArtistOverviewScreen extends StatefulWidget {
  final String initialQuery;
  final MediaFormat format;
  final Map<String, String>? preselectedArtist;

  const MediaArtistOverviewScreen({
    super.key,
    required this.initialQuery,
    this.format = MediaFormat.vinyl,
    this.preselectedArtist,
  });

  @override
  State<MediaArtistOverviewScreen> createState() =>
      _MediaArtistOverviewScreenState();
}

class _MediaArtistOverviewScreenState extends State<MediaArtistOverviewScreen> {
  static final _accent = Colors.teal.shade700;

  Map<String, String>? _artist;
  String? _bio;
  List<Map<String, String>> _albums = [];
  List<Map<String, String>> _artistHits = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (widget.preselectedArtist != null) {
      _selectArtist(widget.preselectedArtist!);
    } else {
      _resolveArtist(widget.initialQuery);
    }
  }

  Future<void> _resolveArtist(String query) async {
    setState(() {
      _loading = true;
      _error = null;
      _artistHits = [];
      _albums = [];
      _bio = null;
    });
    try {
      final hits = await MediaCatalogService.searchArtists(query, limit: 8);
      if (!mounted) return;
      if (hits.isEmpty) {
        setState(() {
          _loading = false;
          _error = 'Aucun artiste pour « $query ».';
        });
        return;
      }
      if (hits.length == 1) {
        await _selectArtist(hits.first);
        return;
      }
      setState(() {
        _artistHits = hits;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = '$e';
      });
    }
  }

  Future<void> _selectArtist(Map<String, String> artist) async {
    setState(() {
      _loading = true;
      _error = null;
      _artist = artist;
      _artistHits = [];
      _albums = [];
      _bio = null;
    });
    try {
      final name = artist['name'] ?? widget.initialQuery;
      final bio = await MediaCatalogService.fetchArtistBio(
        artist['musicbrainz_artist_id'],
      );
      final albums = await MediaCatalogService.fetchArtistAlbums(
        musicbrainzArtistId: artist['musicbrainz_artist_id'],
        discogsArtistId: artist['discogs_artist_id'],
        artistName: name,
      );
      if (!mounted) return;
      setState(() {
        _bio = bio;
        _albums = albums;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = '$e';
      });
    }
  }

  Future<void> _openAlbum(Map<String, String> album) async {
    final title = album['title'] ?? '';
    final artistName = album['artist'] ??
        _artist?['name'] ??
        widget.initialQuery;
    final pressings = await showModalBottomSheet<Map<String, String>>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (ctx) => _ArtistPressingsSheet(
        title: title,
        artist: artistName,
        discogsMasterId: album['discogs_master_id'],
        initialFormat: null, // Tous formats (CD + vinyle…), pas le filtre hub.
        coverUrl: album['image_url'],
      ),
    );
    if (pressings == null || !mounted) return;
    Navigator.pop(context, pressings);
  }

  @override
  Widget build(BuildContext context) {
    final name = _artist?['name'] ?? widget.initialQuery;

    return Scaffold(
      appBar: AppAppBar(
        title: name,
        showBackButton: true,
      ),
      body: _loading
          ? const LoadingPlaceholder()
          : _error != null
              ? EmptyState(
                  icon: Icons.person_off_outlined,
                  title: 'Introuvable',
                  message: _error!,
                )
              : _artistHits.isNotEmpty
                  ? _ArtistPicker(
                      hits: _artistHits,
                      onSelect: _selectArtist,
                    )
                  : _ArtistBody(
                      artist: _artist!,
                      bio: _bio,
                      albums: _albums,
                      accent: _accent,
                      onAlbumTap: _openAlbum,
                    ),
    );
  }
}

class _ArtistPicker extends StatelessWidget {
  final List<Map<String, String>> hits;
  final ValueChanged<Map<String, String>> onSelect;

  const _ArtistPicker({required this.hits, required this.onSelect});

  @override
  Widget build(BuildContext context) {
    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: hits.length + 1,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (context, i) {
        if (i == 0) {
          return Text(
            'Plusieurs artistes — choisis :',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
          );
        }
        final a = hits[i - 1];
        final img = a['image_url'] ?? '';
        final subtitle = [
          if ((a['artist_type'] ?? '').isNotEmpty) a['artist_type'],
          if ((a['area'] ?? '').isNotEmpty) a['area'],
          if ((a['disambiguation'] ?? '').isNotEmpty) a['disambiguation'],
          if ((a['source'] ?? '').isNotEmpty) a['source'],
        ].whereType<String>().where((s) => s.isNotEmpty).join(' · ');
        return ListTile(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          tileColor: Theme.of(context).colorScheme.surfaceContainerLow,
          leading: CircleAvatar(
            backgroundColor:
                Colors.teal.shade700.withValues(alpha: 0.15),
            child: img.isNotEmpty
                ? ClipOval(
                    child: SizedBox(
                      width: 40,
                      height: 40,
                      child: BggNetworkImage(url: img),
                    ),
                  )
                : Icon(Icons.person, color: Colors.teal.shade700),
          ),
          title: Text(
            a['name'] ?? '',
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          subtitle: subtitle.isEmpty ? null : Text(subtitle),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => onSelect(a),
        );
      },
    );
  }
}

class _ArtistBody extends StatelessWidget {
  final Map<String, String> artist;
  final String? bio;
  final List<Map<String, String>> albums;
  final Color accent;
  final ValueChanged<Map<String, String>> onAlbumTap;

  const _ArtistBody({
    required this.artist,
    required this.bio,
    required this.albums,
    required this.accent,
    required this.onAlbumTap,
  });

  @override
  Widget build(BuildContext context) {
    final img = artist['image_url'] ?? '';
    final meta = [
      if ((artist['artist_type'] ?? '').isNotEmpty) artist['artist_type']!,
      if ((artist['area'] ?? '').isNotEmpty) artist['area']!,
      if ((artist['disambiguation'] ?? '').isNotEmpty)
        artist['disambiguation']!,
    ].join(' · ');

    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CircleAvatar(
                  radius: 36,
                  backgroundColor: accent.withValues(alpha: 0.15),
                  child: img.isNotEmpty
                      ? ClipOval(
                          child: SizedBox(
                            width: 72,
                            height: 72,
                            child: BggNetworkImage(url: img),
                          ),
                        )
                      : Icon(Icons.person_rounded, size: 36, color: accent),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        artist['name'] ?? '',
                        style: Theme.of(context).textTheme.headlineSmall
                            ?.copyWith(fontWeight: FontWeight.w800),
                      ),
                      if (meta.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          meta,
                          style: TextStyle(
                            color:
                                Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                      const SizedBox(height: 4),
                      Text(
                        '${albums.length} album${albums.length == 1 ? '' : 's'}',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: accent,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        if (bio != null && bio!.isNotEmpty)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
              child: Text(
                bio!,
                style: TextStyle(
                  fontSize: 13,
                  height: 1.35,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ),
        if (albums.isEmpty)
          const SliverFillRemaining(
            hasScrollBody: false,
            child: EmptyState(
              icon: Icons.album_outlined,
              title: 'Aucun album',
              message: 'Pas de discographie groupée pour cet artiste.',
            ),
          )
        else
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 24),
            sliver: SliverList.separated(
              itemCount: albums.length,
              separatorBuilder: (_, _) => const SizedBox(height: 6),
              itemBuilder: (context, i) {
                final a = albums[i];
                final cover = a['image_url'] ?? '';
                final year = a['year'] ?? '';
                return Material(
                  color: Theme.of(context).colorScheme.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(14),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () => onAlbumTap(a),
                    child: Padding(
                      padding: const EdgeInsets.all(10),
                      child: Row(
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: cover.isNotEmpty
                                ? SizedBox(
                                    width: 52,
                                    height: 52,
                                    child: BggNetworkImage(url: cover),
                                  )
                                : Container(
                                    width: 52,
                                    height: 52,
                                    color: accent.withValues(alpha: 0.12),
                                    child: Icon(
                                      Icons.album_outlined,
                                      color: accent,
                                    ),
                                  ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  a['title'] ?? '',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                  ),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                if (year.isNotEmpty)
                                  Text(
                                    year,
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: Theme.of(context)
                                          .colorScheme
                                          .onSurfaceVariant,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          Icon(
                            Icons.layers_outlined,
                            color: Theme.of(context).colorScheme.primary,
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

class _ArtistPressingsSheet extends StatefulWidget {
  final String title;
  final String artist;
  final String? discogsMasterId;
  final MediaFormat? initialFormat;
  final String? coverUrl;

  const _ArtistPressingsSheet({
    required this.title,
    required this.artist,
    this.initialFormat,
    this.discogsMasterId,
    this.coverUrl,
  });

  @override
  State<_ArtistPressingsSheet> createState() => _ArtistPressingsSheetState();
}

class _ArtistPressingsSheetState extends State<_ArtistPressingsSheet> {
  bool _loading = true;
  List<Map<String, String>> _allRows = [];
  MediaFormat? _formatFilter;

  @override
  void initState() {
    super.initState();
    _formatFilter = widget.initialFormat;
    _load();
  }

  List<Map<String, String>> get _rows {
    final f = _formatFilter;
    if (f == null) return _allRows;
    return _allRows
        .where((r) => MediaCatalogService.resolvedFormat(r, f) == f)
        .toList();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    // Toujours charger tous formats, filtre côté UI.
    final rows = await MediaCatalogService.fetchPressings(
      title: widget.title,
      artist: widget.artist,
      discogsMasterId: widget.discogsMasterId,
      format: null,
    );
    if (!mounted) return;
    setState(() {
      _allRows = rows;
      _loading = false;
    });
  }

  Future<void> _pick(Map<String, String> hit) async {
    var enriched = Map<String, String>.from(hit);
    if ((enriched['artist'] ?? '').isEmpty) {
      enriched['artist'] = widget.artist;
    }
    if ((enriched['title'] ?? '').isEmpty) {
      enriched['title'] = widget.title;
    }
    if ((enriched['discogs_release_id'] ?? '').isNotEmpty) {
      enriched = await DiscogsService.enrichReleaseImages(enriched);
    }
    if (!mounted) return;
    Navigator.pop(context, enriched);
  }

  @override
  Widget build(BuildContext context) {
    final height = MediaQuery.sizeOf(context).height * 0.75;
    return SizedBox(
      height: height,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.title,
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                ),
                Text(
                  widget.artist,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
                Text(
                  'Choisis un pressage (format, année, EAN…)',
                  style: TextStyle(
                    fontSize: 12,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          SizedBox(
            height: 40,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              children: [
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: FilterChip(
                    label: const Text('Tous', style: TextStyle(fontSize: 12)),
                    selected: _formatFilter == null,
                    showCheckmark: false,
                    onSelected: (_) => setState(() => _formatFilter = null),
                  ),
                ),
                for (final f in MediaFormat.values)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: FilterChip(
                      label: Text(f.label, style: const TextStyle(fontSize: 12)),
                      selected: _formatFilter == f,
                      showCheckmark: false,
                      avatar: Icon(f.icon, size: 16, color: f.color),
                      onSelected: (_) => setState(() => _formatFilter = f),
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _rows.isEmpty
                    ? EmptyState(
                        icon: Icons.layers_clear_outlined,
                        title: 'Aucun pressage',
                        message: _formatFilter == null
                            ? 'Discogs n’a pas renvoyé de variants pour cet album.'
                            : 'Rien en ${_formatFilter!.label} — essaie « Tous ».',
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
                        itemCount: _rows.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 6),
                        itemBuilder: (context, i) {
                          final a = _rows[i];
                          final img = a['image_url'] ?? widget.coverUrl ?? '';
                          final fmt = MediaCatalogService.resolvedFormat(
                            a,
                            MediaFormat.vinyl,
                          );
                          final barcode = a['barcode'] ?? '';
                          final catno = a['catalog_number'] ?? '';
                          final country = a['country'] ?? '';
                          final label = a['label'] ?? '';
                          final pressing = a['pressing_format'] ?? '';
                          final rpm = a['rpm'] ??
                              vinylRpmFromPressing(pressing) ??
                              '';
                          return Material(
                            color: Theme.of(context)
                                .colorScheme
                                .surfaceContainerLow,
                            borderRadius: BorderRadius.circular(12),
                            clipBehavior: Clip.antiAlias,
                            child: InkWell(
                              onTap: () => _pick(a),
                              child: Padding(
                                padding: const EdgeInsets.all(10),
                                child: Row(
                                  children: [
                                    ClipRRect(
                                      borderRadius: BorderRadius.circular(8),
                                      child: img.isNotEmpty
                                          ? SizedBox(
                                              width: 48,
                                              height: 48,
                                              child: BggNetworkImage(url: img),
                                            )
                                          : Container(
                                              width: 48,
                                              height: 48,
                                              color: fmt.color
                                                  .withValues(alpha: 0.12),
                                              child: Icon(
                                                fmt.icon,
                                                color: fmt.color,
                                              ),
                                            ),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            [
                                              fmt.label,
                                              if (rpm.isNotEmpty) rpm,
                                              if ((a['year'] ?? '').isNotEmpty)
                                                a['year']!,
                                              if (country.isNotEmpty) country,
                                            ].join(' · '),
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                          Text(
                                            [
                                              if (label.isNotEmpty) label,
                                              if (pressing.isNotEmpty) pressing,
                                              if (barcode.isNotEmpty)
                                                'EAN $barcode',
                                              if (catno.isNotEmpty)
                                                'Cat. $catno',
                                            ].join(' · '),
                                            style: TextStyle(
                                              fontSize: 11,
                                              color: Theme.of(context)
                                                  .colorScheme
                                                  .onSurfaceVariant,
                                            ),
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ],
                                      ),
                                    ),
                                    Icon(
                                      Icons.add_circle_outline,
                                      color:
                                          Theme.of(context).colorScheme.primary,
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
      ),
    );
  }
}
