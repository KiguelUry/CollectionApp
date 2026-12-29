import 'package:flutter/material.dart';

import '../models/boardgame_play_session.dart';
import '../services/player_alias_service.dart';
import '../utils/boardgame_play_stats.dart';
import 'boardgame_ranking_detail_screen.dart';

String _rankEmoji(int rank) {
  return switch (rank) {
    1 => '🥇',
    2 => '🥈',
    3 => '🥉',
    4 => '🍫',
    _ => '',
  };
}

/// Classement, podium et statistiques matricielles pour un jeu.
class BoardgameRankingPanel extends StatelessWidget {
  final List<BoardgamePlaySession> sessions;
  /// Titres de jeux alignés sur [sessions] (historique global multi-jeux).
  final List<String?>? gameTitles;
  final void Function(int sessionIndex)? onOpenSession;

  /// Ouvre la fiche d'un joueur depuis la liste du podium.
  final ValueChanged<String>? onPlayer;

  const BoardgameRankingPanel({
    this.onPlayer,
    super.key,
    required this.sessions,
    this.gameTitles,
    this.onOpenSession,
  });

  void _openDetail(
    BuildContext context,
    RankingDetailMode mode,
    BoardgameRankingStats stats,
  ) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => BoardgameRankingDetailScreen(
          mode: mode,
          stats: stats,
          sessions: sessions,
          onOpenSession: onOpenSession,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final stats = BoardgameRankingStats.fromSessions(
      sessions,
      gameTitles: gameTitles,
      resolveName: PlayerAliasService.instance.canonical,
    );
    final scheme = Theme.of(context).colorScheme;

    if (sessions.isEmpty) {
      return Text(
        'Joue quelques parties pour voir le classement.',
        style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (stats.podiumSlots.isNotEmpty) ...[
          _PodiumBlock(stats: stats, onPlayer: onPlayer),
          const SizedBox(height: 16),
        ],
        if (stats.topDuos.isNotEmpty) ...[
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: scheme.primaryContainer.withValues(alpha: 0.25),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: scheme.primary.withValues(alpha: 0.25),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Duos de choc',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: scheme.primary,
                  ),
                ),
                const SizedBox(height: 6),
                ...stats.topDuos.take(3).map(
                      (d) => Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: Text(
                          '${d.label} — ${d.winsTogether} victoire${d.winsTogether > 1 ? 's' : ''} ensemble',
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                    ),
              ],
            ),
          ),
          const SizedBox(height: 16),
        ],
        _StatBlock(
          title: 'Vue globale des parties',
          subtitle: 'Matrice joueurs × parties — tape pour agrandir',
          children: [
            Text(
              '${stats.globalMatrix.players.length} joueur(s) · ${stats.globalMatrix.sessionLabels.length} partie(s)',
              style: const TextStyle(fontSize: 12),
            ),
          ],
          onTap: () => _openDetail(
            context,
            RankingDetailMode.global,
            stats,
          ),
        ),
        const SizedBox(height: 12),
        _StatBlock(
          title: 'Meilleurs scores',
          subtitle: 'Tape pour voir toute la liste',
          children: stats.allScores.take(5).toList().asMap().entries.map((e) {
            final rank = BoardgameRankingStats.displayRankForScore(
              stats.allScores,
              e.key,
            );
            final game = e.value.gameTitle;
            final gameSuffix =
                game != null && game.isNotEmpty ? ' · $game' : '';
            return Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(
                '${_rankEmoji(rank)} ${e.value.player} — ${e.value.score} pts$gameSuffix',
                style: const TextStyle(fontSize: 13),
              ),
            );
          }),
          onTap: () => _openDetail(
            context,
            RankingDetailMode.scores,
            stats,
          ),
        ),
        const SizedBox(height: 12),
        _StatBlock(
          title: 'Meilleures moyennes',
          subtitle: 'Tape pour voir toute la liste',
          children: stats.allAverages.take(5).toList().asMap().entries.map((e) {
            final rank = BoardgameRankingStats.displayRankForAverage(
              stats.allAverages,
              e.key,
            );
            return Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(
                '${_rankEmoji(rank)} ${e.value.player} — ${e.value.average.toStringAsFixed(1)} pts (${e.value.games} partie${e.value.games > 1 ? 's' : ''})',
                style: const TextStyle(fontSize: 13),
              ),
            );
          }),
          onTap: () => _openDetail(
            context,
            RankingDetailMode.averages,
            stats,
          ),
        ),
        const SizedBox(height: 12),
        _StatBlock(
          title: 'Nombre de victoires',
          subtitle: 'Tape pour voir toute la liste',
          children: stats.winPodium.take(5).toList().asMap().entries.map((e) {
            final rank = BoardgameRankingStats.displayRankForWinPodium(
              stats.winPodium,
              e.key,
            );
            return Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(
                '${_rankEmoji(rank)} ${e.value.name} — ${e.value.wins} victoire${e.value.wins > 1 ? 's' : ''}',
                style: const TextStyle(fontSize: 13),
              ),
            );
          }),
          onTap: () => _openDetail(
            context,
            RankingDetailMode.wins,
            stats,
          ),
        ),
        const SizedBox(height: 12),
        _StatBlock(
          title: 'Dernières places',
          subtitle: 'Tape pour voir toute la liste',
          children: () {
            final sorted = stats.lastPlaceByPlayer.entries.toList()
              ..sort((a, b) => b.value.compareTo(a.value));
            return sorted.take(5).toList().asMap().entries.map((e) {
              final rank = BoardgameRankingStats.displayRankForWinPodium(
                sorted
                    .map(
                      (x) => BoardgameWinHighlight(
                        name: x.key,
                        wins: x.value,
                      ),
                    )
                    .toList(),
                e.key,
              );
              return Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(
                  '${_rankEmoji(rank)} ${e.value.key} — ${e.value.value} fois',
                  style: const TextStyle(fontSize: 13),
                ),
              );
            });
          }(),
          onTap: () => _openDetail(
            context,
            RankingDetailMode.lastPlaces,
            stats,
          ),
        ),
      ],
    );
  }
}

class _StatBlock extends StatelessWidget {
  final String title;
  final String subtitle;
  final Iterable<Widget> children;
  final VoidCallback onTap;

  const _StatBlock({
    required this.title,
    required this.subtitle,
    required this.children,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final list = children.toList();
    return Material(
      color: scheme.surfaceContainerHighest.withValues(alpha: 0.35),
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      title,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: scheme.onSurface,
                      ),
                    ),
                  ),
                  Icon(Icons.open_in_full, size: 16, color: scheme.primary),
                ],
              ),
              Text(
                subtitle,
                style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant),
              ),
              if (list.isNotEmpty) ...[
                const SizedBox(height: 8),
                ...list,
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _PodiumBlock extends StatefulWidget {
  final BoardgameRankingStats stats;
  final ValueChanged<String>? onPlayer;

  const _PodiumBlock({required this.stats, this.onPlayer});

  @override
  State<_PodiumBlock> createState() => _PodiumBlockState();
}

class _PodiumBlockState extends State<_PodiumBlock> {
  bool _percent = false;

  double _rate(BoardgameWinHighlight w) =>
      w.gamesPlayed == 0 ? 0 : w.wins / w.gamesPlayed;

  int _rankByRate(List<BoardgameWinHighlight> ranked, int index) {
    var rank = 1;
    for (var i = 0; i < index; i++) {
      if (_rate(ranked[i]) != _rate(ranked[i + 1])) rank = i + 2;
    }
    return rank;
  }

  List<BoardgamePodiumSlot> _slotsByRate(List<BoardgameWinHighlight> ranked) {
    final slots = <BoardgamePodiumSlot>[];
    var i = 0;
    var nextRank = 1;
    while (i < ranked.length && nextRank <= 3 && slots.length < 3) {
      final group = <BoardgameWinHighlight>[ranked[i]];
      i++;
      while (i < ranked.length && _rate(ranked[i]) == _rate(group.first)) {
        group.add(ranked[i]);
        i++;
      }
      slots.add(BoardgamePodiumSlot(rank: nextRank, players: group));
      nextRank = i + 1;
    }
    return slots;
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final stats = widget.stats;
    String line(BoardgameWinHighlight w) {
      if (_percent) {
        final rate = w.gamesPlayed == 0
            ? 0
            : ((w.wins / w.gamesPlayed) * 100).round();
        return '$rate % · ${w.gamesPlayed} partie${w.gamesPlayed > 1 ? 's' : ''}';
      }
      return '${w.wins} victoire${w.wins > 1 ? 's' : ''} · ${w.gamesPlayed} partie${w.gamesPlayed > 1 ? 's' : ''}';
    }

    final ranked = [...stats.winPodium];
    if (_percent) {
      ranked.sort((a, b) {
        final ar = a.gamesPlayed == 0 ? 0.0 : a.wins / a.gamesPlayed;
        final br = b.gamesPlayed == 0 ? 0.0 : b.wins / b.gamesPlayed;
        final byRate = br.compareTo(ar);
        if (byRate != 0) return byRate;
        final byGames = b.gamesPlayed.compareTo(a.gamesPlayed);
        if (byGames != 0) return byGames;
        return a.name.toLowerCase().compareTo(b.name.toLowerCase());
      });
    }
    final slots = _percent ? _slotsByRate(ranked) : stats.podiumSlots;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Text(
              'Podium',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: scheme.primary,
              ),
            ),
            const Spacer(),
            SegmentedButton<bool>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(value: false, label: Text('🏆')),
                ButtonSegment(value: true, label: Text('%')),
              ],
              selected: {_percent},
              onSelectionChanged: (value) =>
                  setState(() => _percent = value.first),
            ),
          ],
        ),
        const SizedBox(height: 10),
        _PodiumRow(slots: slots, percent: _percent),
        const SizedBox(height: 8),
        ...ranked.take(8).toList().asMap().entries.map((e) {
          final w = e.value;
          final rank = _percent
              ? _rankByRate(ranked, e.key)
              : BoardgameRankingStats.displayRankForWinPodium(
                  stats.winPodium,
                  e.key,
                );
          final text = Text(
            '${_rankEmoji(rank)} ${w.name} — ${line(w)}',
            style: const TextStyle(fontSize: 12),
          );
          final open = widget.onPlayer;
          if (open == null) {
            return Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: text,
            );
          }
          return InkWell(
            key: ValueKey('player-row-${w.name}'),
            borderRadius: BorderRadius.circular(8),
            onTap: () => open(w.name),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 7),
              child: Row(
                children: [
                  Expanded(child: text),
                  const Icon(Icons.chevron_right_rounded, size: 16),
                ],
              ),
            ),
          );
        }),
      ],
    );
  }
}

class _PodiumRow extends StatelessWidget {
  final List<BoardgamePodiumSlot> slots;
  final bool percent;

  const _PodiumRow({required this.slots, this.percent = false});

  Color _medalColor(int rank) => switch (rank) {
        1 => const Color(0xFFFFD700),
        2 => const Color(0xFFC0C0C0),
        3 => const Color(0xFFCD7F32),
        _ => Colors.grey,
      };

  @override
  Widget build(BuildContext context) {
    BoardgamePodiumSlot? slotFor(int rank) {
      for (final s in slots) {
        if (s.rank == rank) return s;
      }
      return null;
    }

    final silver = slotFor(2);
    final gold = slotFor(1);
    final bronze = slotFor(3);

    Widget buildSlot(BoardgamePodiumSlot slot) {
      final medal = _medalColor(slot.rank);
      final height = slot.rank == 1 ? 96.0 : slot.rank == 2 ? 72.0 : 56.0;
      final width = slot.players.length > 1 ? 120.0 : 76.0;
      final names = slot.players.map((p) => p.name).join(' & ');
      final wins = slot.players.first.wins;
      final games = slot.players.first.gamesPlayed;

      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.emoji_events, color: medal, size: 22),
            const SizedBox(height: 4),
            Container(
              width: width,
              height: height,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: medal.withValues(alpha: 0.25),
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(8),
                ),
                border: Border.all(color: medal.withValues(alpha: 0.6)),
              ),
              child: Text(
                percent
                    ? '${games == 0 ? 0 : ((wins / games) * 100).round()} %'
                    : '$wins',
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 18,
                ),
              ),
            ),
            const SizedBox(height: 4),
            SizedBox(
              width: width + 8,
              child: Text(
                names,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            Text(
              '$games partie${games > 1 ? 's' : ''}',
              style: TextStyle(fontSize: 10, color: Colors.grey.shade600),
            ),
          ],
        ),
      );
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (silver != null) buildSlot(silver) else const SizedBox(width: 88),
        if (gold != null) buildSlot(gold) else const SizedBox(width: 88),
        if (bronze != null) buildSlot(bronze) else const SizedBox(width: 88),
      ],
    );
  }
}
