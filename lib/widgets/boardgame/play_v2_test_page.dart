import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../models/boardgame_play_session.dart';
import '../../models/boardgame_score_grid.dart';
import '../../models/collection_item.dart';
import '../../utils/boardgame_past_players.dart';
import '../boardgame_score_grid_editor.dart';
import '../play_versus_scene.dart';

/// Essai du nouvel écran de partie. **N'écrit jamais dans la base** : seules les
/// « façons de gagner » ajoutées ici sont gardées sur l'appareil.
class PlayV2TestPage extends StatefulWidget {
  final CollectionItem item;

  /// Ancienne partie rechargée pour vérifier qu'elle s'affiche bien.
  final BoardgamePlaySession? initial;

  const PlayV2TestPage({super.key, required this.item, this.initial});

  @override
  State<PlayV2TestPage> createState() => _PlayV2TestPageState();
}

/// Motifs rédigés automatiquement : pas des façons de gagner.
final _autoReason = RegExp(r'pts|points|score|objectif|seuil', caseSensitive: false);

class _PlayV2TestPageState extends State<PlayV2TestPage> {
  var _gridKey = GlobalKey<BoardgameScoreGridEditorState>();
  late final List<BoardgamePlaySession> _sessions =
      parseBoardgamePlays(widget.item.metadata);
  late final List<NamedScorePreset> _presets =
      NamedScorePreset.listFrom(widget.item.metadata);
  late BoardgameScoreGrid _grid;
  late BoardgameConfrontationType _confrontation;
  late BoardgameWinCondition _win;
  late BoardgameScoreTemplate _template;
  String? _presetName;
  late DateTime _date;
  final _notes = TextEditingController();
  final _target = TextEditingController();
  List<String> _ways = [];
  String? _way;
  String? _forcedWinner;
  bool? _coopWon;

  String get _waysKey => 'parties_v2_ways_${widget.item.id}';
  bool get _isCoop => _confrontation == BoardgameConfrontationType.cooperative;
  bool get _scored => _win != BoardgameWinCondition.noScore;
  bool get _useTeams =>
      _confrontation == BoardgameConfrontationType.teams ||
      _confrontation == BoardgameConfrontationType.oneVsAll;
  bool get _needsTarget =>
      _win == BoardgameWinCondition.exactTarget ||
      _win == BoardgameWinCondition.minimumThreshold;

  @override
  void initState() {
    super.initState();
    final old = widget.initial;
    // Les réglages reprennent ceux de la dernière partie de ce jeu.
    final seed = old ?? _sessions.firstOrNull;
    _confrontation = seed?.isCooperative == true
        ? BoardgameConfrontationType.cooperative
        : seed?.confrontationType ?? BoardgameConfrontationType.freeForAll;
    _win = seed?.winCondition ?? BoardgameWinCondition.highest;
    if (_win == BoardgameWinCondition.cooperative) {
      _win = BoardgameWinCondition.highest;
    }
    if (seed != null && !seed.trackScores && !_needsTarget) {
      _win = BoardgameWinCondition.noScore;
    }
    _template = seed?.scoreTemplate ?? BoardgameScoreTemplate.empty;
    _presetName = seed?.presetName;
    if (seed?.targetScore != null) _target.text = '${seed!.targetScore}';
    _date = old?.date ?? DateTime.now();
    _notes.text = old?.notes ?? '';
    _coopWon = old?.coopVictory;
    if (old != null && BoardgamePlaySession.inferWinnerManuallyForced(old)) {
      _forcedWinner = old.winner ?? '';
    }
    final reason = old?.winReason;
    if (reason != null && !_autoReason.hasMatch(reason)) _way = reason;
    _ways = _knownWays(const []);
    _grid = old?.scoreGrid?.detached() ?? _freshGrid(seed);
    _loadWays();
  }

  @override
  void dispose() {
    _notes.dispose();
    _target.dispose();
    super.dispose();
  }

  /// Mêmes joueurs que la dernière fois, scores vides.
  BoardgameScoreGrid _freshGrid(BoardgamePlaySession? last) {
    final grid = last?.scoreGrid;
    final names = [
      for (final n in grid?.activePlayers ?? last?.players ?? const <String>[])
        if (n.trim().isNotEmpty) n.trim(),
    ];
    final keep = grid != null && grid.players.length == names.length;
    return BoardgameScoreGrid(
      players: names,
      teams: keep ? List.of(grid.teams) : List.filled(names.length, null),
      playerColors:
          keep ? List.of(grid.playerColors) : List.filled(names.length, null),
      teamColorMap: Map.of(grid?.teamColorMap ?? const {}),
      teamScoreMode: grid?.teamScoreMode ?? TeamScoreMode.shared,
      rounds: _emptyRounds(names.length),
    );
  }

  List<BoardgameScoreRound> _emptyRounds(int width) {
    final lines = [
      for (final line in _template.lines)
        if (line.name.trim().isNotEmpty) line,
    ];
    if (_win == BoardgameWinCondition.customTemplate && lines.isNotEmpty) {
      return [
        for (final line in lines)
          BoardgameScoreRound(
            label: line.name.trim(),
            malus: line.malus,
            scores: List<int?>.filled(width, null),
          ),
      ];
    }
    return [
      for (var i = 0; i < 3; i++)
        BoardgameScoreRound(
          label: 'Tour ${i + 1}',
          scores: List<int?>.filled(width, null),
        ),
    ];
  }

  List<String> _knownWays(List<String> saved) {
    final out = <String>{...saved};
    for (final s in _sessions) {
      final r = s.winReason?.trim();
      if (r != null && r.isNotEmpty && !_autoReason.hasMatch(r)) out.add(r);
    }
    if (_way != null) out.add(_way!);
    return out.toList();
  }

  Future<void> _loadWays() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getStringList(_waysKey) ?? const [];
    if (mounted) setState(() => _ways = _knownWays([...saved, ..._ways]));
  }

  Future<void> _storeWays() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_waysKey, _ways);
  }

  Future<void> _addWay() async {
    var typed = '';
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Façon de gagner'),
        content: TextField(
          autofocus: true,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(hintText: 'Ex. Conquête'),
          onChanged: (v) => typed = v,
          onSubmitted: (v) => Navigator.pop(ctx, v),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, typed),
            child: const Text('Ajouter'),
          ),
        ],
      ),
    );
    final clean = name?.trim() ?? '';
    if (clean.isEmpty || !mounted) return;
    setState(() {
      if (!_ways.contains(clean)) _ways = [..._ways, clean];
      _way = clean;
    });
    await _storeWays();
  }

  void _removeWay(String way) {
    setState(() {
      _ways = [..._ways]..remove(way);
      if (_way == way) _way = null;
    });
    _storeWays();
  }

  /// Change les réglages en gardant joueurs, couleurs et scores saisis.
  void _rebuildEditor(VoidCallback change, {bool newLines = false}) {
    final live = _gridKey.currentState?.buildGrid() ?? _grid;
    setState(() {
      change();
      _grid = newLines
          ? BoardgameScoreGrid(
              players: live.players,
              teams: live.teams,
              playerColors: live.playerColors,
              teamColorMap: live.teamColorMap,
              teamScoreMode: live.teamScoreMode,
              rounds: _emptyRounds(live.players.length),
            )
          : live;
      _forcedWinner = null;
      _gridKey = GlobalKey<BoardgameScoreGridEditorState>();
    });
  }

  BoardgameScoreGrid get _liveGrid =>
      _gridKey.currentState?.buildGrid() ?? _grid;

  List<String> _autoWinners(BoardgameScoreGrid grid) {
    if (_isCoop || !_scored || !grid.hasScores) return const [];
    return grid.winnerNames(
      _win,
      targetScore: int.tryParse(_target.text.trim()),
      template: _win == BoardgameWinCondition.customTemplate ? _template : null,
    );
  }

  List<VersusFighter> _fighters(BoardgameScoreGrid grid) {
    Color color(int? index, int fallback) => kBoardgameColumnPalette[
        (index ?? fallback) % kBoardgameColumnPalette.length];
    final fighters = <VersusFighter>[];
    final teams = <String, List<String>>{};
    for (var i = 0; i < grid.players.length; i++) {
      final name = grid.players[i].trim();
      if (name.isEmpty) continue;
      final team = i < grid.teams.length ? grid.teams[i]?.trim() ?? '' : '';
      if (_useTeams && team.isNotEmpty) {
        teams.putIfAbsent(team, () {
          final members = <String>[];
          fighters.add(VersusFighter(
            name: team,
            color: color(grid.teamColorMap[team], fighters.length),
            members: members,
          ));
          return members;
        }).add(name);
      } else {
        fighters.add(VersusFighter(
          name: name,
          color: color(
            i < grid.playerColors.length ? grid.playerColors[i] : null,
            i,
          ),
        ));
      }
    }
    return fighters;
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2000),
      lastDate: DateTime.now().add(const Duration(days: 1)),
      locale: const Locale('fr', 'FR'),
    );
    if (picked != null && mounted) setState(() => _date = picked);
  }

  Future<void> _editRules() async {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) {
          void apply(VoidCallback change, {bool newLines = false}) {
            _rebuildEditor(change, newLines: newLines);
            setSheet(() {});
          }

          Widget title(String t) => Padding(
                padding: const EdgeInsets.only(top: 12, bottom: 6),
                child: Text(t, style: Theme.of(ctx).textTheme.labelLarge),
              );

          return SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
              16,
              0,
              16,
              16 + MediaQuery.viewInsetsOf(ctx).bottom,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                title('Comment on joue'),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final c in BoardgameConfrontationType.values)
                      ChoiceChip(
                        label: Text(c.label),
                        selected: _confrontation == c,
                        onSelected: (_) => apply(() => _confrontation = c),
                      ),
                  ],
                ),
                title('Comment on gagne'),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final w in BoardgameWinCondition.values)
                      if (w != BoardgameWinCondition.cooperative &&
                          w != BoardgameWinCondition.customTemplate)
                        ChoiceChip(
                          label: Text(w.label),
                          selected: _win == w,
                          onSelected: (_) => apply(() {
                            _win = w;
                            _presetName = null;
                          }, newLines: _win == BoardgameWinCondition.customTemplate),
                        ),
                  ],
                ),
                if (_presets.isNotEmpty) ...[
                  title('Mes feuilles de score pour ce jeu'),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final p in _presets)
                        ChoiceChip(
                          label: Text(p.name),
                          selected: _win == BoardgameWinCondition.customTemplate &&
                              _presetName == p.name,
                          onSelected: (_) => apply(() {
                            _win = BoardgameWinCondition.customTemplate;
                            _template = p.template;
                            _presetName = p.name;
                            _confrontation = p.confrontation;
                          }, newLines: true),
                        ),
                    ],
                  ),
                ],
                if (_needsTarget) ...[
                  const SizedBox(height: 12),
                  TextField(
                    controller: _target,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Score visé'),
                    onChanged: (_) => setState(() {}),
                  ),
                ],
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('OK'),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _rulesTile() {
    final how = _win == BoardgameWinCondition.customTemplate
        ? _presetName ?? 'Feuille de score'
        : _win.label;
    return Card(
      margin: EdgeInsets.zero,
      child: ListTile(
        leading: const Icon(Icons.tune_rounded),
        title: Text('${_confrontation.label} · $how'),
        subtitle: const Text('Comme la dernière fois'),
        trailing: TextButton(
          onPressed: _editRules,
          child: const Text('Changer'),
        ),
        onTap: _editRules,
      ),
    );
  }

  Widget _winnerBlock() {
    final theme = Theme.of(context);
    final grid = _liveGrid;
    final fighters = _fighters(grid);
    final auto = _autoWinners(grid);
    final winners = _forcedWinner != null
        ? _forcedWinner!.toLowerCase().split('&').map((n) => n.trim()).toSet()
        : auto.map((n) => n.toLowerCase()).toSet();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          _isCoop ? 'Alors ?' : 'Qui a gagné ?',
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 8),
        if (_isCoop)
          SegmentedButton<bool>(
            segments: const [
              ButtonSegment(value: true, label: Text('Victoire')),
              ButtonSegment(value: false, label: Text('Défaite')),
            ],
            selected: _coopWon == null ? {} : {_coopWon!},
            emptySelectionAllowed: true,
            onSelectionChanged: (s) => setState(() => _coopWon = s.firstOrNull),
          )
        else if (fighters.isEmpty)
          const Text('Ajoute des joueurs à la table.')
        else ...[
          PlayVersusScene(
            fighters: fighters,
            winners: winners,
            onTapFighter: (name) => setState(() {
              final only = winners.length == 1 &&
                  winners.contains(name.toLowerCase());
              _forcedWinner = only ? '' : name;
            }),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            children: [
              ChoiceChip(
                label: const Text('Aucun / Égalité'),
                selected: winners.every((w) => w.isEmpty),
                onSelected: (_) => setState(() => _forcedWinner = ''),
              ),
              if (_scored && _forcedWinner != null)
                ActionChip(
                  avatar: const Icon(Icons.auto_awesome, size: 16),
                  label: const Text('Selon les scores'),
                  onPressed: () => setState(() => _forcedWinner = null),
                ),
            ],
          ),
        ],
        const SizedBox(height: 14),
        Text('Comment ?', style: theme.textTheme.labelLarge),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final way in _ways)
              InputChip(
                label: Text(way),
                labelPadding: const EdgeInsets.symmetric(
                  horizontal: 6,
                  vertical: 6,
                ),
                selected: _way == way,
                onSelected: (on) => setState(() => _way = on ? way : null),
                onDeleted: () => _removeWay(way),
              ),
            ActionChip(
              avatar: const Icon(Icons.add, size: 18),
              label: const Text('Façon de gagner'),
              onPressed: _addWay,
            ),
          ],
        ),
      ],
    );
  }

  Widget _options() {
    final date = DateFormat('EEEE d MMMM yyyy', 'fr_FR').format(_date);
    return ExpansionTile(
      tilePadding: const EdgeInsets.symmetric(horizontal: 4),
      title: const Text('Plus d’options'),
      subtitle: Text(date),
      children: [
        OutlinedButton.icon(
          onPressed: _pickDate,
          icon: const Icon(Icons.calendar_today_outlined, size: 18),
          label: const Text('Changer la date'),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _notes,
          maxLines: 3,
          decoration: const InputDecoration(
            labelText: 'Notes (optionnel)',
            alignLabelWithHint: true,
          ),
        ),
        const SizedBox(height: 8),
      ],
    );
  }

  Future<void> _finish() async {
    final grid = _liveGrid;
    final players = grid.activePlayers;
    if (players.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Ajoute au moins un joueur.')),
      );
      return;
    }
    final auto = _autoWinners(grid);
    final winner = _isCoop
        ? null
        : _forcedWinner ?? (auto.isEmpty ? null : auto.join(' & '));
    final session = BoardgamePlaySession(
      date: _date,
      players: players,
      winner: winner,
      scoreGrid: _scored ? grid : grid.withoutScores(),
      trackScores: _scored,
      winCondition: _win,
      confrontationType: _confrontation,
      useTeams: _useTeams,
      coopVictory: _isCoop ? _coopWon : null,
      winnerManuallyForced: _forcedWinner != null,
    );
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Essai terminé'),
        content: Text(
          [
            session.summaryLine(),
            if (_way != null) 'Victoire par : $_way',
            '\nRien n’a été enregistré.',
          ].join('\n'),
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  Widget _finishButton() => FilledButton.icon(
        style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
        onPressed: _finish,
        icon: const Icon(Icons.flag_rounded),
        label: const Text('Terminer l’essai'),
      );

  void _openOld(BoardgamePlaySession session) {
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => PlayV2TestPage(item: widget.item, initial: session),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dateFmt = DateFormat('d MMM yyyy', 'fr_FR');
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.item.title),
        actions: [
          if (_sessions.isNotEmpty)
            PopupMenuButton<BoardgamePlaySession>(
              tooltip: 'Relire une ancienne partie',
              icon: const Icon(Icons.history_rounded),
              onSelected: _openOld,
              itemBuilder: (_) => [
                for (final s in _sessions.take(15))
                  PopupMenuItem(
                    value: s,
                    child: Text(
                      '${dateFmt.format(s.date)} · ${s.players.join(', ')}',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
            ),
        ],
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ColoredBox(
            color: scheme.tertiaryContainer,
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: Text(
                'Parties 2.0 · test : rien n’est enregistré',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: scheme.onTertiaryContainer,
                ),
              ),
            ),
          ),
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final wide = constraints.maxWidth >= 900 && _scored;
                Widget editor({Widget? leading, Widget? trailing}) =>
                    BoardgameScoreGridEditor(
                      key: _gridKey,
                      wideLayout: wide,
                      leading: leading,
                      trailing: trailing,
                      initialGrid: _grid,
                      useTeams: _useTeams,
                      oneVsAll:
                          _confrontation == BoardgameConfrontationType.oneVsAll,
                      template: _template,
                      winCondition: _win,
                      targetScore: int.tryParse(_target.text.trim()),
                      showScoreTable: _scored,
                      suggestedPlayerNames:
                          pastPlayerNamesFromSessions(_sessions),
                      onScoresChanged: () {
                        if (mounted) setState(() {});
                      },
                      onQuickSave: _finish,
                    );
                final footer = Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const SizedBox(height: 16),
                    _winnerBlock(),
                    const SizedBox(height: 8),
                    _options(),
                    const SizedBox(height: 16),
                    _finishButton(),
                  ],
                );
                if (wide) {
                  return editor(leading: _rulesTile(), trailing: footer);
                }
                return Align(
                  alignment: Alignment.topCenter,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 850),
                    child: ListView(
                      keyboardDismissBehavior:
                          ScrollViewKeyboardDismissBehavior.onDrag,
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                      children: [
                        _rulesTile(),
                        const SizedBox(height: 8),
                        editor(),
                        footer,
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
