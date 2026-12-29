import 'package:collection_app/models/boardgame_play_session.dart';
import 'package:collection_app/utils/player_sheet_stats.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  BoardgamePlaySession play(String winner, Map<String, int> scores) =>
      BoardgamePlaySession.fromJson({
        'date': '2026-11-01',
        'players': scores.keys.toList(),
        'winner': winner,
        'scores': scores,
      });

  test('fiche : jeu favori, record, bête noire et victime', () {
    final stats = PlayerSheetStats.of(
      'Kiki',
      [
        (title: 'Zenith', session: play('Kiki', {'Kiki': 9, 'Maman': 3})),
        (title: 'Zenith', session: play('Kiki', {'Kiki': 5, 'Maman': 4})),
        (title: 'Faraway', session: play('ghi', {'Kiki': 40, 'ghi': 50})),
        (title: 'Autre', session: play('ghi', {'ghi': 1, 'Maman': 0})),
      ],
      (n) => n,
    );
    expect(stats.games, 3);
    expect(stats.wins, 2);
    expect(stats.favouriteGame, 'Zenith');
    expect(stats.best, (score: 40, game: 'Faraway'));
    expect(stats.nemesis, (name: 'ghi', count: 1));
    expect(stats.victim, (name: 'Maman', count: 2));
  });
}
