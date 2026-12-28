import 'package:flutter/material.dart';

import '../models/category_metadata.dart';
import '../models/media_format_ui.dart';
import '../screens/media_artist_overview_screen.dart';
import '../services/catalog_unavailable_exception.dart';
import '../services/discogs_service.dart';
import '../services/discogs_token_store.dart';
import '../services/media_catalog_service.dart';
import '../utils/debounced_runner.dart';
import 'barcode_lookup_notice.dart';
import 'bgg_network_image.dart';
import 'discogs_token_dialog.dart';
import 'isbn_scan_sheet.dart';
import 'media_tracklist_panel.dart';
import 'ui/empty_state.dart';

Future<Map<String, String>?> showMediaQuickSearchSheet(
  BuildContext context, {
  MediaFormat initialFormat = MediaFormat.vinyl,
  VoidCallback? onManualEntry,
  /// Ouvre directement la caméra par-dessus la recherche.
  bool scanNow = false,
}) {
  return showModalBottomSheet<Map<String, String>>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    builder: (ctx) => _MediaQuickSearchSheet(
      initialFormat: initialFormat,
      onManualEntry: onManualEntry,
      scanNow: scanNow,
    ),
  );
}

/// Code-barres contenu dans la saisie (8 à 14 chiffres, espaces et tirets
/// tolérés), sinon null : la saisie est alors un nom d'artiste ou d'album.
@visibleForTesting
String? barcodeFromQuery(String query) {
  final compact = query.replaceAll(RegExp(r'[\s-]'), '');
  return RegExp(r'^\d{8,14}$').hasMatch(compact) ? compact : null;
}

class _MediaQuickSearchSheet extends StatefulWidget {
  final MediaFormat initialFormat;
  final VoidCallback? onManualEntry;
  final bool scanNow;

  const _MediaQuickSearchSheet({
    required this.initialFormat,
    this.onManualEntry,
    this.scanNow = false,
  });

  @override
  State<_MediaQuickSearchSheet> createState() => _MediaQuickSearchSheetState();
}

class _MediaQuickSearchSheetState extends State<_MediaQuickSearchSheet> {
  late MediaFormat _format = widget.initialFormat;
  final _queryController = TextEditingController();
  String _lastQuery = '';
  final _debounce = DebouncedRunner();
  List<MediaAlbumGroup> _groups = [];
  bool _loading = false;
  bool _searched = false;
  int _searchGen = 0;

  /// Dernier scan sans résultat (code conservé pour réessayer).
  String? _failedCode;
  CatalogUnavailableException? _failedIssue;

  String get _query => _queryController.text.trim();

  /// Propose la fiche artiste quand la saisie ressemble à un artiste trouvé.
  bool get _showArtistEntry {
    final q = _query.toLowerCase();
    if (q.length < 2 || barcodeFromQuery(q) != null) return false;
    if (_groups.isEmpty) return !_loading;
    return _groups.any(
      (g) => (g.representative['artist'] ?? '').toLowerCase().contains(q),
    );
  }

  @override
  void initState() {
    super.initState();
    _queryController.addListener(_scheduleSearch);
    if (widget.scanNow) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _scanBarcode();
      });
    }
  }

  @override
  void dispose() {
    _queryController.dispose();
    _debounce.dispose();
    super.dispose();
  }

  void _scheduleSearch() {
    final q = _query;
    // Le contrôleur notifie aussi les déplacements du curseur.
    if (q == _lastQuery) return;
    _lastQuery = q;
    final code = barcodeFromQuery(q);
    // Un code encore incomplet n'est pas cherché : attendre 12 ou 13 chiffres.
    final partialCode = RegExp(r'^[\d\s-]+$').hasMatch(q) &&
        q.length > 4 &&
        (code == null || (code.length != 12 && code.length != 13));
    if (q.length < 2 || partialCode) {
      _debounce.cancel();
      _searchGen++;
      setState(() {
        _groups = [];
        _searched = false;
        _loading = false;
      });
      return;
    }
    _debounce.run(
      delay: const Duration(milliseconds: 480),
      action: _search,
    );
  }

  Future<void> _search() async {
    final q = _query;
    if (q.length < 2) return;
    final code = barcodeFromQuery(q);
    if (code != null) {
      await _lookupCode(code);
      return;
    }
    final gen = ++_searchGen;
    setState(() {
      _loading = true;
      _searched = true;
      _failedCode = null;
    });
    try {
      final res = await MediaCatalogService.searchReleasesAdvanced(
        query: q,
        format: _format,
      );
      if (!mounted || gen != _searchGen) return;
      setState(() {
        _groups = DiscogsService.groupSearchHits(res);
        _loading = false;
      });
    } catch (_) {
      if (mounted && gen == _searchGen) {
        setState(() {
          _groups = [];
          _loading = false;
        });
      }
    }
  }

  void _onFormatSelected(MediaFormat f) {
    if (_format == f) return;
    setState(() => _format = f);
    if (_query.length >= 2) _search();
  }

  Future<void> _scanBarcode() async {
    final outcome = await showIsbnScanSheet(
      context,
      title: 'Code-barres / EAN / n° catalogue',
      hint: 'Scanne l’EAN, ou saisis EAN / n° cat. (ex. ABCS 1502)',
      validateBookLookup: false,
    );
    final code = outcome?.singleIsbn;
    if (code == null || !mounted) return;
    await _lookupCode(code);
  }

  Future<void> _lookupCode(String code) async {
    _debounce.cancel();
    final gen = ++_searchGen;
    setState(() {
      _loading = true;
      _failedCode = null;
      _failedIssue = null;
    });
    Map<String, String>? album;
    CatalogUnavailableException? issue;
    try {
      album = await MediaCatalogService.lookupByCodeOrCatno(
        code,
        format: _format,
      );
    } on CatalogUnavailableException catch (e) {
      issue = e;
    }
    if (!mounted || gen != _searchGen) return;
    setState(() => _loading = false);

    if (album != null) {
      Navigator.pop(context, album);
      return;
    }
    setState(() {
      _failedCode = code;
      _failedIssue = issue;
    });
  }

  Future<void> _addTokenAndRetry() async {
    final code = _failedCode;
    if (!await showDiscogsTokenDialog(context) || !mounted) return;
    if (code != null) await _lookupCode(code);
  }

  Future<void> _openArtist() async {
    final name = _query;
    if (name.length < 2) return;
    final selected = await Navigator.push<Map<String, String>>(
      context,
      MaterialPageRoute(
        builder: (_) => MediaArtistOverviewScreen(
          initialQuery: name,
          format: _format,
        ),
      ),
    );
    if (selected != null && mounted) {
      Navigator.pop(context, selected);
    }
  }

  Future<void> _pickGroup(MediaAlbumGroup group) async {
    if (group.pressingCount <= 1) {
      await _returnHit(group.representative);
      return;
    }
    final chosen = await showModalBottomSheet<Map<String, String>>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (ctx) => _PressingPickerSheet(
        group: group,
        format: _format,
      ),
    );
    if (chosen != null && mounted) {
      await _returnHit(chosen);
    }
  }

  Future<void> _returnHit(Map<String, String> hit) async {
    var enriched = hit;
    if ((hit['discogs_release_id'] ?? '').isNotEmpty) {
      enriched = await DiscogsService.enrichReleaseImages(
        Map<String, String>.from(hit),
      );
    }
    if (!mounted) return;
    Navigator.pop(context, enriched);
  }

  @override
  Widget build(BuildContext context) {
    final height = MediaQuery.sizeOf(context).height * 0.88;

    return SizedBox(
      height: height,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
            child: Text(
              'Trouver un album',
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
            ),
          ),
          SizedBox(
            height: 44,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              children: [
                for (final f in MediaFormat.values)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: FilterChip(
                      label: Text(f.label, style: const TextStyle(fontSize: 12)),
                      selected: _format == f,
                      onSelected: (_) => _onFormatSelected(f),
                      avatar: Icon(f.icon, size: 16, color: f.color),
                      showCheckmark: false,
                    ),
                  ),
              ],
            ),
          ),
          if (_failedCode != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: BarcodeLookupNotice(
                code: _failedCode!,
                issue: _failedIssue?.message,
                onAddToken: _failedIssue?.catalog == 'Discogs' &&
                        !DiscogsTokenStore.hasToken
                    ? _addTokenAndRetry
                    : null,
                onRetry: () => _lookupCode(_failedCode!),
                onClose: () => setState(() => _failedCode = null),
              ),
            ),
          const SizedBox(height: 10),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: TextField(
              controller: _queryController,
              textInputAction: TextInputAction.search,
              onSubmitted: (_) => _search(),
              decoration: InputDecoration(
                hintText: 'Artiste, album ou code-barres',
                prefixIcon: const Icon(Icons.search_rounded),
                isDense: true,
                suffixIcon: _loading
                    ? const Padding(
                        padding: EdgeInsets.all(12),
                        child: SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      )
                    : IconButton(
                        tooltip: 'Scanner un code-barres',
                        icon: const Icon(Icons.qr_code_scanner_rounded),
                        onPressed: _scanBarcode,
                      ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 6, 20, 8),
            child: Text(
              MediaCatalogService.catalogLabel(format: _format),
              style: TextStyle(
                fontSize: 11,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          Expanded(child: _buildBody()),
          if (widget.onManualEntry != null)
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                child: OutlinedButton.icon(
                  onPressed: () {
                    Navigator.pop(context);
                    widget.onManualEntry!();
                  },
                  icon: const Icon(Icons.edit_outlined, size: 18),
                  label: const Text('Saisie manuelle'),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildBody() {
    if (!_searched) {
      return EmptyState(
        icon: Icons.album_outlined,
        title: 'Que cherches-tu ?',
        message: 'Un artiste, un album, ou le code-barres (saisi ou scanné).',
        iconColor: _format.color,
      );
    }
    if (_loading && _groups.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }

    final showArtistEntry = _showArtistEntry;
    if (_groups.isEmpty && !showArtistEntry) {
      return const EmptyState(
        icon: Icons.music_off_outlined,
        title: 'Aucun album',
        message: 'Essaie un autre titre, change de format, ou scanne.',
      );
    }

    final extra = showArtistEntry ? 1 : 0;
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      itemCount: _groups.length + extra,
      separatorBuilder: (_, _) => const SizedBox(height: 6),
      itemBuilder: (context, i) {
        if (showArtistEntry && i == 0) {
          return _ArtistEntryTile(
            name: _query,
            color: _format.color,
            onTap: _openArtist,
          );
        }
        final group = _groups[i - extra];
        return _AlbumGroupTile(
          group: group,
          format: _format,
          onTap: () => _pickGroup(group),
        );
      },
    );
  }
}

class _ArtistEntryTile extends StatelessWidget {
  final String name;
  final Color color;
  final VoidCallback onTap;

  const _ArtistEntryTile({
    required this.name,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: color.withValues(alpha: 0.12),
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              CircleAvatar(
                backgroundColor: color.withValues(alpha: 0.2),
                child: Icon(Icons.person_rounded, color: color),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Voir l’artiste',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        color: color,
                      ),
                    ),
                    Text(
                      name,
                      style: TextStyle(
                        fontSize: 13,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: color),
            ],
          ),
        ),
      ),
    );
  }
}

class _AlbumGroupTile extends StatelessWidget {
  final MediaAlbumGroup group;
  final MediaFormat format;
  final VoidCallback onTap;

  const _AlbumGroupTile({
    required this.group,
    required this.format,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final a = group.representative;
    final img = a['image_url'];
    final fmt = MediaCatalogService.resolvedFormat(a, format);
    final barcode = a['barcode'] ?? '';
    final catno = a['catalog_number'] ?? '';
    final n = group.pressingCount;

    return Material(
      color: Theme.of(context).colorScheme.surfaceContainerLow,
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: img != null && img.isNotEmpty
                    ? SizedBox(
                        width: 56,
                        height: 56,
                        child: BggNetworkImage(url: img),
                      )
                    : Container(
                        width: 56,
                        height: 56,
                        color: fmt.color.withValues(alpha: 0.12),
                        child: Icon(fmt.icon, color: fmt.color),
                      ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      a['title'] ?? '',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      [
                        if ((a['artist'] ?? '').isNotEmpty) a['artist']!,
                        if (n > 1)
                          '$n pressages'
                        else
                          fmt.label,
                        if ((a['year'] ?? '').isNotEmpty) a['year']!,
                      ].join(' · '),
                      style: TextStyle(
                        fontSize: 12,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (n == 1 && (barcode.isNotEmpty || catno.isNotEmpty))
                      Text(
                        [
                          if (barcode.isNotEmpty) 'EAN $barcode',
                          if (catno.isNotEmpty) 'Cat. $catno',
                        ].join(' · '),
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: Theme.of(context)
                              .colorScheme
                              .onSurfaceVariant
                              .withValues(alpha: 0.9),
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Pistes',
                visualDensity: VisualDensity.compact,
                icon: Icon(
                  Icons.queue_music_rounded,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
                onPressed: () => showMediaTracklistSheet(
                  context,
                  title: a['title'] ?? 'Album',
                  catalogHit: a,
                ),
              ),
              Icon(
                n > 1 ? Icons.layers_outlined : Icons.add_circle_outline,
                color: Theme.of(context).colorScheme.primary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PressingPickerSheet extends StatelessWidget {
  final MediaAlbumGroup group;
  final MediaFormat format;

  const _PressingPickerSheet({
    required this.group,
    required this.format,
  });

  @override
  Widget build(BuildContext context) {
    final head = group.representative;
    final height = MediaQuery.sizeOf(context).height * 0.7;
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
                  head['title'] ?? 'Pressages',
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                ),
                if ((head['artist'] ?? '').isNotEmpty)
                  Text(
                    head['artist']!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                Text(
                  '${group.pressingCount} pressages / éditions',
                  style: TextStyle(
                    fontSize: 12,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView.separated(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
              itemCount: group.variants.length,
              separatorBuilder: (_, _) => const SizedBox(height: 6),
              itemBuilder: (context, i) {
                final a = group.variants[i];
                final img = a['image_url'];
                final fmt = MediaCatalogService.resolvedFormat(a, format);
                final barcode = a['barcode'] ?? '';
                final catno = a['catalog_number'] ?? '';
                final country = a['country'] ?? '';
                final pressing = a['pressing_format'] ?? '';
                return Material(
                  color: Theme.of(context).colorScheme.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(12),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () => Navigator.pop(context, a),
                    child: Padding(
                      padding: const EdgeInsets.all(10),
                      child: Row(
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: img != null && img.isNotEmpty
                                ? SizedBox(
                                    width: 48,
                                    height: 48,
                                    child: BggNetworkImage(url: img),
                                  )
                                : Container(
                                    width: 48,
                                    height: 48,
                                    color: fmt.color.withValues(alpha: 0.12),
                                    child: Icon(fmt.icon, color: fmt.color),
                                  ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  [
                                    fmt.label,
                                    if ((a['year'] ?? '').isNotEmpty)
                                      a['year']!,
                                    if (country.isNotEmpty) country,
                                  ].join(' · '),
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                if (pressing.isNotEmpty ||
                                    barcode.isNotEmpty ||
                                    catno.isNotEmpty)
                                  Text(
                                    [
                                      if (pressing.isNotEmpty) pressing,
                                      if (barcode.isNotEmpty) 'EAN $barcode',
                                      if (catno.isNotEmpty) 'Cat. $catno',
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
                          IconButton(
                            tooltip: 'Pistes',
                            visualDensity: VisualDensity.compact,
                            icon: Icon(
                              Icons.queue_music_rounded,
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurfaceVariant,
                            ),
                            onPressed: () => showMediaTracklistSheet(
                              context,
                              title: a['title']?.isNotEmpty == true
                                  ? a['title']!
                                  : (head['title'] ?? 'Album'),
                              catalogHit: a,
                            ),
                          ),
                          Icon(
                            Icons.add_circle_outline,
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
      ),
    );
  }
}
