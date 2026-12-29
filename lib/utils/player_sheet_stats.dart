import '../models/boardgame_play_session.dart';

/// Chiffres d'un joueur pour sa fiche.
class PlayerSheetStats {
  final int games;
  final int wins;
  final String? favouriteGame;
  final int favouriteCount;
  final ({int score, String game})? best;

  /// Celui qui gagne le plus quand vous jouez ensemble.
  final ({String name, int count})? nemesis;

  /// Celui que tu bats le plus souvent.
  final ({String name, int count})? victim;

  const PlayerSheetStats({
    required this.games,
    required this.wins,
    required this.favouriteGame,
    required this.favouriteCount,
    required this.best,
    required this.nemesis,
    required this.victim,
  });

  static PlayerSheetStats of(
    String player,
    List<({String title, BoardgamePlaySession session})> plays,
    String Function(String) canonical,
  ) {
    String key(String n) => canonical(n.trim()).toLowerCase();
    final me = key(player);
    var games = 0, wins = 0;
    final byGame = <String, int>{};
    ({int score, String game})? best;
    final beatenBy = <String, int>{};
    final beaten = <String, int>{};

    for (final play in plays) {
      final s = play.session;
      final people = {
        for (final p in s.players)
          if (p.trim().isNotEmpty) key(p): canonical(p.trim()),
      };
      if (!people.containsKey(me)) continue;
      games++;
      byGame[play.title] = (byGame[play.title] ?? 0) + 1;

      for (final entry in (s.scores ?? const <String, int>{}).entries) {
        if (key(entry.key) != me) continue;
        if (best == null || entry.value > best.score) {
          best = (score: entry.value, game: play.title);
        }
      }

      final winners = winnersOf(s, key);
      if (winners.contains(me)) wins++;
      for (final other in people.keys) {
        if (other == me) continue;
        final iWon = winners.contains(me), theyWon = winners.contains(other);
        if (theyWon && !iWon) {
          beatenBy[people[other]!] = (beatenBy[people[other]!] ?? 0) + 1;
        }
        if (iWon && !theyWon) {
          beaten[people[other]!] = (beaten[people[other]!] ?? 0) + 1;
        }
      }
    }

    ({String name, int count})? top(Map<String, int> map) {
      if (map.isEmpty) return null;
      final e = map.entries.reduce((a, b) => b.value > a.value ? b : a);
      return (name: e.key, count: e.value);
    }

    final favourite = top(byGame);
    return PlayerSheetStats(
      games: games,
      wins: wins,
      favouriteGame: favourite?.name,
      favouriteCount: favourite?.count ?? 0,
      best: best,
      nemesis: top(beatenBy),
      victim: top(beaten),
    );
  }

  /// Gagnants d’une partie (clés), équipes dépliées en joueurs.
  static Set<String> winnersOf(
    BoardgamePlaySession s,
    String Function(String) key,
  ) {
    if (s.isCooperative && s.coopVictory != null) {
      return s.coopVictory! ? {for (final p in s.players) key(p)} : const {};
    }
    final winner = s.effectiveWinner?.trim() ?? '';
    if (winner.isEmpty) return const {};
    final grid = s.scoreGrid;
    final names = <String>{};
    for (final part in winner.split('&')) {
      final label = part.trim();
      var team = false;
      if (grid != null) {
        for (var i = 0; i < grid.players.length; i++) {
          if (i < grid.teams.length && grid.teams[i]?.trim() == label) {
            names.add(key(grid.players[i]));
            team = true;
          }
        }
      }
      if (!team && label.isNotEmpty) names.add(key(label));
    }
    return names;
  }
}
