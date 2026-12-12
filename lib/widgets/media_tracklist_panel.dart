import 'package:flutter/material.dart';

import '../services/discogs_service.dart';
import '../utils/media_favorite_tracks.dart';

/// Charge et affiche la tracklist Discogs (fiche ou sheet).
class MediaTracklistPanel extends StatefulWidget {
  final String? discogsReleaseId;
  final String? discogsMasterId;
  final Map<String, String>? catalogHit;
  final bool initiallyExpanded;
  final Map<String, dynamic>? metadata;
  final ValueChanged<Map<String, dynamic>>? onMetadataChanged;
  final bool readOnly;
  final bool compactHeader;

  const MediaTracklistPanel({
    super.key,
    this.discogsReleaseId,
    this.discogsMasterId,
    this.catalogHit,
    this.initiallyExpanded = false,
    this.metadata,
    this.onMetadataChanged,
    this.readOnly = true,
    this.compactHeader = false,
  });

  @override
  State<MediaTracklistPanel> createState() => _MediaTracklistPanelState();
}

class _MediaTracklistPanelState extends State<MediaTracklistPanel> {
  bool _loading = false;
  bool _loaded = false;
  bool _collapsed = false;
  List<DiscogsTrack> _tracks = [];
  String? _error;

  @override
  void initState() {
    super.initState();
    if (widget.initiallyExpanded) {
      _ensureLoaded();
    }
  }

  Future<void> _ensureLoaded() async {
    if (_loaded || _loading) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      List<DiscogsTrack> tracks = [];
      if (widget.catalogHit != null) {
        tracks = await DiscogsService.fetchTracklistForHit(widget.catalogHit!);
      } else {
        final rid = widget.discogsReleaseId?.trim() ?? '';
        if (rid.isNotEmpty) {
          tracks = await DiscogsService.fetchReleaseTracklist(rid);
        }
        if (tracks.isEmpty) {
          final mid = widget.discogsMasterId?.trim() ?? '';
          if (mid.isNotEmpty) {
            tracks = await DiscogsService.fetchMasterTracklist(mid);
          }
        }
      }
      if (!mounted) return;
      setState(() {
        _tracks = tracks;
        _loaded = true;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = '$e';
        _loading = false;
        _loaded = true;
      });
    }
  }

  void _toggleHeart(DiscogsTrack t) {
    final onChanged = widget.onMetadataChanged;
    if (widget.readOnly || onChanged == null) return;
    onChanged(
      toggleMediaTrackFavorite(
        widget.metadata,
        position: t.position,
        title: t.title,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    if (!DiscogsService.isConfigured) {
      return Text(
        'Configure DISCOGS_TOKEN pour la tracklist.',
        style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant),
      );
    }

    final hasId = (widget.discogsReleaseId?.trim().isNotEmpty ?? false) ||
        (widget.discogsMasterId?.trim().isNotEmpty ?? false) ||
        widget.catalogHit != null;
    if (!hasId) {
      return Text(
        'Pas d’ID Discogs — tracklist indisponible.',
        style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant),
      );
    }

    final canHeart = !widget.readOnly && widget.onMetadataChanged != null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.compactHeader)
          InkWell(
            onTap: () {
              if (!_loaded) {
                _ensureLoaded();
                return;
              }
              setState(() => _collapsed = !_collapsed);
            },
            child: Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                children: [
                  Text(
                    'Pistes',
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 13,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const Spacer(),
                  if (_loading)
                    const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  else
                    Icon(
                      _collapsed
                          ? Icons.expand_more_rounded
                          : Icons.expand_less_rounded,
                      size: 20,
                      color: scheme.onSurfaceVariant,
                    ),
                ],
              ),
            ),
          ),
        if (!_loaded)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: _loading ? null : _ensureLoaded,
              icon: _loading
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.queue_music_rounded, size: 18),
              label: Text(_loading ? 'Chargement…' : 'Charger les pistes'),
            ),
          )
        else if (_error != null)
          Text(_error!, style: TextStyle(color: Colors.red.shade700))
        else if (_tracks.isEmpty)
          Text(
            'Aucune piste renvoyée par Discogs.',
            style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant),
          )
        else if (!_collapsed)
          ..._tracks.map((t) {
            if (t.isHeading) {
              return Padding(
                padding: const EdgeInsets.only(top: 8, bottom: 4),
                child: Text(
                  t.title,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 13,
                  ),
                ),
              );
            }
            final fav = isMediaTrackFavorite(
              widget.metadata,
              position: t.position,
              title: t.title,
            );
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  SizedBox(
                    width: 36,
                    child: Text(
                      t.position.isEmpty ? '·' : t.position,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      t.title,
                      style: const TextStyle(fontSize: 13, height: 1.25),
                    ),
                  ),
                  if (t.duration.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(right: 4),
                      child: Text(
                        t.duration,
                        style: TextStyle(
                          fontSize: 12,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  if (canHeart)
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(
                        minWidth: 32,
                        minHeight: 32,
                      ),
                      onPressed: () => _toggleHeart(t),
                      icon: Icon(
                        fav ? Icons.favorite_rounded : Icons.favorite_border,
                        size: 18,
                        color: fav ? Colors.pink.shade400 : scheme.outline,
                      ),
                    ),
                ],
              ),
            );
          }),
      ],
    );
  }
}

/// Sheet compacte tracklist (recherche / pressage).
Future<void> showMediaTracklistSheet(
  BuildContext context, {
  required String title,
  String? discogsReleaseId,
  String? discogsMasterId,
  Map<String, String>? catalogHit,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    builder: (ctx) {
      final h = MediaQuery.sizeOf(ctx).height * 0.55;
      return SizedBox(
        height: h,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Pistes — $title',
                style: Theme.of(ctx).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
              ),
              const SizedBox(height: 8),
              Expanded(
                child: SingleChildScrollView(
                  child: MediaTracklistPanel(
                    discogsReleaseId: discogsReleaseId,
                    discogsMasterId: discogsMasterId,
                    catalogHit: catalogHit,
                    initiallyExpanded: true,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}
