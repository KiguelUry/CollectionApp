import 'package:flutter/material.dart';

import '../../models/boardgame_play_session.dart';
import '../../services/player_alias_service.dart';
import '../../utils/player_sheet_stats.dart';
import '../boardgame_score_grid_editor.dart' show kBoardgameColumnPalette;
import 'player_face.dart';

/// Résultat d'une partie : une étiquette par joueur (ou par équipe), à sa
/// couleur, le gagnant en premier.
class PlayResultTags extends StatelessWidget {
  final BoardgamePlaySession session;
  final Map<String, PlayerPhoto> photos;

  /// Couleur préférée par personne (nom canonique en minuscules).
  final Map<String, int> favourites;
  final ValueChanged<String>? onPlayer;

  const PlayResultTags({
    super.key,
    required this.session,
    this.photos = const {},
    this.favourites = const {},
    this.onPlayer,
  });

  static String _canonical(String n) =>
      PlayerAliasService.instance.canonical(n.trim());
  static String _key(String n) => _canonical(n).toLowerCase();

  List<({String label, List<String> members, int? score, int color, bool won})>
      _sides() {
    final s = session;
    final grid = s.scoreGrid;
    final winners = PlayerSheetStats.winnersOf(s, _key);
    final length = kBoardgameColumnPalette.length;
    final taken = <int>{};
    int pick(int? wanted, int fallback) {
      var color = (wanted ?? fallback) % length;
      for (var i = 0; i < length && taken.contains(color); i++) {
        color = (color + 1) % length;
      }
      taken.add(color);
      return color;
    }

    if (s.useTeams && grid != null && grid.hasTeams) {
      final members = <String, List<String>>{};
      for (var i = 0; i < grid.players.length; i++) {
        final team = i < grid.teams.length ? grid.teams[i]?.trim() ?? '' : '';
        final name = grid.players[i].trim();
        if (team.isEmpty || name.isEmpty) continue;
        members.putIfAbsent(team, () => []).add(_canonical(name));
      }
      final totals =
          s.trackScores && grid.hasScores ? grid.teamTotals() : const {};
      return [
        for (final (i, team) in members.entries.indexed)
          (
            label: team.key,
            members: team.value,
            score: totals[team.key],
            color: pick(grid.teamColorMap[team.key], i),
            won: team.value.any((m) => winners.contains(_key(m))),
          ),
      ];
    }

    final scores = {
      for (final e in (s.scores ?? const <String, int>{}).entries)
        _key(e.key): e.value,
    };
    final names = [
      for (final p in s.players)
        if (p.trim().isNotEmpty) p.trim(),
    ];
    return [
      for (final (i, name) in names.indexed)
        (
          label: _canonical(name),
          members: [_canonical(name)],
          score: scores[_key(name)],
          color: pick(
            favourites[_key(name)] ??
                (grid != null && i < grid.playerColors.length
                    ? grid.playerColors[i]
                    : null),
            i,
          ),
          won: winners.contains(_key(name)),
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    const gold = Color(0xFFFFC928);
    final lowest = session.winCondition.name == 'lowest';
    final sides = _sides()
      ..sort((a, b) {
        if (a.won != b.won) return a.won ? -1 : 1;
        final x = a.score ?? 0, y = b.score ?? 0;
        return lowest ? x.compareTo(y) : y.compareTo(x);
      });
    final coop = session.isCooperative && session.coopVictory != null;
    final reason = session.winReason?.trim() ?? '';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (coop)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Text(
              session.coopVictory! ? 'Victoire d’équipe' : 'Défaite d’équipe',
              style: TextStyle(
                fontWeight: FontWeight.w800,
                color: session.coopVictory! ? gold : scheme.error,
              ),
            ),
          ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final side in sides)
              () {
                final color = kBoardgameColumnPalette[side.color];
                final team =
                    side.members.length > 1 || side.label != side.members.first;
                final won = side.won && !coop;
                return Material(
                  color: color.withValues(alpha: won ? 0.32 : 0.14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: BorderSide(
                      color: won ? gold : color.withValues(alpha: 0.7),
                      width: won ? 2 : 1,
                    ),
                  ),
                  child: InkWell(
                    key: ValueKey('tag-${side.label}'),
                    borderRadius: BorderRadius.circular(12),
                    onTap: team || onPlayer == null
                        ? null
                        : () => onPlayer!(side.label),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(8, 6, 12, 6),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          for (final member in side.members)
                            Padding(
                              padding: const EdgeInsets.only(right: 4),
                              child: PlayerFace(
                                name: member,
                                photo: photos[PlayerAliasService.instance
                                    .identityFor(member)
                                    ?.id],
                                color: color,
                                size: 26,
                              ),
                            ),
                          const SizedBox(width: 2),
                          Flexible(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  side.label,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                if (team)
                                  Text(
                                    side.members.join(', '),
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: scheme.onSurfaceVariant,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          if (side.score != null) ...[
                            const SizedBox(width: 10),
                            Text(
                              '${side.score}',
                              style: const TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ],
                          if (won) ...[
                            const SizedBox(width: 6),
                            const Icon(
                              Icons.emoji_events_rounded,
                              size: 17,
                              color: gold,
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                );
              }(),
          ],
        ),
        if (reason.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              reason,
              style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
            ),
          ),
      ],
    );
  }
}
