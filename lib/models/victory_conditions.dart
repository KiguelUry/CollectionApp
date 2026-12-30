import 'dart:convert';

import 'boardgame_score_grid.dart';

/// Une façon de gagner : calculée avec les points ([rule]) ou à cocher
/// ([text]). [join] la relie à la précédente ; ET passe avant OU.
class VictoryCondition {
  final ScoreRule? rule;
  final String? text;
  final ScoreRuleJoin join;

  const VictoryCondition.points(
    ScoreRule this.rule, {
    this.join = ScoreRuleJoin.or,
  }) : text = null;

  const VictoryCondition.check(String this.text, {this.join = ScoreRuleJoin.or})
    : rule = null;

  bool get isPoints => rule != null;
  String get label => rule?.phrase ?? text!;

  VictoryCondition withJoin(ScoreRuleJoin next) => isPoints
      ? VictoryCondition.points(rule!, join: next)
      : VictoryCondition.check(text!, join: next);

  Map<String, dynamic> toJson() => {
    if (rule != null) 'rule': rule!.toJson(),
    if (text != null) 'text': text,
    'join': join.name,
  };

  static VictoryCondition? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final join = raw['join'] == 'and' ? ScoreRuleJoin.and : ScoreRuleJoin.or;
    final rule = ScoreRule.fromJson(raw['rule']);
    if (rule != null) return VictoryCondition.points(rule, join: join);
    final text = raw['text']?.toString().trim() ?? '';
    return text.isEmpty ? null : VictoryCondition.check(text, join: join);
  }

  static String encode(List<VictoryCondition> list) =>
      jsonEncode([for (final c in list) c.toJson()]);

  static List<VictoryCondition> decode(String raw) {
    try {
      return [for (final item in jsonDecode(raw) as List) ?fromJson(item)];
    } catch (_) {
      return [];
    }
  }

  /// Groupes reliés par ET, séparés par OU.
  static List<List<VictoryCondition>> groups(List<VictoryCondition> list) {
    final groups = <List<VictoryCondition>>[];
    for (final c in list) {
      if (groups.isEmpty || c.join == ScoreRuleJoin.or) {
        groups.add([c]);
      } else {
        groups.last.add(c);
      }
    }
    return groups;
  }

  /// Colonnes qui remplissent la condition à points.
  static Set<int> columnsMeeting(
    ScoreRule rule,
    BoardgameScoreGrid grid,
    List<ScoreLineSpec> lines,
  ) => grid.winningColumnIndices(
    BoardgameWinCondition.customTemplate,
    template: BoardgameScoreTemplate(lines: lines, rules: [rule]),
  );

  /// [needsTap] : une victoire « à cocher » seule est cochée, il faut toucher
  /// le gagnant. Sinon [columns] désigne ceux qu'un groupe avec des points
  /// déclare gagnants.
  static ({bool needsTap, bool hasPoints, Set<int> columns}) evaluate(
    List<VictoryCondition> list,
    Set<String> checked,
    BoardgameScoreGrid grid,
    List<ScoreLineSpec> lines,
  ) {
    final hasPoints = list.any((c) => c.isPoints);
    final columns = <int>{};
    for (final group in groups(list)) {
      final texts = group.where((c) => !c.isPoints);
      if (texts.any((c) => !checked.contains(c.text))) continue;
      final rules = group.where((c) => c.isPoints).toList();
      if (rules.isEmpty) {
        return (needsTap: true, hasPoints: hasPoints, columns: const {});
      }
      var met = columnsMeeting(rules.first.rule!, grid, lines);
      for (final c in rules.skip(1)) {
        met = met.intersection(columnsMeeting(c.rule!, grid, lines));
      }
      columns.addAll(met);
    }
    return (needsTap: false, hasPoints: hasPoints, columns: columns);
  }
}
