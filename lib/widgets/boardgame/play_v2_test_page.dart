import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../models/boardgame_play_session.dart';
import '../../models/boardgame_score_grid.dart';
import '../../models/collection_item.dart';
import '../../models/win_ways.dart';
import '../../services/player_alias_service.dart';
import '../../utils/boardgame_past_players.dart';
import '../../utils/player_play_counts.dart';
import '../boardgame_play_history_panel.dart' show BoardgameTemplateFields;
import '../boardgame_score_grid_editor.dart';
import '../play_versus_scene.dart';
import 'play_v2_end_page.dart';

/// Essai du nouvel écran de partie. **N'écrit jamais dans la base** : les
/// façons de gagner et la partie en pause restent sur l'appareil.
class PlayV2TestPage extends StatefulWidget {
  final CollectionItem item;

  /// Ancienne partie rechargée pour vérifier qu'elle s'affiche bien.
  final BoardgamePlaySession? initial;

  /// Revanche : mêmes joueurs et réglages, scores vides.
  final BoardgamePlaySession? rematch;

  const PlayV2TestPage({
    super.key,
    required this.item,
    this.initial,
    this.rematch,
  });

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
  WinWaySet _wayset = const WinWaySet();
  final Set<String> _checked = {};
  Map<String, PlayerPlayStat> _playStats = const {};
  Timer? _draftTimer;
  bool _resumed = false;
  bool _finished = false;
  String? _forcedWinner;
  bool? _coopWon;

  String get _waysKey => 'parties_v2_winset_${widget.item.id}';
  String get _draftKey => 'parties_v2_draft_${widget.item.id}';
  bool get _instant => _wayset.instant(_checked);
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
    _apply(widget.initial, widget.rematch ?? _sessions.firstOrNull);
    _load();
  }

  /// Remplit l'écran depuis une partie relue ([old]) ou, à défaut, avec les
  /// réglages de la dernière ([last]).
  void _apply(BoardgamePlaySession? old, BoardgamePlaySession? last) {
    final seed = old ?? last;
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
    _target.text = seed?.targetScore == null ? '' : '${seed!.targetScore}';
    _date = old?.date ?? DateTime.now();
    _notes.text = old?.notes ?? '';
    _coopWon = old?.coopVictory;
    _forcedWinner =
        old != null && BoardgamePlaySession.inferWinnerManuallyForced(old)
            ? old.winner ?? ''
            : null;
    _checked.clear();
    final reason = old?.winReason;
    if (reason != null && !_autoReason.hasMatch(reason)) {
      _checked.addAll(reason.split(WinWaySet.separator));
    }
    _grid = old?.scoreGrid?.detached() ?? _freshGrid(seed);
  }

  Future<void> _load() async {
    await PlayerAliasService.instance.ensureLoaded();
    final prefs = await SharedPreferences.getInstance();
    var wayset = WinWaySet.decode(prefs.getString(_waysKey));
    // Première ouverture : reprendre les motifs déjà écrits pour ce jeu.
    if (prefs.getString(_waysKey) == null) {
      final names = <String>{
        for (final s in _sessions)
          if (s.winReason != null && !_autoReason.hasMatch(s.winReason!))
            ...s.winReason!.split(WinWaySet.separator),
      };
      wayset = WinWaySet(ways: [for (final n in names) WinWay(n)]);
    }
    BoardgamePlaySession? draft;
    var draftWays = const <String>[];
    if (widget.initial == null && widget.rematch == null) {
      try {
        final raw = prefs.getString(_draftKey);
        if (raw != null) {
          final json = jsonDecode(raw) as Map<String, dynamic>;
          draft = BoardgamePlaySession.fromJson(json);
          draftWays = [for (final w in json['ways'] as List? ?? []) '$w'];
        }
      } catch (_) {}
    }
    if (!mounted) return;
    super.setState(() {
      _wayset = wayset;
      if (draft != null) {
        _apply(draft, null);
        _checked
          ..clear()
          ..addAll(draftWays);
        _resumed = true;
        _gridKey = GlobalKey<BoardgameScoreGridEditorState>();
      }
    });
    final stats = await loadPlayerPlayStats();
    if (mounted) super.setState(() => _playStats = stats);
  }

  /// Toute modification est gardée : fermer l'écran met la partie en pause.
  @override
  void setState(VoidCallback fn) {
    super.setState(fn);
    _scheduleDraft();
  }

  void _scheduleDraft() {
    if (widget.initial != null) return;
    _draftTimer?.cancel();
    _draftTimer = Timer(const Duration(milliseconds: 400), _saveDraft);
  }

  Future<void> _saveDraft() async {
    if (_finished || widget.initial != null) return;
    // Lu avant tout `await` : l'écran peut être en train de se fermer.
    final json = _grid.activePlayers.isEmpty
        ? null
        : jsonEncode({
            ..._session(_grid, _grid.activePlayers).toJson(),
            'ways': _checked.toList(),
          });
    final prefs = await SharedPreferences.getInstance();
    if (json == null) {
      await prefs.remove(_draftKey);
    } else {
      await prefs.setString(_draftKey, json);
    }
  }

  Future<void> _restart() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_draftKey);
    if (!mounted) return;
    super.setState(() {
      _apply(null, _sessions.firstOrNull);
      _resumed = false;
      _gridKey = GlobalKey<BoardgameScoreGridEditorState>();
    });
  }

  @override
  void dispose() {
    if (_draftTimer?.isActive ?? false) {
      _draftTimer!.cancel();
      _saveDraft();
    }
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

  Future<void> _storeWays() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_waysKey, _wayset.encode());
  }

  Future<void> _editWays() async {
    var typed = '';
    final field = TextEditingController();
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) {
          void change(List<WinWay> ways, [int? needed]) {
            setState(() {
              _wayset = WinWaySet(
                ways: ways,
                needed: needed ?? _wayset.needed,
              );
              _checked.retainAll(ways.map((w) => w.name));
            });
            _storeWays();
            setSheet(() {});
          }

          void add() {
            final name = typed.trim();
            if (name.isEmpty || _wayset.ways.any((w) => w.name == name)) return;
            change([..._wayset.ways, WinWay(name)]);
            typed = '';
            field.clear();
          }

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
                Text(
                  'Façons de gagner à ${widget.item.title}',
                  style: Theme.of(ctx).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                ),
                const SizedBox(height: 8),
                for (final (i, way) in _wayset.ways.indexed)
                  Card(
                    child: ListTile(
                      title: Text(way.name),
                      subtitle: DropdownButton<WinWayKind>(
                        value: way.kind,
                        isExpanded: true,
                        underline: const SizedBox.shrink(),
                        items: [
                          for (final k in WinWayKind.values)
                            DropdownMenuItem(value: k, child: Text(k.label)),
                        ],
                        onChanged: (k) {
                          final next = [..._wayset.ways];
                          next[i] = WinWay(way.name, k ?? way.kind);
                          change(next);
                        },
                      ),
                      trailing: IconButton(
                        tooltip: 'Supprimer',
                        icon: const Icon(Icons.delete_outline),
                        onPressed: () =>
                            change([..._wayset.ways]..removeAt(i)),
                      ),
                    ),
                  ),
                if (_wayset.hasGroup)
                  Row(
                    children: [
                      const Expanded(
                        child: Text('Combien il en faut (hors « seule »)'),
                      ),
                      IconButton(
                        onPressed: () =>
                            change(_wayset.ways, _wayset.minimum - 1),
                        icon: const Icon(Icons.remove_circle_outline),
                      ),
                      Text(
                        '${_wayset.minimum}',
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      IconButton(
                        onPressed: () =>
                            change(_wayset.ways, _wayset.minimum + 1),
                        icon: const Icon(Icons.add_circle_outline),
                      ),
                    ],
                  ),
                const SizedBox(height: 8),
                TextField(
                  controller: field,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: InputDecoration(
                    labelText: 'Nouvelle façon (ex. Conquête)',
                    suffixIcon: IconButton(
                      tooltip: 'Ajouter',
                      icon: const Icon(Icons.add),
                      onPressed: add,
                    ),
                  ),
                  onChanged: (v) => typed = v,
                  onSubmitted: (_) => add(),
                ),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: () {
                    add();
                    Navigator.pop(ctx);
                  },
                  child: const Text('OK'),
                ),
              ],
            ),
          );
        },
      ),
    );
    field.dispose();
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
                    ChoiceChip(
                      label: const Text('Feuille personnalisée'),
                      selected:
                          _win == BoardgameWinCondition.customTemplate &&
                              _presetName == null,
                      onSelected: (_) => apply(() {
                        _win = BoardgameWinCondition.customTemplate;
                        _presetName = null;
                        if (_template.lines.isEmpty) {
                          _template = const BoardgameScoreTemplate(
                            lines: [
                              ScoreLineSpec('Catégorie 1'),
                              ScoreLineSpec('Catégorie 2'),
                            ],
                          );
                        }
                      }, newLines: true),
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

  Widget _rulesLine() {
    final how = _win == BoardgameWinCondition.customTemplate
        ? _presetName ?? 'Feuille personnalisée'
        : _win.label;
    final date = DateFormat('d MMM', 'fr_FR').format(_date);
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        ActionChip(
          avatar: const Icon(Icons.tune_rounded, size: 18),
          label: Text('${_confrontation.label} · $how'),
          onPressed: _editRules,
        ),
        ActionChip(
          avatar: const Icon(Icons.calendar_today_outlined, size: 16),
          label: Text(date),
          onPressed: _pickDate,
        ),
      ],
    );
  }

  String _canonical(String name) =>
      PlayerAliasService.instance.canonical(name).toLowerCase();

  /// Toutes les personnes connues : toi, puis les plus fréquentes.
  List<String> get _people {
    final aliases = PlayerAliasService.instance;
    final counts = <String, int>{};
    for (final e in _playStats.entries) {
      final name = aliases.canonical(e.key);
      counts[name] = (counts[name] ?? 0) + e.value.count;
    }
    for (final name in pastPlayerNamesFromSessions(_sessions)) {
      counts.putIfAbsent(aliases.canonical(name), () => 0);
    }
    for (final identity in aliases.identities) {
      counts.putIfAbsent(identity.primary, () => 0);
    }
    final me = aliases.meIdentity?.primary;
    return counts.keys.toList()
      ..sort((a, b) {
        if (a == me) return -1;
        if (b == me) return 1;
        final byCount = counts[b]!.compareTo(counts[a]!);
        return byCount != 0
            ? byCount
            : a.toLowerCase().compareTo(b.toLowerCase());
      });
  }

  /// Un nom tapé qui existe déjà : même personne, ou un homonyme ?
  Future<String?> _resolveNewName(String typed) async {
    final people = _people;
    final wanted = _canonical(typed);
    final known =
        people.where((n) => _canonical(n) == wanted).firstOrNull;
    if (known == null) return typed;

    var count = 0;
    DateTime? last;
    for (final e in _playStats.entries) {
      if (_canonical(e.key) != wanted) continue;
      count += e.value.count;
      if (last == null || e.value.last.isAfter(last)) last = e.value.last;
    }
    final same = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('« $known » existe déjà'),
        content: Text(
          last == null
              ? 'Est-ce la même personne ?'
              : '$count partie${count > 1 ? 's' : ''}, la dernière le '
                  '${DateFormat('d MMMM yyyy', 'fr_FR').format(last)}.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Quelqu’un d’autre'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('C’est la même personne'),
          ),
        ],
      ),
    );
    if (same == null || !mounted) return null;
    if (same) return known;

    bool taken(String n) => people.any((p) => _canonical(p) == _canonical(n));
    var number = 2;
    while (taken('$typed $number')) {
      number++;
    }
    var name = '$typed $number';
    var error = false;
    return showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) {
          void submit() {
            final clean = name.trim();
            if (clean.isEmpty || taken(clean)) {
              setLocal(() => error = true);
            } else {
              Navigator.pop(ctx, clean);
            }
          }

          return AlertDialog(
            title: const Text('Comment l’appeler ?'),
            content: TextFormField(
              initialValue: name,
              autofocus: true,
              maxLength: 18,
              decoration: InputDecoration(
                errorText: error ? 'Ce nom est déjà pris' : null,
              ),
              onChanged: (v) => name = v,
              onFieldSubmitted: (_) => submit(),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Annuler'),
              ),
              FilledButton(onPressed: submit, child: const Text('Ajouter')),
            ],
          );
        },
      ),
    );
  }

  void _togglePlayer(String name) {
    final editor = _gridKey.currentState;
    if (editor == null) return;
    final seated = editor
        .buildGrid()
        .activePlayers
        .where((n) => _canonical(n) == _canonical(name))
        .firstOrNull;
    if (seated != null) {
      editor.removePlayer(seated);
    } else {
      editor.addPlayer(name);
    }
  }

  Widget _bubble(String name, bool on) {
    final color = kBoardgameColumnPalette[
        name.toLowerCase().hashCode.abs() % kBoardgameColumnPalette.length];
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: () => _togglePlayer(name),
      child: SizedBox(
        width: 68,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: on ? color : Colors.transparent,
                  width: 3,
                ),
              ),
              child: CircleAvatar(
                radius: 24,
                backgroundColor: color.withValues(alpha: on ? 1 : 0.3),
                child: on
                    ? const Icon(Icons.check_rounded, color: Colors.white)
                    : Text(
                        name.substring(0, 1).toUpperCase(),
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
              ),
            ),
            Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                fontWeight: on ? FontWeight.w800 : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _playerBubbles() {
    final people = _people;
    if (people.isEmpty) return const SizedBox.shrink();
    final seated = _liveGrid.activePlayers.map(_canonical).toSet();
    bool on(String n) => seated.contains(_canonical(n));
    const limit = 9;
    final shown = [
      ...people.take(limit),
      ...people.skip(limit).where(on),
    ];
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Wrap(
        spacing: 4,
        runSpacing: 8,
        children: [
          for (final name in shown) _bubble(name, on(name)),
          if (people.length > limit)
            TextButton.icon(
              onPressed: () => _searchPeople(people),
              icon: const Icon(Icons.search_rounded),
              label: Text('Tous (${people.length})'),
            ),
        ],
      ),
    );
  }

  Future<void> _searchPeople(List<String> people) async {
    var query = '';
    final picked = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => Padding(
          padding: EdgeInsets.only(
            left: 16,
            right: 16,
            bottom: MediaQuery.viewInsetsOf(ctx).bottom,
          ),
          child: SizedBox(
            height: MediaQuery.sizeOf(ctx).height * 0.6,
            child: Column(
              children: [
                TextField(
                  decoration: const InputDecoration(
                    hintText: 'Chercher quelqu’un',
                    prefixIcon: Icon(Icons.search_rounded),
                  ),
                  onChanged: (v) => setSheet(() => query = v.toLowerCase()),
                ),
                Expanded(
                  child: ListView(
                    children: [
                      for (final name in people)
                        if (name.toLowerCase().contains(query))
                          ListTile(
                            title: Text(name),
                            onTap: () => Navigator.pop(ctx, name),
                          ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (picked != null && mounted) _gridKey.currentState?.addPlayer(picked);
  }

  Widget _winnerBlock() {
    final theme = Theme.of(context);
    final grid = _liveGrid;
    final fighters = _fighters(grid);
    final auto = _autoWinners(grid);
    final winners = _winnerNames(auto);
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
          const Text('Choisis des joueurs.')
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
              if (_scored && !_instant && _forcedWinner != null)
                ActionChip(
                  avatar: const Icon(Icons.auto_awesome, size: 16),
                  label: const Text('Selon les scores'),
                  onPressed: () => setState(() => _forcedWinner = null),
                ),
            ],
          ),
        ],
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: Text('Comment ?', style: theme.textTheme.labelLarge),
            ),
            TextButton.icon(
              onPressed: _editWays,
              icon: const Icon(Icons.rule_rounded, size: 18),
              label: const Text('Conditions'),
            ),
          ],
        ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final way in _wayset.ways)
              FilterChip(
                label: Text(
                  '${way.kind == WinWayKind.sole ? '⚡ ' : ''}${way.name}'
                  '${way.kind == WinWayKind.required ? ' *' : ''}',
                ),
                labelPadding: const EdgeInsets.symmetric(
                  horizontal: 6,
                  vertical: 6,
                ),
                selected: _checked.contains(way.name),
                onSelected: (on) => setState(() {
                  on ? _checked.add(way.name) : _checked.remove(way.name);
                }),
              ),
            if (_wayset.ways.isEmpty)
              ActionChip(
                avatar: const Icon(Icons.add, size: 18),
                label: const Text('Façon de gagner'),
                onPressed: _editWays,
              ),
          ],
        ),
        if (_checked.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              _instant
                  ? '⚡ Victoire immédiate : les points ne comptent pas, '
                      'touche le gagnant.'
                  : _wayset.missing(_checked) ?? '✓ Conditions remplies',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: theme.colorScheme.primary,
              ),
            ),
          ),
      ],
    );
  }

  /// Gagnants en minuscules. Une victoire immédiate ignore les points.
  Set<String> _winnerNames(List<String> auto) {
    if (_forcedWinner != null) {
      return _forcedWinner!
          .toLowerCase()
          .split('&')
          .map((n) => n.trim())
          .where((n) => n.isNotEmpty)
          .toSet();
    }
    return _instant ? const {} : auto.map((n) => n.toLowerCase()).toSet();
  }

  BoardgamePlaySession _session(
    BoardgameScoreGrid grid,
    List<String> players,
  ) {
    final auto = _instant ? const <String>[] : _autoWinners(grid);
    final winner = _isCoop
        ? null
        : _forcedWinner ?? (auto.isEmpty ? null : auto.join(' & '));
    final reason = [
      for (final w in _wayset.ways)
        if (_checked.contains(w.name)) w.name,
    ].join(WinWaySet.separator);
    return BoardgamePlaySession(
      date: _date,
      players: players,
      winner: winner,
      scoreGrid: _scored ? grid : grid.withoutScores(),
      scores: _scored && grid.hasScores ? grid.toLegacyScores() : null,
      trackScores: _scored,
      winCondition: _win,
      confrontationType: _confrontation,
      useTeams: _useTeams,
      coopVictory: _isCoop ? _coopWon : null,
      winnerManuallyForced: _forcedWinner != null || _instant,
      winReason: reason.isEmpty ? null : reason,
      notes: _notes.text.trim().isEmpty ? null : _notes.text.trim(),
      targetScore: _needsTarget ? int.tryParse(_target.text.trim()) : null,
      scoreTemplate:
          _win == BoardgameWinCondition.customTemplate ? _template : null,
      presetName: _presetName,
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
    final session = _session(grid, players);
    _finished = true;
    _draftTimer?.cancel();
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_draftKey);
    if (!mounted) return;
    final rematch = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => PlayV2EndPage(
          gameTitle: widget.item.title,
          session: session,
          previous: _sessions,
          fighters: _fighters(grid),
          winners: _winnerNames(_autoWinners(grid)),
        ),
      ),
    );
    if (!mounted) return;
    if (rematch == true) {
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          fullscreenDialog: true,
          builder: (_) =>
              PlayV2TestPage(item: widget.item, rematch: session),
        ),
      );
    } else {
      Navigator.pop(context);
    }
  }

  Widget _finishButton() => FilledButton.icon(
        style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
        onPressed: _finish,
        icon: const Icon(Icons.flag_rounded),
        label: const Text('Finir la partie'),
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
                        if (!mounted) return;
                        final live = _gridKey.currentState?.buildGrid();
                        setState(() {
                          if (live != null) _grid = live;
                        });
                      },
                      scorePad: constraints.maxWidth < 700,
                      onQuickSave: _finish,
                      resolveNewName: _resolveNewName,
                    );
                final header = Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (_resumed)
                      Card(
                        child: ListTile(
                          dense: true,
                          leading: const Icon(Icons.pause_circle_outline),
                          title: const Text('Partie en pause reprise'),
                          trailing: TextButton(
                            onPressed: _restart,
                            child: const Text('Recommencer'),
                          ),
                        ),
                      ),
                    _rulesLine(),
                    if (_win == BoardgameWinCondition.customTemplate &&
                        _presetName == null)
                      BoardgameTemplateFields(
                        template: _template,
                        onChanged: (next) {
                          final editor = _gridKey.currentState;
                          editor?.setLineSpecs(next.lines);
                          setState(() {
                            _template = BoardgameScoreTemplate(
                              lines: editor?.lineSpecs() ?? next.lines,
                              rules: next.rules,
                              matchAll: next.matchAll,
                            );
                          });
                        },
                      ),
                    _playerBubbles(),
                    const SizedBox(height: 8),
                  ],
                );
                final footer = Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const SizedBox(height: 16),
                    _winnerBlock(),
                    const SizedBox(height: 16),
                    TextField(
                      controller: _notes,
                      minLines: 1,
                      maxLines: 4,
                      onChanged: (_) => _scheduleDraft(),
                      decoration: const InputDecoration(
                        labelText: 'Un souvenir de cette partie ?',
                      ),
                    ),
                    const SizedBox(height: 16),
                    _finishButton(),
                  ],
                );
                if (wide) {
                  return editor(leading: header, trailing: footer);
                }
                return Align(
                  alignment: Alignment.topCenter,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 850),
                    child: ListView(
                      keyboardDismissBehavior:
                          ScrollViewKeyboardDismissBehavior.onDrag,
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
                      children: [header, editor(), footer],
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
