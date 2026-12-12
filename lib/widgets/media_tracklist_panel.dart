import 'package:flutter/material.dart';

import '../services/discogs_service.dart';

/// Charge et affiche la tracklist Discogs (fiche ou sheet).
class MediaTracklistPanel extends StatefulWidget {
  final String? discogsReleaseId;
  final String? discogsMasterId;
  final Map<String, String>? catalogHit;
  final bool initiallyExpanded;

  const MediaTracklistPanel({
    super.key,
    this.discogsReleaseId,
    this.discogsMasterId,
    this.catalogHit,
    this.initiallyExpanded = false,
  });

  @override
  State<MediaTracklistPanel> createState() => _MediaTracklistPanelState();
}

class _MediaTracklistPanelState extends State<MediaTracklistPanel> {
  bool _loading = false;
  bool _loaded = false;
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

  @override
  Widget build(BuildContext context) {
    if (!DiscogsService.isConfigured) {
      return Text(
        'Configure DISCOGS_TOKEN pour la tracklist.',
        style: TextStyle(
          fontSize: 13,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      );
    }

    final hasId = (widget.discogsReleaseId?.trim().isNotEmpty ?? false) ||
        (widget.discogsMasterId?.trim().isNotEmpty ?? false) ||
        widget.catalogHit != null;
    if (!hasId) {
      return Text(
        'Pas d’ID Discogs — tracklist indisponible.',
        style: TextStyle(
          fontSize: 13,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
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
            style: TextStyle(
              fontSize: 13,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          )
        else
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
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 36,
                    child: Text(
                      t.position.isEmpty ? '·' : t.position,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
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
                    Text(
                      t.duration,
                      style: TextStyle(
                        fontSize: 12,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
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
