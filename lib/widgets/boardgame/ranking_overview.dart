import 'package:flutter/material.dart';

import '../../models/boardgame_play_session.dart';
import '../../services/player_alias_service.dart';
import '../../utils/boardgame_play_stats.dart';
import '../../utils/player_sheet_stats.dart';
import '../boardgame_ranking_detail_screen.dart';
import '../boardgame_score_grid_editor.dart' show kBoardgameColumnPalette;
import 'player_face.dart';

typedef _Row = ({String name, int games, int wins, Color color});

/// Classement lisible de l'essai 2.0 : podium, puis une ligne par joueur.
class RankingOverview extends StatefulWidget {
  final List<BoardgamePlaySession> sessions;
  final List<String> gameTitles;
  final Map<String, PlayerPhoto> photos;
  final Map<String, int> favourites;
  final ValueChanged<String> onPlayer;
  final void Function(int sessionIndex)? onOpenSession;

  const RankingOverview({
    super.key,
    required this.sessions,
    required this.gameTitles,
    required this.onPlayer,
    this.photos = const {},
    this.favourites = const {},
    this.onOpenSession,
  });

  @override
  State<RankingOverview> createState() => _RankingOverviewState();
}

class _RankingOverviewState extends State<RankingOverview> {
  bool _byRate = false;

  static String _canonical(String n) =>
      PlayerAliasService.instance.canonical(n.trim());

  List<_Row> _rows() {
    final games = <String, int>{};
    final wins = <String, int>{};
    final names = <String, String>{};
    String key(String n) => _canonical(n).toLowerCase();
    for (final s in widget.sessions) {
      final winners = PlayerSheetStats.winnersOf(s, key);
      for (final player in {
        for (final p in s.players)
          if (p.trim().isNotEmpty) key(p): _canonical(p),
      }.entries) {
        names[player.key] = player.value;
        games[player.key] = (games[player.key] ?? 0) + 1;
        if (winners.contains(player.key)) {
          wins[player.key] = (wins[player.key] ?? 0) + 1;
        }
      }
    }
    double rate(String k) => (wins[k] ?? 0) / games[k]!;
    final keys = names.keys.toList()
      ..sort((a, b) {
        final first = _byRate
            ? rate(b).compareTo(rate(a))
            : (wins[b] ?? 0).compareTo(wins[a] ?? 0);
        if (first != 0) return first;
        final second = _byRate
            ? games[b]!.compareTo(games[a]!)
            : rate(b).compareTo(rate(a));
        return second != 0 ? second : a.compareTo(b);
      });
    return [
      for (final (i, k) in keys.indexed)
        (
          name: names[k]!,
          games: games[k]!,
          wins: wins[k] ?? 0,
          color:
              kBoardgameColumnPalette[(widget.favourites[k] ?? i) %
                  kBoardgameColumnPalette.length],
        ),
    ];
  }

  Widget _face(_Row row, double size) => PlayerFace(
    name: row.name,
    photo: widget.photos[PlayerAliasService.instance.identityFor(row.name)?.id],
    color: row.color,
    size: size,
  );

  String _score(_Row r) =>
      _byRate ? '${(r.wins * 100 / r.games).round()} %' : '${r.wins}';

  Widget _podium(List<_Row> rows) {
    const gold = Color(0xFFFFD700);
    Widget step(int place) {
      if (place >= rows.length) return const Expanded(child: SizedBox());
      final row = rows[place];
      final medal = const [gold, Color(0xFFC0C0C0), Color(0xFFCD7F32)][place];
      return Expanded(
        child: InkWell(
          onTap: () => widget.onPlayer(row.name),
          borderRadius: BorderRadius.circular(14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _face(row, place == 0 ? 64 : 48),
              const SizedBox(height: 6),
              Text(
                row.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 6),
              Container(
                height: const [92.0, 68.0, 52.0][place],
                margin: const EdgeInsets.symmetric(horizontal: 4),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: medal.withValues(alpha: 0.22),
                  border: Border.all(color: medal.withValues(alpha: 0.7)),
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(12),
                  ),
                ),
                child: FittedBox(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        _score(row),
                        style: const TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      Text(
                        _byRate
                            ? 'de victoires'
                            : 'victoire${row.wins > 1 ? 's' : ''}',
                        style: const TextStyle(fontSize: 11),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [step(1), step(0), step(2)],
    );
  }

  Widget _line(int place, _Row row) {
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      key: ValueKey('player-row-${row.name}'),
      borderRadius: BorderRadius.circular(12),
      onTap: () => widget.onPlayer(row.name),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
        child: Row(
          children: [
            SizedBox(
              width: 24,
              child: Text(
                '${place + 1}',
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
            _face(row, 34),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    row.name,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 4),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      minHeight: 7,
                      value: row.wins / row.games,
                      color: row.color,
                      backgroundColor: scheme.surfaceContainerHighest,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${row.wins} victoire${row.wins > 1 ? 's' : ''} sur '
                    '${row.games} partie${row.games > 1 ? 's' : ''}',
                    style: TextStyle(
                      fontSize: 12,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded, size: 18),
          ],
        ),
      ),
    );
  }

  Widget _block(String title, String help, List<Widget> children) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      margin: const EdgeInsets.only(top: 12),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
            Text(
              help,
              style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
            ),
            const SizedBox(height: 8),
            ...children,
          ],
        ),
      ),
    );
  }

  Widget _pair(String left, String right) => Padding(
    padding: const EdgeInsets.only(bottom: 4),
    child: Row(
      children: [
        Expanded(child: Text(left)),
        Text(right, style: const TextStyle(fontWeight: FontWeight.w800)),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final rows = _rows();
    if (rows.isEmpty) return const Text('Aucune partie avec ces filtres.');
    final stats = BoardgameRankingStats.fromSessions(
      widget.sessions,
      gameTitles: widget.gameTitles,
      resolveName: PlayerAliasService.instance.canonical,
    );
    // Les barèmes changent d'un jeu à l'autre : pas de points mélangés.
    final oneGame = widget.gameTitles.toSet().length == 1;
    final last = stats.lastPlaceByPlayer.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: SegmentedButton<bool>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(value: false, label: Text('Victoires')),
                  ButtonSegment(value: true, label: Text('% de victoires')),
                ],
                selected: {_byRate},
                onSelectionChanged: (s) => setState(() => _byRate = s.first),
              ),
            ),
            const SizedBox(height: 14),
            _podium(rows),
            const SizedBox(height: 10),
            for (final (i, row) in rows.indexed) _line(i, row),
            if (oneGame && stats.allScores.isNotEmpty) ...[
              _block('Records', 'Les meilleurs scores sur ce jeu', [
                for (final s in stats.allScores.take(5))
                  _pair(s.player, '${s.score} points'),
              ]),
              _block('Moyennes', 'Points marqués en moyenne sur ce jeu', [
                for (final a in stats.allAverages.take(5))
                  _pair(a.player, a.average.toStringAsFixed(1)),
              ]),
            ] else if (!oneGame)
              _block(
                'Records et moyennes',
                'Chaque jeu a son barème : choisis un jeu (icône à droite de la '
                    'recherche) pour les voir.',
                const [],
              ),
            if (stats.topDuos.isNotEmpty)
              _block('Duos', 'Ceux qui gagnent le plus en équipe', [
                for (final d in stats.topDuos.take(3))
                  _pair(
                    d.label,
                    '${d.winsTogether} victoire${d.winsTogether > 1 ? 's' : ''}',
                  ),
              ]),
            if (last.isNotEmpty)
              _block('Dernières places', 'Le nombre de fois fini dernier', [
                for (final e in last.take(5)) _pair(e.key, '${e.value} fois'),
              ]),
            const SizedBox(height: 8),
            TextButton.icon(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => BoardgameRankingDetailScreen(
                    mode: RankingDetailMode.global,
                    stats: stats,
                    sessions: widget.sessions,
                    onOpenSession: widget.onOpenSession,
                  ),
                ),
              ),
              icon: const Icon(Icons.table_chart_outlined),
              label: const Text('Tout le détail, partie par partie'),
            ),
          ],
        ),
      ),
    );
  }
}
