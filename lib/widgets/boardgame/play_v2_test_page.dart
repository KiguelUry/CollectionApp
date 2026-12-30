import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../models/boardgame_play_session.dart';
import '../../models/boardgame_score_grid.dart';
import '../../models/collection_item.dart';
import '../../models/friend_choice.dart';
import '../../models/victory_conditions.dart';
import '../../models/win_ways.dart';
import '../../services/parties_trial_store.dart';
import '../../services/play_share_service.dart';
import '../../services/player_alias_service.dart';
import '../../utils/merge_play_edit.dart';
import '../../utils/play_share.dart';
import '../../utils/boardgame_past_players.dart';
import '../../utils/player_play_counts.dart';
import '../boardgame_play_history_panel.dart' show BoardgameTemplateFields;
import '../boardgame_score_grid_editor.dart';
import '../play_versus_scene.dart';
import 'condition_editor.dart';
import 'namesake_dialog.dart';
import 'player_face.dart';
import 'play_v2_end_page.dart';

/// Essai du nouvel écran de partie. **N'écrit jamais dans la base** : les
/// façons de gagner et la partie en pause restent sur l'appareil.
class PlayV2TestPage extends StatefulWidget {
  final CollectionItem item;

  /// Ancienne partie rechargée pour vérifier qu'elle s'affiche bien.
  final BoardgamePlaySession? initial;

  /// Revanche : mêmes joueurs et réglages, scores vides.
  final BoardgamePlaySession? rematch;

  /// L'enregistrement de l'écran appelant, celui de la 1.0.
  final Future<void> Function(BoardgamePlaySession session) onSave;

  const PlayV2TestPage({
    super.key,
    required this.item,
    required this.onSave,
    this.initial,
    this.rematch,
  });

  @override
  State<PlayV2TestPage> createState() => _PlayV2TestPageState();
}

/// Motifs rédigés automatiquement : pas des façons de gagner.
final _autoReason = RegExp(
  r'pts|point|score|objectif|seuil|catégorie|au moins|au plus|>=|<=|≥|≤',
  caseSensitive: false,
);

/// Anciennes « façons » enregistrées à tort à partir d'un motif calculé.
final _computedWay = RegExp(
  r'>=|<=|≥|≤| pts|^Plus (haut|petit) score|catégories avec au',
);

class _PlayV2TestPageState extends State<PlayV2TestPage> {
  var _gridKey = GlobalKey<BoardgameScoreGridEditorState>();
  final _ready = Completer<void>();
  bool _saving = false;

  /// Ce que l'écran produit juste après chargement d'une partie à modifier.
  BoardgamePlaySession? _baseline;
  late final String _shareId = widget.initial?.shareId ?? newPlayShareId();
  late final DateTime _createdAt = widget.initial?.createdAt ?? DateTime.now();
  late final List<BoardgamePlaySession> _sessions =
      parseBoardgamePlays(widget.item.metadata);
  late final List<NamedScorePreset> _itemPresets =
      NamedScorePreset.listFrom(widget.item.metadata);
  /// Feuilles enregistrées pendant l'essai : sur cet appareil seulement.
  List<NamedScorePreset> _localPresets = const [];
  Map<String, PlayerPhoto> _photos = const {};
  final _sheetName = TextEditingController();
  final _groupName = TextEditingController();
  List<FriendChoice> _friends = const [];
  /// Couleur préférée par personne (nom canonique) : indice de la palette.
  Map<String, int> _favourites = {};
  List<({String name, List<String> players})> _groups = const [];
  List<List<String>> _usualTables = const [];
  bool _namingGroup = false;

  List<NamedScorePreset> get _presets => [
        ..._localPresets,
        for (final p in _itemPresets)
          if (!_localPresets.any((l) => l.name == p.name)) p,
      ];
  /// Ce qui suit le compte : feuilles et conditions du jeu, puis couleurs et
  /// groupes du profil.
  late final _gameStore = PartiesTrialStore(
    itemId: widget.item.id,
    live: widget.item.metadata,
  );
  final _profileStore = PartiesTrialStore();
  Map<String, dynamic> _gameDoc = {};
  Map<String, dynamic> _profileDoc = {};
  late BoardgameScoreGrid _grid;
  late BoardgameConfrontationType _confrontation;
  late BoardgameWinCondition _win;
  late BoardgameScoreTemplate _template;
  String? _presetName;
  late DateTime _date;
  final _notes = TextEditingController();
  final _target = TextEditingController();
  List<VictoryCondition> _conditions = [];

  /// Condition ouverte dans l'éditeur ; -1 = une nouvelle.
  int? _editing;
  int _conditionsLoad = 0;
  final Set<String> _checked = {};
  Map<String, PlayerPlayStat> _playStats = const {};
  Timer? _draftTimer;
  bool _resumed = false;
  bool _finished = false;
  String? _forcedWinner;
  bool? _coopWon;
  bool _rulesOpen = false;
  bool _othersOpen = false;
  bool _newOpen = false;
  String? _colorFor;
  final _newName = TextEditingController();

  String get _waysKey => 'parties_v2_winset_${widget.item.id}';
  String get _draftKey => 'parties_v2_draft_${widget.item.id}';
  /// Une victoire « à cocher » est cochée : il faut toucher le gagnant.
  bool get _instant => VictoryCondition.evaluate(
        _conditions,
        _checked,
        _grid,
        _template.lines,
      ).needsTap;

  String get _conditionsKey => _presetName ?? _win.name;

  Map<String, dynamic> get _storedConditions => Map<String, dynamic>.from(
        _gameDoc['conditions'] as Map? ?? {},
      );
  bool get _isCoop => _confrontation == BoardgameConfrontationType.cooperative;
  bool get _scored => _win != BoardgameWinCondition.noScore;
  /// Coopératif à plusieurs équipes qui s'affrontent.
  bool _coopTeams = false;
  bool get _singleCoop => _isCoop && !_coopTeams;
  bool get _useTeams =>
      (_isCoop && _coopTeams) ||
      _confrontation == BoardgameConfrontationType.teams ||
      _confrontation == BoardgameConfrontationType.oneVsAll;
  bool get _needsTarget =>
      _win == BoardgameWinCondition.exactTarget ||
      _win == BoardgameWinCondition.minimumThreshold;

  @override
  void initState() {
    super.initState();
    _apply(widget.initial, widget.rematch ?? _sessions.firstOrNull);
    // Quoi qu'il arrive au chargement, l'enregistrement ne reste pas bloqué.
    _load().whenComplete(_markReady);
  }

  void _markReady() {
    if (_ready.isCompleted) return;
    _ready.complete();
    if (mounted) super.setState(() {});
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
    _template = seed?.scoreTemplate ??
        _presets
            .where((p) => p.name == seed?.presetName)
            .firstOrNull
            ?.template ??
        BoardgameScoreTemplate.empty;
    _presetName = seed?.presetName;
    _target.text = seed?.targetScore == null ? '' : '${seed!.targetScore}';
    _date = old?.date ?? DateTime.now();
    _notes.text = old?.notes ?? '';
    _coopWon = old?.coopVictory;
    _coopTeams = (seed?.coopTeamCount ?? 1) > 1;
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
    _gameDoc = await _gameStore.local();
    _profileDoc = await _profileStore.local();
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
      _readDocs();
      if (draft != null) {
        _apply(draft, null);
        _checked
          ..clear()
          ..addAll(draftWays);
        _resumed = true;
        _gridKey = GlobalKey<BoardgameScoreGridEditorState>();
      }
    });
    await _loadConditions();
    if (!mounted) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && widget.initial == null) _applyFavourites();
    });
    _syncFromEditor();
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    if (widget.initial != null) _baseline = _liveSession();
    _markReady();
    unawaited(_syncAccount());
    unawaited(_loadUsualTables());
    final stats = await loadPlayerPlayStats();
    if (mounted) super.setState(() => _playStats = stats);
    final faces = await loadPlayerPhotos();
    if (mounted) {
      super.setState(() {
        _photos = faces.photos;
        _friends = faces.friends;
      });
    }
  }

  void _readDocs() {
    try {
      _localPresets = [
        for (final p in _gameDoc['sheets'] as List? ?? [])
          ?NamedScorePreset.fromJson(p),
      ];
      _favourites = Map<String, int>.from(
        _profileDoc['favcolors'] as Map? ?? {},
      );
      _groups = [
        for (final g in _profileDoc['groups'] as List? ?? [])
          (
            name: '${(g as Map)['name']}',
            players: [for (final p in g['players'] as List) '$p'],
          ),
      ];
    } catch (_) {}
  }

  /// Reprend ce qui a été fait sur un autre appareil.
  Future<void> _syncAccount() async {
    final profile = await _profileStore.sync();
    final game = await _gameStore.sync();
    if (!mounted) return;
    final gameChanged =
        game != null && jsonEncode(game) != jsonEncode(_gameDoc);
    super.setState(() {
      _profileDoc = profile ?? _profileDoc;
      _gameDoc = game ?? _gameDoc;
      _readDocs();
    });
    if (gameChanged) {
      // Rien de touché : la référence suit les conditions reçues du compte.
      final untouched = _baseline != null &&
          jsonEncode(_liveSession().toJson()) ==
              jsonEncode(_baseline!.toJson());
      await _loadConditions();
      await WidgetsBinding.instance.endOfFrame;
      if (mounted && untouched) _baseline = _liveSession();
    }
    if (mounted && widget.initial == null) _applyFavourites();
  }

  BoardgamePlaySession _liveSession() {
    final grid = _liveGrid;
    return _session(grid, grid.activePlayers);
  }

  /// Les tablées qui reviennent souvent, tous jeux confondus.
  Future<void> _loadUsualTables() async {
    List<({String title, List<BoardgamePlaySession> sessions})> games;
    try {
      games = await loadAllGameSessions();
    } catch (_) {
      games = const [];
    }
    if (games.isEmpty) {
      games = [(title: widget.item.title, sessions: _sessions)];
    }
    final count = <String, int>{};
    final tables = <String, List<String>>{};
    for (final game in games) {
      for (final s in game.sessions) {
        final names = {
          for (final p in s.players)
            if (p.trim().isNotEmpty)
              PlayerAliasService.instance.canonical(p.trim()),
        }.toList()
          ..sort();
        if (names.length < 2) continue;
        final key = names.join('|').toLowerCase();
        tables[key] = names;
        count[key] = (count[key] ?? 0) + 1;
      }
    }
    final top = [
      for (final k in count.keys)
        if (count[k]! >= 2) k,
    ]..sort((a, b) => count[b]!.compareTo(count[a]!));
    if (mounted) {
      super.setState(
        () => _usualTables = [for (final k in top.take(3)) tables[k]!],
      );
    }
  }

  /// Une couleur préférée par personne. En cas de doublon, « moi » passe en
  /// premier, puis l'ordre à la table ; les autres gardent une couleur libre.
  void _applyFavourites() {
    final editor = _gridKey.currentState;
    if (editor == null || _useTeams) return;
    final me = PlayerAliasService.instance.meIdentity?.primary;
    final table = editor.buildGrid().activePlayers;
    final ordered = [
      ...table.where((n) => me != null && _canonical(n) == _canonical(me)),
      ...table.where((n) => me == null || _canonical(n) != _canonical(me)),
    ];
    final taken = <int>{};
    for (final name in ordered) {
      final wanted = _favourites[_canonical(name)];
      if (wanted == null || !taken.add(wanted)) continue;
      editor.setPlayerColor(name, wanted);
    }
  }

  Future<void> _setFavourite(String name, int? color) async {
    setState(() {
      final next = {..._favourites};
      if (color == null) {
        next.remove(_canonical(name));
      } else {
        next[_canonical(name)] = color;
      }
      _favourites = next;
    });
    _profileDoc = {..._profileDoc, 'favcolors': _favourites};
    await _profileStore.save(_profileDoc);
  }

  void _seatPlayer(String name) {
    _gridKey.currentState?.addPlayer(name);
    _applyFavourites();
  }

  Future<void> _storeGroups(
    List<({String name, List<String> players})> groups,
  ) async {
    setState(() => _groups = groups);
    _profileDoc = {
      ..._profileDoc,
      'groups': [
        for (final g in groups) {'name': g.name, 'players': g.players},
      ],
    };
    await _profileStore.save(_profileDoc);
  }

  Future<void> _saveGroup() async {
    final name = _groupName.text.trim();
    final players = _liveGrid.activePlayers;
    if (name.isEmpty || players.length < 2) return;
    _groupName.clear();
    setState(() => _namingGroup = false);
    await _storeGroups([
      for (final g in _groups)
        if (g.name != name) g,
      (name: name, players: players),
    ]);
  }

  /// Met ce groupe à la table. Quelqu'un qui a déjà des points reste.
  void _seatGroup(List<String> players) {
    final editor = _gridKey.currentState;
    if (editor == null) return;
    final wanted = players.map(_canonical).toSet();
    final grid = editor.buildGrid();
    for (final name in grid.activePlayers) {
      if (wanted.contains(_canonical(name))) continue;
      if (_pointsOf(grid, name) == null) editor.removePlayer(name);
    }
    final seated = editor.buildGrid().activePlayers.map(_canonical).toSet();
    for (final name in players) {
      if (!seated.contains(_canonical(name))) editor.addPlayer(name);
    }
    _applyFavourites();
  }

  Widget _groupsRow() {
    final table = _liveGrid.activePlayers;
    final saved = {
      for (final g in _groups) (g.players.map(_canonical).toList()..sort()).join('|'),
    };
    final usual = [
      for (final t in _usualTables)
        if (!saved.contains((t.map(_canonical).toList()..sort()).join('|'))) t,
    ];
    if (_groups.isEmpty && usual.isEmpty && table.length < 2) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              for (final g in _groups)
                InputChip(
                  avatar: const Icon(Icons.groups_rounded, size: 18),
                  label: Text(g.name),
                  onPressed: () => _seatGroup(g.players),
                  onDeleted: () => _storeGroups([..._groups]..remove(g)),
                ),
              for (final t in usual)
                ActionChip(
                  avatar: const Icon(Icons.history_rounded, size: 18),
                  label: Text(t.join(' + ')),
                  onPressed: () => _seatGroup(t),
                ),
              if (table.length >= 2)
                TextButton.icon(
                  onPressed: () =>
                      setState(() => _namingGroup = !_namingGroup),
                  icon: const Icon(Icons.bookmark_add_outlined, size: 18),
                  label: const Text('Garder ce groupe'),
                ),
            ],
          ),
          if (_namingGroup)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: TextField(
                controller: _groupName,
                autofocus: true,
                textInputAction: TextInputAction.done,
                decoration: InputDecoration(
                  labelText: 'Nom du groupe (ex. Famille)',
                  suffixIcon: IconButton(
                    tooltip: 'Garder',
                    icon: const Icon(Icons.check_rounded),
                    onPressed: _saveGroup,
                  ),
                ),
                onSubmitted: (_) => _saveGroup(),
              ),
            ),
        ],
      ),
    );
  }

  /// L'éditeur attribue les couleurs : les reprendre dès qu'il est monté.
  void _syncFromEditor() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final live = _gridKey.currentState?.buildGrid();
      if (mounted && live != null) super.setState(() => _grid = live);
    });
  }

  PlayerPhoto? _photoOf(String name) {
    final known = _photos[PlayerAliasService.instance.identityFor(name)?.id];
    if (known != null) return known;
    final friend = _friends
        .where((f) => f.username.toLowerCase() == name.toLowerCase())
        .firstOrNull;
    final url = friend?.avatarUrl;
    return url == null || url.isEmpty
        ? null
        : (url: url, accent: friend!.accentColor);
  }

  Future<void> _storeSheets(List<NamedScorePreset> sheets) async {
    setState(() => _localPresets = sheets);
    _gameDoc = {
      ..._gameDoc,
      'sheets': [for (final p in sheets) p.toJson()],
    };
    await _gameStore.save(_gameDoc);
  }

  Future<void> _saveSheet() async {
    final name = _sheetName.text.trim().isEmpty
        ? _presetName ?? ''
        : _sheetName.text.trim();
    if (name.isEmpty) return;
    _sheetName.clear();
    setState(() => _presetName = name);
    _gameDoc = {
      ..._gameDoc,
      'conditions': {
        ..._storedConditions,
        name: [for (final c in _conditions) c.toJson()],
      },
    };
    await _storeSheets([
      NamedScorePreset(
        name: name,
        confrontation: _confrontation,
        template: _template,
        conditions: [for (final c in _conditions) c.toJson()],
      ),
      for (final p in _localPresets)
        if (p.name != name) p,
    ]);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Feuille « $name » gardée sur ton compte.'),
        ),
      );
    }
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
    _syncFromEditor();
  }

  @override
  void dispose() {
    if (_draftTimer?.isActive ?? false) {
      _draftTimer!.cancel();
      _saveDraft();
    }
    _notes.dispose();
    _target.dispose();
    _newName.dispose();
    _sheetName.dispose();
    _groupName.dispose();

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

  /// Conditions gardées pour ce jeu et cette feuille ; sinon celles de la
  /// feuille, plus les anciennes « façons de gagner » de l'essai.
  Future<void> _loadConditions() async {
    final token = ++_conditionsLoad;
    final prefs = await SharedPreferences.getInstance();
    // Une feuille importée du forum apporte ses conditions avec elle.
    final imported = _presets
        .where((p) => p.name == _presetName && p.conditions.isNotEmpty)
        .firstOrNull;
    final raw = _storedConditions[_conditionsKey] ?? imported?.conditions;
    var next = <VictoryCondition>[];
    if (raw != null) {
      next = VictoryCondition.decode(jsonEncode(raw));
    } else {
      if (_win == BoardgameWinCondition.customTemplate) {
        for (final (i, rule) in _template.rules.indexed) {
          final join = rule.link ??
              (_template.matchAll ? ScoreRuleJoin.and : ScoreRuleJoin.or);
          next.add(
            VictoryCondition.points(
              rule,
              join: i == 0 ? ScoreRuleJoin.or : join,
            ),
          );
        }
      }
      for (final way in WinWaySet.decode(prefs.getString(_waysKey)).ways) {
        if (_computedWay.hasMatch(way.name)) continue;
        next.add(
          VictoryCondition.check(
            way.name,
            join: way.kind == WinWayKind.required
                ? ScoreRuleJoin.and
                : ScoreRuleJoin.or,
          ),
        );
      }
    }
    if (!mounted || token != _conditionsLoad) return;
    super.setState(() {
      _conditions = next;
      _editing = null;
    });
    _applyRules();
  }

  /// La feuille (grille, gagnant, enregistrement) suit les conditions à points.
  void _applyRules() {
    // Hors feuille perso et sans condition à points, les règles de la feuille
    // restent intactes pour quand on y reviendra.
    if (_win != BoardgameWinCondition.customTemplate &&
        !_conditions.any((c) => c.isPoints)) {
      return;
    }
    super.setState(() {
      _template = BoardgameScoreTemplate(
        lines: _template.lines,
        rules: [
          for (final (i, c) in _conditions.indexed)
            if (c.rule != null)
              ScoreRule(
                target: c.rule!.target,
                op: c.rule!.op,
                value: c.rule!.value,
                lineName: c.rule!.lineName,
                cellOp: c.rule!.cellOp,
                cellValue: c.rule!.cellValue,
                link: i == 0 ? null : c.join,
              ),
        ],
      );
    });
  }

  Future<void> _setConditions(List<VictoryCondition> next) async {
    setState(() {
      _conditions = next;
      _editing = null;
      _checked.retainAll([for (final c in next) c.text]);
    });
    _applyRules();
    _gameDoc = {
      ..._gameDoc,
      'conditions': {
        ..._storedConditions,
        _conditionsKey: [for (final c in next) c.toJson()],
      },
    };
    await _gameStore.save(_gameDoc);
  }

  Widget _panel({required List<Widget> children}) => Card(
        margin: const EdgeInsets.only(top: 8),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: children,
          ),
        ),
      );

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
    _syncFromEditor();
    unawaited(_loadConditions());
  }

  BoardgameScoreGrid get _liveGrid =>
      _gridKey.currentState?.buildGrid() ?? _grid;

  List<String> _autoWinners(BoardgameScoreGrid grid) {
    if (_singleCoop || !_scored || !grid.hasScores) return const [];
    final result = VictoryCondition.evaluate(
      _conditions,
      _checked,
      grid,
      _template.lines,
    );
    if (result.needsTap) return const [];
    if (result.hasPoints) {
      final names = <String>[];
      for (final i in result.columns) {
        final team = i < grid.teams.length ? grid.teams[i]?.trim() ?? '' : '';
        final name =
            _useTeams && team.isNotEmpty ? team : grid.players[i].trim();
        if (name.isNotEmpty && !names.contains(name)) names.add(name);
      }
      return names;
    }
    return grid.winnerNames(
      _win,
      targetScore: int.tryParse(_target.text.trim()),
      template: _win == BoardgameWinCondition.customTemplate ? _template : null,
    );
  }

  Widget _face(String name, Color color, double size) => PlayerFace(
        name: name,
        photo: _photoOf(name),
        color: color,
        size: size,
      );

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
          final tint = color(grid.teamColorMap[team], fighters.length);
          fighters.add(VersusFighter(
            name: team,
            color: tint,
            members: members,
            // La liste se remplit ensuite : construite à l'affichage.
            avatar: Builder(
              builder: (_) => Wrap(
                alignment: WrapAlignment.center,
                spacing: 4,
                children: [for (final m in members) _face(m, tint, 40)],
              ),
            ),
          ));
          return members;
        }).add(name);
      } else {
        final tint = color(
          i < grid.playerColors.length ? grid.playerColors[i] : null,
          i,
        );
        fighters.add(VersusFighter(
          name: name,
          color: tint,
          avatar: _face(name, tint, 56),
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

  Widget _sheetFields() => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 8),
          BoardgameTemplateFields(
            showRules: false,
            template: _template,
            onChanged: (next) {
              final editor = _gridKey.currentState;
              editor?.setLineSpecs(next.lines);
              setState(() {
                _template = BoardgameScoreTemplate(
                  lines: editor?.lineSpecs() ?? next.lines,
                  rules: _template.rules,
                );
              });
            },
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _sheetName,
            textInputAction: TextInputAction.done,
            decoration: InputDecoration(
              labelText: 'Nom du template perso',
              helperText: _presetName == null
                  ? null
                  : 'Laisse vide pour mettre à jour « $_presetName »',
              suffixIcon: IconButton(
                tooltip: 'Enregistrer la feuille',
                icon: const Icon(Icons.save_outlined),
                onPressed: _saveSheet,
              ),
            ),
            onSubmitted: (_) => _saveSheet(),
          ),
          if (_presetName != null)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () {
                  var name = '$_presetName (copie)';
                  while (_presets.any((p) => p.name == name)) {
                    name = '$name (copie)';
                  }
                  _sheetName.text = name;
                  _saveSheet();
                },
                icon: const Icon(Icons.copy_rounded, size: 18),
                label: const Text('Dupliquer'),
              ),
            ),
        ],
      );

  Widget _rulesPanel() {
    void apply(VoidCallback change, {bool newLines = false}) =>
        _rebuildEditor(change, newLines: newLines);

    Widget title(String t) => Padding(
          padding: const EdgeInsets.only(top: 4, bottom: 6),
          child: Text(t, style: Theme.of(context).textTheme.labelLarge),
        );

    return _panel(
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
                if (_isCoop) ...[
                  title('Combien d’équipes'),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      ChoiceChip(
                        label: const Text('Une seule, contre le jeu'),
                        selected: !_coopTeams,
                        onSelected: (_) => apply(() => _coopTeams = false),
                      ),
                      ChoiceChip(
                        label: const Text('Plusieurs équipes'),
                        selected: _coopTeams,
                        onSelected: (_) => apply(() => _coopTeams = true),
                      ),
                    ],
                  ),
                ],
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
                      selected: _win == BoardgameWinCondition.customTemplate,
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
                        InputChip(
                          label: Text(p.name),
                          onDeleted: _localPresets.contains(p)
                              ? () => _storeSheets(
                                    [..._localPresets]..remove(p),
                                  )
                              : null,
                          showCheckmark: true,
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
                if (_win == BoardgameWinCondition.customTemplate)
                  _sheetFields(),
                if (_needsTarget) ...[
                  const SizedBox(height: 12),
                  TextField(
                    controller: _target,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Score visé'),
                    onChanged: (_) => setState(() {}),
                  ),
                ],
      ],
    );
  }

  Widget _rulesLine() {
    final how = _win != BoardgameWinCondition.customTemplate
        ? _win.label
        : _presetName == null
            ? 'Feuille personnalisée'
            : 'Feuille perso « $_presetName »';
    final date = DateFormat('d MMM', 'fr_FR').format(_date);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            ActionChip(
              avatar: Icon(
                _rulesOpen
                    ? Icons.expand_less
                    : _win == BoardgameWinCondition.customTemplate
                        ? Icons.assignment_outlined
                        : Icons.tune_rounded,
                size: 18,
              ),
              label: Text('${_confrontation.label} · $how'),
              onPressed: () => setState(() => _rulesOpen = !_rulesOpen),
            ),
            ActionChip(
              avatar: const Icon(Icons.calendar_today_outlined, size: 16),
              label: Text(date),
              onPressed: _pickDate,
            ),
          ],
        ),
        if (_rulesOpen) _rulesPanel(),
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

    var games = await loadAllGameSessions();
    if (games.isEmpty) {
      games = [(title: widget.item.title, sessions: _sessions)];
    }
    if (!mounted) return null;
    final same = await showNamesakeDialog(context, name: known, games: games);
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

  Future<void> _togglePlayer(String name) async {
    final editor = _gridKey.currentState;
    if (editor == null) return;
    final grid = editor.buildGrid();
    final seated = grid.activePlayers
        .where((n) => _canonical(n) == _canonical(name))
        .firstOrNull;
    if (seated == null) {
      _seatPlayer(name);
      return;
    }
    final points = _pointsOf(grid, seated);
    if (points != null) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('Retirer $seated ?'),
          content: Text('Ses $points points déjà saisis seront effacés.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Garder'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Retirer'),
            ),
          ],
        ),
      );
      if (ok != true || !mounted) return;
    }
    _gridKey.currentState?.removePlayer(seated);
  }

  /// Total saisi dans la colonne du joueur, ou null s'il n'a rien.
  int? _pointsOf(BoardgameScoreGrid grid, String name) {
    final i = grid.players.indexWhere((p) => p.trim() == name);
    if (i < 0) return null;
    int? total;
    for (final round in grid.rounds) {
      final value = i < round.scores.length ? round.scores[i] : null;
      if (value != null) total = (total ?? 0) + value;
    }
    return total;
  }

  Future<void> _addTypedPlayer() async {
    final typed = _newName.text.trim();
    if (typed.isEmpty) return;
    final name = await _resolveNewName(typed);
    if (name == null || !mounted) return;
    _newName.clear();
    setState(() {
      _newOpen = false;
      _colorFor = _useTeams ? null : name;
    });
    _seatPlayer(name);
  }

  /// Carte d'un joueur assis : sa couleur est celle de sa colonne de score.
  Widget _seat(String name, Color color) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      key: ValueKey('seat-$name'),
      color: color.withValues(alpha: 0.22),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: color, width: 1.5),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!_useTeams)
            IconButton(
              tooltip: 'Couleur de $name',
              visualDensity: VisualDensity.compact,
              icon: Icon(Icons.palette_rounded, size: 18, color: color),
              onPressed: () => setState(
                () => _colorFor = _colorFor == name ? null : name,
              ),
            )
          else
            const SizedBox(width: 14),
          if (_photoOf(name) != null) ...[
            _face(name, color, 28),
            const SizedBox(width: 6),
          ],
          Text(
            name,
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
          ),
          IconButton(
            tooltip: 'Retirer $name',
            visualDensity: VisualDensity.compact,
            icon: Icon(
              Icons.close_rounded,
              size: 16,
              color: scheme.onSurfaceVariant,
            ),
            onPressed: () => _togglePlayer(name),
          ),
        ],
      ),
    );
  }

  Widget _swatches(String name) {
    final current = _gridKey.currentState?.colorIndexOf(name);
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Couleur de $name'),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (var i = 0; i < kBoardgameColumnPalette.length; i++)
                InkWell(
                  key: ValueKey('swatch-$i'),
                  borderRadius: BorderRadius.circular(10),
                  onTap: () {
                    _gridKey.currentState?.setPlayerColor(name, i);
                    // La préférée suit le dernier choix si elle est gardée.
                    if (_favourites.containsKey(_canonical(name))) {
                      _setFavourite(name, i);
                    }
                    setState(() {});
                  },
                  child: Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: kBoardgameColumnPalette[i],
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: current == i
                            ? scheme.onSurface
                            : Colors.transparent,
                        width: 2.5,
                      ),
                    ),
                    child: current == i
                        ? const Icon(Icons.check_rounded, color: Colors.white)
                        : null,
                  ),
                ),
            ],
          ),
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            dense: true,
            title: Text('Toujours cette couleur pour $name'),
            value: _favourites.containsKey(_canonical(name)),
            onChanged: (on) => _setFavourite(
              name,
              on == true ? _gridKey.currentState?.colorIndexOf(name) : null,
            ),
          ),
        ],
      ),
    );
  }

  Widget _playerPicker() {
    final grid = _liveGrid;
    final table = grid.activePlayers;
    final seated = table.map(_canonical).toSet();
    final free = [
      for (final n in _people)
        if (!seated.contains(_canonical(n))) n,
    ];
    const limit = 6;
    Color color(String name) {
      final i = grid.players.indexWhere((p) => p.trim() == name);
      if (_useTeams && i >= 0 && i < grid.teams.length) {
        final team = grid.teamColorMap[grid.teams[i]?.trim() ?? ''];
        if (team != null) {
          return kBoardgameColumnPalette[
              team % kBoardgameColumnPalette.length];
        }
      }
      final index =
          i >= 0 && i < grid.playerColors.length ? grid.playerColors[i] : null;
      return kBoardgameColumnPalette[
          (index ?? (i < 0 ? 0 : i)) % kBoardgameColumnPalette.length];
    }

    Widget suggestion(String name) => ActionChip(
          avatar: _photoOf(name) == null
              ? null
              : _face(name, Theme.of(context).colorScheme.outline, 24),
          label: Text(name),
          labelPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
          onPressed: () => _togglePlayer(name),
        );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _sectionTitle(
          seated.isEmpty ? 'Qui joue ?' : 'À la table · ${seated.length}',
        ),
        if (table.isNotEmpty) ...[
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [for (final n in table) _seat(n, color(n))],
          ),
          if (_colorFor != null && table.contains(_colorFor))
            _swatches(_colorFor!),
          const SizedBox(height: 12),
        ],
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            for (final n in _othersOpen ? free : free.take(limit))
              suggestion(n),
            if (free.length > limit)
              TextButton(
                onPressed: () => setState(() => _othersOpen = !_othersOpen),
                child: Text(
                  _othersOpen ? 'Réduire' : '+ ${free.length - limit} autres',
                ),
              ),
            TextButton.icon(
              key: const ValueKey('new_player'),
              onPressed: () => setState(() => _newOpen = !_newOpen),
              icon: const Icon(Icons.person_add_alt_1, size: 18),
              label: const Text('Nouveau'),
            ),
          ],
        ),
        if (_newOpen)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: TextField(
              controller: _newName,
              autofocus: true,
              maxLength: 18,
              textInputAction: TextInputAction.done,
              textCapitalization: TextCapitalization.words,
              decoration: InputDecoration(
                labelText: 'Nom du joueur',
                counterText: '',
                suffixIcon: IconButton(
                  tooltip: 'Ajouter',
                  icon: const Icon(Icons.check_rounded),
                  onPressed: _addTypedPlayer,
                ),
              ),
              onSubmitted: (_) => _addTypedPlayer(),
            ),
          ),
        if (_newOpen) ...[
          for (final friends in [
            [
              for (final f in _friends)
                if (!seated.contains(_canonical(f.username))) f,
            ],
          ])
            if (friends.isNotEmpty) ...[
              const SizedBox(height: 8),
              const Text('Mes amis sur l’app'),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final f in friends)
                    ActionChip(
                      avatar: _face(
                        f.username,
                        Theme.of(context).colorScheme.outline,
                        24,
                      ),
                      label: Text(f.username),
                      onPressed: () {
                        setState(() => _newOpen = false);
                        unawaited(
                          PlayerAliasService.instance.linkFriend(
                            PlayerAliasService.instance.canonical(f.username),
                            profileId: f.profileId,
                            username: f.username,
                          ),
                        );
                        // Le nom déjà utilisé pour ce compte, sinon le pseudo.
                        _seatPlayer(
                          PlayerAliasService.instance.canonical(f.username),
                        );
                      },
                    ),
                ],
              ),
            ],
        ],
        _groupsRow(),
      ],
    );
  }

  Widget _sectionTitle(String text) => Padding(
        padding: const EdgeInsets.only(top: 18, bottom: 8),
        child: Text(
          text,
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
              ),
        ),
      );

  Widget _conditionEditor(int index) => ConditionEditor(
        key: ValueKey('condition-editor-$index'),
        initial: index < 0 ? null : _conditions[index],
        first: index == 0 || _conditions.isEmpty,
        allowPoints: _scored,
        lines: [
          for (final round in _liveGrid.rounds)
            if ((round.label?.trim() ?? '').isNotEmpty) round.label!.trim(),
        ],
        onCancel: () => setState(() => _editing = null),
        onDelete: index < 0
            ? null
            : () => _setConditions([..._conditions]..removeAt(index)),
        onSave: (condition) {
          final next = [..._conditions];
          index < 0 ? next.add(condition) : next[index] = condition;
          _setConditions(next);
        },
      );

  /// Carte sobre : les points la verdissent seuls, le reste se coche.
  Widget _conditionCard(int index, BoardgameScoreGrid grid) {
    final scheme = Theme.of(context).colorScheme;
    const green = Color(0xFF2E9E5B);
    final condition = _conditions[index];
    var who = const <String>[];
    if (condition.rule != null) {
      who = [
        for (final i in VictoryCondition.columnsMeeting(
          condition.rule!,
          grid,
          _template.lines,
        ))
          grid.players[i].trim(),
      ];
    }
    final on = condition.isPoints
        ? who.isNotEmpty
        : _checked.contains(condition.text);
    return Material(
      key: ValueKey('condition-$index'),
      color: on ? green : scheme.surfaceContainerHighest,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: condition.isPoints
            ? null
            : () => setState(() {
                  on
                      ? _checked.remove(condition.text)
                      : _checked.add(condition.text!);
                }),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 6, 4, 6),
          child: Row(
            children: [
              Icon(
                condition.isPoints
                    ? Icons.calculate_outlined
                    : on
                        ? Icons.check_box_rounded
                        : Icons.check_box_outline_blank_rounded,
                size: 20,
                color: on ? Colors.white : scheme.onSurfaceVariant,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      condition.label,
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        color: on ? Colors.white : null,
                      ),
                    ),
                    if (who.isNotEmpty)
                      Text(
                        'atteint par ${who.join(', ')}',
                        style: const TextStyle(
                          fontSize: 12,
                          color: Colors.white70,
                        ),
                      ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Modifier la condition',
                icon: Icon(
                  Icons.edit_outlined,
                  size: 18,
                  color: on ? Colors.white : scheme.onSurfaceVariant,
                ),
                onPressed: () => setState(() => _editing = index),
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _conditionsBlock(BoardgameScoreGrid grid) {
    final theme = Theme.of(context);
    // Motif libre d'une ancienne partie : affiché tel quel.
    final old = widget.initial?.winReason;
    final showOld = old != null &&
        !_autoReason.hasMatch(old) &&
        !_conditions.any((c) => c.text == old);
    return [
      Text(
        'Comment on gagne ?',
        style: theme.textTheme.titleMedium?.copyWith(
          fontWeight: FontWeight.w800,
        ),
      ),
      const SizedBox(height: 8),
      if (showOld)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text('Motif noté à l’époque : $old'),
        ),
      for (final (i, condition) in _conditions.indexed) ...[
        if (i > 0)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Text(
              condition.join == ScoreRuleJoin.and ? 'ET' : 'OU',
              textAlign: TextAlign.center,
              style: theme.textTheme.labelMedium,
            ),
          ),
        _editing == i ? _conditionEditor(i) : _conditionCard(i, grid),
      ],
      if (_editing == -1)
        _conditionEditor(-1)
      else
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            key: const ValueKey('add_condition'),
            onPressed: () => setState(() => _editing = -1),
            icon: const Icon(Icons.add, size: 18),
            label: const Text('Ajouter une condition'),
          ),
        ),
      if (_instant)
        Text(
          'Touche le gagnant dans le VS.',
          style: TextStyle(
            fontWeight: FontWeight.w700,
            color: theme.colorScheme.primary,
          ),
        ),
    ];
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
          _singleCoop ? 'Alors ?' : 'Qui a gagné ?',
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 8),
        if (_singleCoop)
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
            softBadge: true,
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
        const SizedBox(height: 16),
        ..._conditionsBlock(grid),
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
    final winner = _singleCoop
        ? null
        : _forcedWinner ?? (auto.isEmpty ? null : auto.join(' & '));
    var reason = [
      for (final c in _conditions)
        if (c.text != null && _checked.contains(c.text)) c.text!,
      if (VictoryCondition.evaluate(
        _conditions,
        _checked,
        grid,
        _template.lines,
      ).columns.isNotEmpty)
        ?_template.matchSummary(grid),
    ].join(WinWaySet.separator);
    final old = widget.initial?.winReason;
    if (reason.isEmpty && old != null && !_autoReason.hasMatch(old)) {
      reason = old;
    }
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
      coopVictory: _singleCoop ? _coopWon : null,
      coopTeamCount: !_isCoop
          ? null
          : _coopTeams
              ? {
                  for (final t in grid.teams)
                    if (t != null && t.trim().isNotEmpty) t.trim(),
                }.length
              : 1,
      winnerManuallyForced: _forcedWinner != null || _instant,
      winReason: reason.isEmpty ? null : reason,
      notes: _notes.text.trim().isEmpty ? null : _notes.text.trim(),
      targetScore: _needsTarget ? int.tryParse(_target.text.trim()) : null,
      scoreTemplate:
          _win == BoardgameWinCondition.customTemplate ? _template : null,
      presetName: _presetName,
      createdAt: _createdAt,
      shareId: _shareId,
    );
  }

  /// Les parties du jeu, sans celle qu'on est en train de rejouer : sinon
  /// l'écran de fin la compterait deux fois.
  List<BoardgamePlaySession> get _otherSessions {
    final initial = widget.initial;
    if (initial == null) return _sessions;
    final wanted = jsonEncode(initial.toJson());
    final index =
        _sessions.indexWhere((s) => jsonEncode(s.toJson()) == wanted);
    return index < 0 ? _sessions : ([..._sessions]..removeAt(index));
  }

  bool get _editingPlay => widget.initial != null;
  bool get _unfinished => widget.initial?.isInProgress ?? true;

  void _say(String message) => ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message)),
      );

  Future<void> _finish({bool inProgress = false}) async {
    if (_saving) return;
    await _ready.future;
    if (!mounted) return;
    final grid = _liveGrid;
    final players = grid.activePlayers;
    if (players.isEmpty) return _say('Ajoute au moins un joueur.');
    if (!inProgress && _singleCoop && _coopWon == null) {
      return _say('Indique victoire ou défaite.');
    }
    if (_needsTarget && int.tryParse(_target.text.trim()) == null) {
      return _say('Indique le score à atteindre.');
    }
    var session = _session(grid, players);
    final original = widget.initial;
    final baseline = _baseline;
    if (original != null && baseline != null) {
      session = mergePlayEdit(
        original: original,
        baseline: baseline,
        now: session,
      );
    }
    session = session.copyWith(
      shareId: session.shareId ?? _shareId,
      // Une partie déjà finie que l'on corrige reste finie.
      status: inProgress
          ? BoardgamePlayStatus.inProgress
          : BoardgamePlayStatus.finished,
    );
    _saving = true;
    try {
      await PartiesTrialStore.locked(() => widget.onSave(session));
    } catch (_) {
      _saving = false;
      if (mounted) {
        _say('Partie non enregistrée. Vérifie la connexion et réessaie.');
      }
      return;
    }
    _finished = true;
    _draftTimer?.cancel();
    if (!_editingPlay) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_draftKey);
    }
    unawaited(_share(session));
    if (!mounted) return;
    var again = false;
    if (!inProgress && _unfinished) {
      again = await Navigator.push<bool>(
            context,
            MaterialPageRoute(
              builder: (_) => PlayV2EndPage(
                gameTitle: widget.item.title,
                session: session,
                previous: _otherSessions,
                fighters: _fighters(grid),
                winners: _winnerNames(_autoWinners(grid)),
              ),
            ),
          ) ==
          true;
      if (!mounted) return;
    }
    Navigator.pop(context, again ? session : null);
  }

  /// Prévient les amis reliés, comme la 1.0 (sans doublon).
  Future<void> _share(BoardgamePlaySession session) async {
    try {
      await PlayShareService.instance.shareFinishedPlay(
        session: session,
        gameTitle: widget.item.title,
        bggId: widget.item.metadata?['bgg_id']?.toString(),
        imageUrl: widget.item.imageUrl,
      );
    } catch (_) {
      // Hors ligne ou hors compte : la partie, elle, est enregistrée.
    }
  }

  Widget _finishButton() => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          FilledButton.icon(
            style:
                FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
            onPressed: _finish,
            icon: Icon(_unfinished ? Icons.flag_rounded : Icons.save_rounded),
            label: Text(
              _unfinished ? 'Finir la partie' : 'Enregistrer les modifications',
            ),
          ),
          if (_unfinished)
            TextButton(
              onPressed: () => _finish(inProgress: true),
              child: const Text('Enregistrer sans finir'),
            ),
        ],
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.item.title)),
      // Une partie à modifier attend d'être chargée : une retouche faite
      // avant passerait pour son état d'origine.
      body: AbsorbPointer(
        absorbing: _editingPlay && !_ready.isCompleted,
        child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_editingPlay && !_ready.isCompleted)
            const LinearProgressIndicator(),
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
                      // Pas de coupe tant qu'une case liée par ET manque.
                      winnersOf: _conditions.any((c) => c.isPoints)
                          ? (grid) => VictoryCondition.evaluate(
                                _conditions,
                                _checked,
                                grid,
                                _template.lines,
                              ).columns
                          : null,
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
                      resolveNewName: _resolveNewName,
                      hideRoster: true,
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
                    _playerPicker(),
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
      ),
    );
  }
}
