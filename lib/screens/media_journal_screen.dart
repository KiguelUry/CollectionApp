import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/media_journal_service.dart';
import '../widgets/app_app_bar.dart';
import '../widgets/bgg_network_image.dart';
import 'media_rolling_stone_screen.dart';

/// Journal musique — fil concerts / awards / Rolling Stone.
class MediaJournalScreen extends StatefulWidget {
  const MediaJournalScreen({super.key});

  @override
  State<MediaJournalScreen> createState() => _MediaJournalScreenState();
}

class _MediaJournalScreenState extends State<MediaJournalScreen> {
  static final _accent = Colors.teal.shade700;

  bool _loading = true;
  List<MediaJournalEntry> _entries = const [];
  String? _error;

  @override
  void initState() {
    super.initState();
    _load(force: false);
  }

  Future<void> _load({bool force = true}) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      // Réutilise le cache hub (15 min) sauf refresh explicite.
      final entries =
          await MediaJournalService.instance.loadFeed(force: force);
      if (!mounted) return;
      setState(() {
        _entries = entries;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = '$e';
        _loading = false;
      });
    }
  }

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

  String _kindLabel(MediaJournalKind k) => switch (k) {
        MediaJournalKind.rollingStone => 'Rolling Stone',
        MediaJournalKind.award => 'Award',
        MediaJournalKind.concert => 'Concert',
      };

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final tmOk = MediaJournalService.ticketmasterConfigured;

    return Scaffold(
      appBar: AppAppBar(
        title: 'Journal musique',
        showBackButton: true,
        actions: [
          IconButton(
            tooltip: 'Actualiser',
            onPressed: _loading ? null : () => _load(force: true),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: _loading
            ? ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                children: const [
                  SizedBox(height: 120),
                  Center(child: CircularProgressIndicator()),
                ],
              )
            : _error != null
                ? ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.all(24),
                    children: [
                      Text(_error!, style: TextStyle(color: scheme.error)),
                    ],
                  )
                : ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Text(
                          'Fil lié à ta collection : albums que tu possèdes '
                          'présents dans le Top 500 Rolling Stone, awards '
                          'Wikidata et dates de concerts — pas le classement entier.',
                          style: TextStyle(
                            fontSize: 12,
                            color: scheme.onSurfaceVariant,
                            height: 1.35,
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Text(
                          tmOk
                              ? 'Concerts : Ticketmaster Discovery. '
                                  'Songkick = partenariat payant (non utilisé).'
                              : 'Concerts : MusicBrainz (couverture limitée). '
                                  'Pour plus de dates, une clé gratuite '
                                  'Ticketmaster Discovery (developer.ticketmaster.com) '
                                  'dans .env sous TICKETMASTER_API_KEY.',
                          style: TextStyle(
                            fontSize: 12,
                            color: scheme.onSurfaceVariant,
                            height: 1.35,
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: OutlinedButton.icon(
                          onPressed: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) =>
                                  const MediaRollingStoneScreen(),
                            ),
                          ),
                          icon: const Icon(Icons.format_list_numbered_rounded),
                          label: const Text('Voir le Top 500 Rolling Stone'),
                        ),
                      ),
                      if (_entries.isEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 32),
                          child: Column(
                            children: [
                              Icon(
                                Icons.auto_stories_rounded,
                                size: 48,
                                color: _accent.withValues(alpha: 0.7),
                              ),
                              const SizedBox(height: 16),
                              Text(
                                'Rien à raconter encore',
                                style: Theme.of(context)
                                    .textTheme
                                    .titleMedium
                                    ?.copyWith(fontWeight: FontWeight.w900),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                'Ajoute des albums : on croisera Rolling Stone, '
                                'les Grammy Wikidata, et les dates Ticketmaster.',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: scheme.onSurfaceVariant,
                                  height: 1.4,
                                ),
                              ),
                            ],
                          ),
                        )
                      else
                        for (final e in _entries) ...[
                          _JournalTile(
                            entry: e,
                            icon: _icon(e.kind),
                            color: _color(e.kind),
                            kindLabel: _kindLabel(e.kind),
                            setlistUrl: e.kind == MediaJournalKind.concert &&
                                    (e.artist?.isNotEmpty ?? false)
                                ? Uri.https(
                                    'www.setlist.fm',
                                    '/search',
                                    {'query': e.artist!},
                                  ).toString()
                                : null,
                          ),
                          const SizedBox(height: 10),
                        ],
                    ],
                  ),
      ),
    );
  }
}

class _JournalTile extends StatelessWidget {
  final MediaJournalEntry entry;
  final IconData icon;
  final Color color;
  final String kindLabel;
  final String? setlistUrl;

  const _JournalTile({
    required this.entry,
    required this.icon,
    required this.color,
    required this.kindLabel,
    this.setlistUrl,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surfaceContainerLow,
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: entry.url == null
            ? null
            : () => launchUrl(
                  Uri.parse(entry.url!),
                  mode: LaunchMode.externalApplication,
                ),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (entry.imageUrl != null && entry.imageUrl!.isNotEmpty)
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: SizedBox(
                    width: 56,
                    height: 56,
                    child: BggNetworkImage(
                      url: entry.imageUrl!,
                      fit: BoxFit.cover,
                    ),
                  ),
                )
              else
                Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(icon, color: color),
                ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      kindLabel.toUpperCase(),
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.6,
                        color: color,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      entry.title,
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 14,
                      ),
                    ),
                    if (entry.subtitle != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        entry.subtitle!,
                        style: TextStyle(
                          fontSize: 12,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                    if (entry.date != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        '${entry.date!.year.toString().padLeft(4, '0')}-'
                        '${entry.date!.month.toString().padLeft(2, '0')}-'
                        '${entry.date!.day.toString().padLeft(2, '0')}',
                        style: TextStyle(
                          fontSize: 11,
                          color: scheme.outline,
                        ),
                      ),
                    ],
                    if (setlistUrl != null) ...[
                      const SizedBox(height: 6),
                      TextButton.icon(
                        onPressed: () => launchUrl(
                          Uri.parse(setlistUrl!),
                          mode: LaunchMode.externalApplication,
                        ),
                        icon: const Icon(Icons.queue_music_rounded, size: 16),
                        label: const Text('Setlist.fm'),
                        style: TextButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          foregroundColor: color,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (entry.url != null)
                Icon(Icons.open_in_new, size: 16, color: scheme.outline),
            ],
          ),
        ),
      ),
    );
  }
}
