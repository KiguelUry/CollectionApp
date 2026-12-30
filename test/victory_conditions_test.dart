import 'package:collection_app/models/boardgame_score_grid.dart';
import 'package:collection_app/models/victory_conditions.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const grid = BoardgameScoreGrid(
    players: ['Kiki', 'Maman'],
    teams: [null, null],
    rounds: [
      BoardgameScoreRound(label: 'Villes', scores: [12, 4]),
    ],
  );
  const lines = [ScoreLineSpec('Villes')];
  const rule = ScoreRule(
    target: ScoreRuleTarget.total,
    op: ScoreRuleOp.gte,
    value: 10,
  );
  const points = VictoryCondition.points(rule);

  test('OU : une condition à points remplie désigne le gagnant', () {
    final result = VictoryCondition.evaluate(
      [points, const VictoryCondition.check('Conquête')],
      {},
      grid,
      lines,
    );
    expect(result.needsTap, isFalse);
    expect(result.columns, {0});
  });

  test('une victoire à cocher seule demande de toucher le gagnant', () {
    final result = VictoryCondition.evaluate(
      [points, const VictoryCondition.check('Conquête')],
      {'Conquête'},
      grid,
      lines,
    );
    expect(result.needsTap, isTrue);
  });

  test('ET : les points ne suffisent pas sans la case cochée', () {
    const list = [
      points,
      VictoryCondition.check('Château', join: ScoreRuleJoin.and),
    ];
    expect(VictoryCondition.evaluate(list, {}, grid, lines).columns, isEmpty);
    final checked = VictoryCondition.evaluate(list, {'Château'}, grid, lines);
    expect(checked.needsTap, isFalse);
    expect(checked.columns, {0});
    // Sans la case, personne à couronner dans la grille.
    expect(VictoryCondition.evaluate(list, {}, grid, lines).needsTap, isFalse);
  });

  test('les conditions survivent à l’enregistrement', () {
    final back = VictoryCondition.decode(
      VictoryCondition.encode([
        points,
        const VictoryCondition.check('Conquête', join: ScoreRuleJoin.and),
      ]),
    );
    expect(back.map((c) => c.label), [rule.phrase, 'Conquête']);
    expect(back.last.join, ScoreRuleJoin.and);
  });
}
