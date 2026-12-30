import 'package:flutter/material.dart';

import '../../models/boardgame_score_grid.dart';
import '../../models/victory_conditions.dart';

/// Détail d'une condition, ouvert sur place (création ou modification).
class ConditionEditor extends StatefulWidget {
  final VictoryCondition? initial;

  /// La première condition n'a pas de lien avec une précédente.
  final bool first;

  /// Sans grille de points, seules les conditions « à cocher » existent.
  final bool allowPoints;
  final List<String> lines;
  final ValueChanged<VictoryCondition> onSave;
  final VoidCallback onCancel;
  final VoidCallback? onDelete;

  const ConditionEditor({
    super.key,
    required this.initial,
    required this.first,
    required this.allowPoints,
    required this.lines,
    required this.onSave,
    required this.onCancel,
    this.onDelete,
  });

  @override
  State<ConditionEditor> createState() => _ConditionEditorState();
}

class _ConditionEditorState extends State<ConditionEditor> {
  late bool _points = widget.allowPoints && (widget.initial?.isPoints ?? true);
  late ScoreRuleJoin _join = widget.initial?.join ?? ScoreRuleJoin.or;
  late ScoreRuleTarget _target =
      widget.initial?.rule?.target ?? ScoreRuleTarget.total;
  late ScoreRuleOp _op = widget.initial?.rule?.op ?? ScoreRuleOp.gte;
  late ScoreRuleOp _cellOp = widget.initial?.rule?.cellOp ?? ScoreRuleOp.gte;
  late String? _line = widget.initial?.rule?.lineName;
  late final _value = TextEditingController(
    text: '${widget.initial?.rule?.value ?? ''}',
  );
  late final _cellValue = TextEditingController(
    text: '${widget.initial?.rule?.cellValue ?? 1}',
  );
  late final _text = TextEditingController(text: widget.initial?.text ?? '');
  String? _error;

  @override
  void dispose() {
    _value.dispose();
    _cellValue.dispose();
    _text.dispose();
    super.dispose();
  }

  static const _words = {
    ScoreRuleOp.gte: 'au moins (≥)',
    ScoreRuleOp.eq: 'exactement (=)',
    ScoreRuleOp.lte: 'au plus (≤)',
    ScoreRuleOp.gt: 'plus de (>)',
    ScoreRuleOp.lt: 'moins de (<)',
    ScoreRuleOp.highest: 'le plus haut',
    ScoreRuleOp.lowest: 'le plus bas',
  };

  static const _targets = {
    ScoreRuleTarget.total: 'Le score total',
    ScoreRuleTarget.anyLine: 'Au moins une catégorie',
    ScoreRuleTarget.filledLineCount: 'Plusieurs catégories différentes',
    ScoreRuleTarget.everyLine: 'Chaque catégorie',
    ScoreRuleTarget.weakestLine: 'La catégorie la plus faible',
    ScoreRuleTarget.namedLine: 'Une catégorie précise',
    ScoreRuleTarget.leadGap: 'L’écart avec le 2e',
  };

  bool get _count => _target == ScoreRuleTarget.filledLineCount;
  bool get _needsValue =>
      _op != ScoreRuleOp.highest && _op != ScoreRuleOp.lowest;

  void _save() {
    if (!_points) {
      final text = _text.text.trim();
      if (text.isEmpty) {
        setState(() => _error = 'Écris la condition.');
        return;
      }
      widget.onSave(VictoryCondition.check(text, join: _join));
      return;
    }
    final value = int.tryParse(_value.text.trim());
    if (_needsValue && value == null) {
      setState(() => _error = 'Indique un nombre.');
      return;
    }
    if (_target == ScoreRuleTarget.namedLine && _line == null) {
      setState(() => _error = 'Choisis la catégorie.');
      return;
    }
    widget.onSave(
      VictoryCondition.points(
        ScoreRule(
          target: _target,
          op: _op,
          value: _needsValue ? value : null,
          lineName: _target == ScoreRuleTarget.namedLine ? _line : null,
          cellOp: _count ? _cellOp : null,
          cellValue: _count ? int.tryParse(_cellValue.text.trim()) ?? 1 : null,
        ),
        join: _join,
      ),
    );
  }

  Widget _number(TextEditingController controller, String label) => SizedBox(
    width: 110,
    child: TextField(
      controller: controller,
      keyboardType: TextInputType.number,
      decoration: InputDecoration(labelText: label, isDense: true),
      onSubmitted: (_) => _save(),
    ),
  );

  Widget _drop<T>(T value, Map<T, String> items, ValueChanged<T> onChanged) =>
      DropdownButton<T>(
        value: value,
        isDense: true,
        items: [
          for (final e in items.entries)
            DropdownMenuItem(value: e.key, child: Text(e.value)),
        ],
        onChanged: (v) {
          if (v != null) setState(() => onChanged(v));
        },
      );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 6),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!widget.first) ...[
              const Text('Par rapport à la condition précédente'),
              const SizedBox(height: 6),
              SegmentedButton<ScoreRuleJoin>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(
                    value: ScoreRuleJoin.or,
                    label: Text('OU (une suffit)'),
                  ),
                  ButtonSegment(
                    value: ScoreRuleJoin.and,
                    label: Text('ET (les deux)'),
                  ),
                ],
                selected: {_join},
                onSelectionChanged: (s) => setState(() => _join = s.first),
              ),
              const SizedBox(height: 10),
            ],
            if (widget.allowPoints) ...[
              SegmentedButton<bool>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(value: true, label: Text('Avec les points')),
                  ButtonSegment(value: false, label: Text('À cocher')),
                ],
                selected: {_points},
                onSelectionChanged: (s) => setState(() {
                  _points = s.first;
                  _error = null;
                }),
              ),
              const SizedBox(height: 10),
            ],
            if (!_points)
              TextField(
                controller: _text,
                autofocus: widget.initial == null,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'La condition (ex. Conquête)',
                ),
                onSubmitted: (_) => _save(),
              )
            else
              Wrap(
                spacing: 10,
                runSpacing: 10,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  _drop(_target, _targets, (v) => _target = v),
                  if (_target == ScoreRuleTarget.namedLine)
                    DropdownButton<String>(
                      value: widget.lines.contains(_line) ? _line : null,
                      hint: const Text('Catégorie'),
                      isDense: true,
                      items: [
                        for (final line in widget.lines)
                          DropdownMenuItem(value: line, child: Text(line)),
                      ],
                      onChanged: (v) => setState(() => _line = v),
                    ),
                  _drop(_op, _words, (v) => _op = v),
                  if (_needsValue)
                    _number(_value, _count ? 'Combien' : 'Points'),
                  if (_count) ...[
                    const Text('catégories qui ont chacune'),
                    _drop(_cellOp, {
                      for (final e in _words.entries)
                        if (e.key != ScoreRuleOp.highest &&
                            e.key != ScoreRuleOp.lowest)
                          e.key: e.value,
                    }, (v) => _cellOp = v),
                    _number(_cellValue, 'Points'),
                  ],
                ],
              ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  _error!,
                  style: TextStyle(color: theme.colorScheme.error),
                ),
              ),
            const SizedBox(height: 10),
            Row(
              children: [
                if (widget.onDelete != null)
                  IconButton(
                    tooltip: 'Supprimer la condition',
                    onPressed: widget.onDelete,
                    icon: const Icon(Icons.delete_outline),
                  ),
                const Spacer(),
                TextButton(
                  onPressed: widget.onCancel,
                  child: const Text('Annuler'),
                ),
                const SizedBox(width: 6),
                FilledButton(onPressed: _save, child: const Text('Valider')),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
