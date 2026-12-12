import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/category_metadata.dart';
import '../services/discogs_service.dart';

/// Bloc « Valeur du Marché » Discogs pour vinyles / CD.
class DiscogsMarketValueCard extends StatefulWidget {
  final String? releaseId;
  final String? artist;
  final String? albumTitle;
  final String? formatDb;
  /// Si true : contenu seul (à placer dans un DetailBentoTile).
  final bool embedded;

  const DiscogsMarketValueCard({
    super.key,
    required this.releaseId,
    this.artist,
    this.albumTitle,
    this.formatDb,
    this.embedded = false,
  });

  @override
  State<DiscogsMarketValueCard> createState() => _DiscogsMarketValueCardState();
}

class _DiscogsMarketValueCardState extends State<DiscogsMarketValueCard> {
  DiscogsMarketStats? _stats;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant DiscogsMarketValueCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.releaseId != widget.releaseId ||
        oldWidget.artist != widget.artist ||
        oldWidget.albumTitle != widget.albumTitle ||
        oldWidget.formatDb != widget.formatDb) {
      _load();
    }
  }

  Future<void> _load() async {
    if (!DiscogsService.isConfigured) {
      setState(() {
        _stats = null;
        _loading = false;
      });
      return;
    }
    setState(() => _loading = true);
    final id = int.tryParse(widget.releaseId ?? '');
    final stats = await DiscogsService.fetchMarketStatsWithFallback(
      releaseId: id,
      artist: widget.artist,
      title: widget.albumTitle,
      format: widget.formatDb == null || widget.formatDb!.isEmpty
          ? null
          : MediaFormat.fromDbValue(widget.formatDb),
    );
    if (mounted) {
      setState(() {
        _stats = stats;
        _loading = false;
      });
    }
  }

  Future<void> _openDiscogs() async {
    final id = _stats?.resolvedReleaseId ??
        int.tryParse(widget.releaseId ?? '');
    if (id == null) return;
    final uri = Uri.parse(
      (_stats?.hasPrices ?? false)
          ? DiscogsService.marketplaceUrl(id)
          : DiscogsService.releaseUrl(id),
    );
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    if (!DiscogsService.isConfigured) return const SizedBox.shrink();
    final hasQuery = (widget.releaseId?.isNotEmpty ?? false) ||
        (widget.artist?.isNotEmpty ?? false) ||
        (widget.albumTitle?.isNotEmpty ?? false);
    if (!hasQuery) return const SizedBox.shrink();

    final theme = Theme.of(context);
    final accent = Colors.teal.shade700;
    final body = _buildBody(theme, accent);

    if (widget.embedded) return body;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.trending_up, color: accent, size: 22),
                const SizedBox(width: 8),
                Text(
                  'Valeur du marché',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const Spacer(),
                Text(
                  'Argus Discogs',
                  style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
                ),
              ],
            ),
            const SizedBox(height: 12),
            body,
          ],
        ),
      ),
    );
  }

  Widget _buildBody(ThemeData theme, Color accent) {
    if (_loading) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(8),
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      );
    }

    final id = _stats?.resolvedReleaseId ??
        int.tryParse(widget.releaseId ?? '');
    final hasPrices = _stats?.hasPrices ?? false;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (hasPrices) ...[
          Row(
            children: [
              _priceCell('Min', _stats!.format(_stats!.lowest), accent),
              _priceCell('Médian', _stats!.format(_stats!.median), accent),
              _priceCell('Max', _stats!.format(_stats!.highest), accent),
            ],
          ),
          if (_stats!.fromFallbackSearch) ...[
            const SizedBox(height: 8),
            Text(
              'Estimation via une édition proche (artiste / titre).',
              style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
            ),
          ],
        ] else ...[
          Text(
            'Pas d’annonces Discogs pour ce pressage (souvent le cas hors '
            'pressages très échangés).',
            style: TextStyle(fontSize: 13, color: Colors.grey.shade600),
          ),
          if (_stats?.hasCommunity == true) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                _priceCell(
                  'Have',
                  '${_stats!.have ?? 0}',
                  accent,
                ),
                _priceCell(
                  'Want',
                  '${_stats!.want ?? 0}',
                  accent,
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'Signal communauté Discogs (pas un prix).',
              style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
            ),
          ],
        ],
        if (id != null) ...[
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: _openDiscogs,
            icon: const Icon(Icons.open_in_new, size: 16),
            label: Text(
              hasPrices ? 'Voir les annonces Discogs' : 'Ouvrir sur Discogs',
            ),
          ),
        ],
      ],
    );
  }

  Widget _priceCell(String label, String value, Color accent) {
    return Expanded(
      child: Column(
        children: [
          Text(
            label,
            style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 14,
              color: accent,
            ),
          ),
        ],
      ),
    );
  }
}
