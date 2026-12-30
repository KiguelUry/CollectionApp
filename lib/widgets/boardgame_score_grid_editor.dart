import 'dart:math';

import 'package:flutter/material.dart';
import '../utils/platform_input.dart';
import 'package:flutter/services.dart';

import '../models/boardgame_score_grid.dart';
import '../models/friend_choice.dart';
import '../services/player_alias_service.dart';
import 'friend_identity.dart';

void dismissScoreFocus([PointerDownEvent? _]) {
  FocusManager.instance.primaryFocus?.unfocus();
}

const Color _teamOverColor = Color(0xFFE57373);
const Color _teamOverFill = Color(0x1FE57373);

/// Palette de 20 couleurs contrastées pour colonnes joueur / équipe.
const List<Color> kBoardgameColumnPalette = [
  Color(0xFFE57373),
  Color(0xFF64B5F6),
  Color(0xFF81C784),
  Color(0xFFFFB74D),
  Color(0xFF8D6E63),
  Color(0xFF4DD0E1),
  Color(0xFFA1887F),
  Color(0xFF00897B),
  Color(0xFF4DB6AC),
  Color(0xFFFF8A65),
  Color(0xFF00838F),
  Color(0xFFAED581),
  Color(0xFFFFD54F),
  Color(0xFFF06292),
  Color(0xFF4FC3F7),
  Color(0xFFDCE775),
  Color(0xFFFF8A80),
  Color(0xFF80CBC4),
  Color(0xFF6D4C41),
  Color(0xFFFFCC80),
];

const kFirstPlayerBadge = '🎲 1er';

/// Pastille « 🎲 1er » du joueur qui commence.
/// Libère des contrôleurs quand la feuille est vraiment démontée
/// (après l'animation de fermeture, pas au retour de `showModalBottomSheet`).
class _DisposeOnUnmount extends StatefulWidget {
  final VoidCallback onDispose;
  final Widget child;

  const _DisposeOnUnmount({required this.onDispose, required this.child});

  @override
  State<_DisposeOnUnmount> createState() => _DisposeOnUnmountState();
}

class _DisposeOnUnmountState extends State<_DisposeOnUnmount> {
  @override
  void dispose() {
    widget.onDispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class FirstPlayerBadge extends StatelessWidget {
  const FirstPlayerBadge({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
      decoration: BoxDecoration(
        color: scheme.surface.withValues(alpha: 0.85),
        borderRadius: BorderRadius.circular(6),
      ),
      child: const Text(
        kFirstPlayerBadge,
        style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800),
      ),
    );
  }
}

/// Éditeur grille + gestionnaire de joueurs externe.
class BoardgameScoreGridEditor extends StatefulWidget {
  final BoardgameScoreGrid initialGrid;
  final bool enabled;
  final bool useTeams;
  /// 1 contre tous : deux camps verrouillés (1 et N-1).
  final bool oneVsAll;
  final BoardgameScoreTemplate? template;
  final BoardgameWinCondition winCondition;
  final int? targetScore;

  /// Colonnes à couronner, quand l'hôte a ses propres conditions.
  final Set<int> Function(BoardgameScoreGrid grid)? winnersOf;
  final ValueChanged<bool>? onTeamsChanged;
  final Future<String?> Function()? onPickPlayer;
  final bool showScoreTable;
  final List<String> suggestedPlayerNames;
  /// Configuration au-dessus des joueurs (menus, modèle).
  final Widget? leading;
  /// Gagnant, motif, notes. À gauche de la grille sur grand écran.
  final Widget? trailing;
  /// Grille collée à droite quand la largeur le permet.
  final bool wideLayout;
  final VoidCallback? onQuickSave;

  /// Amis de l'app proposés dans « Ajouter un joueur ».
  final List<FriendChoice> friendChoices;

  /// Appelé quand un joueur ajouté est lié à un compte ami.
  final void Function(String playerName, FriendChoice friend)? onFriendLinked;

  /// Injectable pour les tests (tirage « Qui commence ? »).
  final Random? random;

  /// Scores ou joueurs modifiés (recalcul gagnant auto côté parent).
  final VoidCallback? onScoresChanged;

  /// Saisie des cases au pavé de gros chiffres plutôt qu'au clavier.
  final bool scorePad;

  /// Vérifie un nom tapé à la main (homonymes). Renvoie le nom à utiliser,
  /// ou null pour renoncer.
  final Future<String?> Function(String typed)? resolveNewName;

  /// L'écran hôte affiche et ajoute lui-même les joueurs.
  final bool hideRoster;

  const BoardgameScoreGridEditor({
    super.key,
    required this.initialGrid,
    this.enabled = true,
    this.useTeams = false,
    this.oneVsAll = false,
    this.template,
    this.winCondition = BoardgameWinCondition.highest,
    this.targetScore,
    this.winnersOf,
    this.onTeamsChanged,
    this.onPickPlayer,
    this.showScoreTable = true,
    this.suggestedPlayerNames = const [],
    this.leading,
    this.trailing,
    this.wideLayout = false,
    this.onQuickSave,
    this.friendChoices = const [],
    this.onFriendLinked,
    this.random,
    this.onScoresChanged,
    this.scorePad = false,
    this.resolveNewName,
    this.hideRoster = false,
  });

  @override
  BoardgameScoreGridEditorState createState() =>
      BoardgameScoreGridEditorState();
}

class BoardgameScoreGridEditorState extends State<BoardgameScoreGridEditor> {
  late List<TextEditingController> _playerControllers;
  late List<TextEditingController> _roundLabelControllers;
  late List<List<TextEditingController>> _cellControllers;
  late List<TextEditingController> _teamControllers;
  late List<int?> _playerColorIndices;
  late List<TextEditingController> _definedTeamControllers;
  final Map<String, int> _teamColorIndices = {};
  late TeamScoreMode _teamScoreMode;
  final _newPlayerController = TextEditingController();
  final _newTeamController = TextEditingController();
  int? _newPlayerColorIndex;
  late int _revision;
  bool _hideTotals = false;
  /// false = joueurs en colonnes (défaut) ; true = joueurs en lignes.
  bool _playersAsRows = false;
  TextEditingController? _firstPlayer;
  int? _drawHighlight;
  bool _drawingFirst = false;
  bool _applyingSpecs = false;
  double _minColWidth = 72;
  final _gridHScroll = ScrollController();
  final _gridVScroll = ScrollController();
  bool _gridPointerDragging = false;
  int _plannedPlayers = 4;
  bool _teamsOpen = true;
  final List<_TeamSeat> _plans = [];
  late List<bool> _roundMalus;

  @override
  void initState() {
    super.initState();
    _initControllers(widget.initialGrid);
    _resetPlans();
  }

  @override
  void didUpdateWidget(BoardgameScoreGridEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.useTeams && !widget.useTeams) {
      _assignSoloColors();
      return;
    }
    if (oldWidget.oneVsAll != widget.oneVsAll ||
        oldWidget.useTeams != widget.useTeams) {
      _resetPlans();
      if (widget.useTeams) _applyTeamColorsToPlayers();
    }
  }

  @override
  void dispose() {
    _newPlayerController.dispose();
    _newTeamController.dispose();
    _gridHScroll.dispose();
    _gridVScroll.dispose();
    _disposeControllers();
    super.dispose();
  }

  void _initControllers(BoardgameScoreGrid grid) {
    _playerControllers = grid.players
        .map((p) => TextEditingController(text: p))
        .toList();
    _roundLabelControllers = grid.rounds
        .map((r) => TextEditingController(text: r.label ?? ''))
        .toList();
    _roundMalus = [for (final round in grid.rounds) round.malus];
    final width = grid.players.length;
    _cellControllers = [
      for (final round in grid.rounds)
        [
          for (var c = 0; c < width; c++)
            TextEditingController(
              text: c < round.scores.length
                  ? (round.scores[c]?.toString() ?? '')
                  : '',
            ),
        ],
    ];
    final teams = grid.teams.length == grid.players.length
        ? grid.teams
        : List<String?>.filled(grid.players.length, null);
    _teamControllers = teams
        .map((t) => TextEditingController(text: t ?? ''))
        .toList();
    _playerColorIndices = grid.playerColors.length == grid.players.length
        ? List<int?>.from(grid.playerColors)
        : List<int?>.filled(grid.players.length, null, growable: true);
    _teamScoreMode = grid.teamScoreMode;
    _definedTeamControllers = grid
        .uniqueTeamNames()
        .map((n) => TextEditingController(text: n))
        .toList();
    _teamColorIndices.clear();
    _teamColorIndices.addAll(grid.teamColorMap);
    for (var i = 0; i < _teamControllers.length; i++) {
      final team = _teamControllers[i].text.trim();
      final ci = _playerColorIndices[i];
      if (team.isNotEmpty && ci != null) {
        _teamColorIndices.putIfAbsent(team, () => ci);
      }
    }
    for (final c in _definedTeamControllers) {
      final name = c.text.trim();
      if (name.isNotEmpty && !_teamColorIndices.containsKey(name)) {
        final next = _pickNextColorIndex();
        if (next >= 0) _teamColorIndices[name] = next;
      }
    }
    _revision = 0;
  }

  void _disposeControllers() {
    for (final c in _playerControllers) {
      c.dispose();
    }
    for (final c in _roundLabelControllers) {
      c.dispose();
    }
    for (final row in _cellControllers) {
      for (final c in row) {
        c.dispose();
      }
    }
    for (final c in _teamControllers) {
      c.dispose();
    }
    for (final c in _definedTeamControllers) {
      c.dispose();
    }
  }

  /// Couleur libre au hasard ; `-1` si la palette est saturée.
  int _pickNextColorIndex() {
    final used = <int>{
      ..._playerColorIndices.whereType<int>(),
      ..._teamColorIndices.values,
    };
    final free = <int>[
      for (var i = 0; i < kBoardgameColumnPalette.length; i++)
        if (!used.contains(i)) i,
    ];
    if (free.isEmpty) return -1;
    return free[Random().nextInt(free.length)];
  }

  Color _colorForColumn(int index) {
    if (widget.useTeams) {
      final team = index < _teamControllers.length
          ? _teamControllers[index].text.trim()
          : '';
      if (team.isNotEmpty) {
        final ci = _teamColorIndices[team];
        if (ci != null && ci >= 0 && ci < kBoardgameColumnPalette.length) {
          return kBoardgameColumnPalette[ci];
        }
      }
    }
    final ci = index < _playerColorIndices.length
        ? _playerColorIndices[index]
        : null;
    if (ci != null && ci >= 0 && ci < kBoardgameColumnPalette.length) {
      return kBoardgameColumnPalette[ci];
    }
    return kBoardgameColumnPalette[index % kBoardgameColumnPalette.length];
  }

  void _applyTeamColor(String team, int colorIndex) {
    _teamColorIndices[team] = colorIndex;
    for (var i = 0; i < _teamControllers.length; i++) {
      if (_teamControllers[i].text.trim() == team) {
        _playerColorIndices[i] = colorIndex;
      }
    }
  }

  String? get _selectedTeamForColor {
    if (!widget.useTeams) return null;
    final fromDropdown = _newTeamController.text.trim();
    if (fromDropdown.isNotEmpty) return fromDropdown;
    return null;
  }

  bool _isColorAvailable(int i, {int? forPlayerIndex, String? forTeam}) {
    if (widget.useTeams) {
      final team = forTeam ?? _selectedTeamForColor;
      if (team != null && team.isNotEmpty && _teamColorIndices[team] == i) {
        return true;
      }
      return !_teamColorIndices.values.contains(i);
    }
    for (var p = 0; p < _playerColorIndices.length; p++) {
      if (forPlayerIndex != null && p == forPlayerIndex) continue;
      if (_playerColorIndices[p] == i) return false;
    }
    return true;
  }

  void _deferRefresh(void Function() fn) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      fn();
      _localRefresh();
    });
  }

  TextEditingController _cellController(int row, int col) {
    while (_cellControllers.length <= row) {
      _cellControllers.add([]);
    }
    final line = _cellControllers[row];
    while (line.length <= col) {
      line.add(TextEditingController());
    }
    return line[col];
  }

  String _cellText(int row, int col) {
    if (row < 0 || row >= _cellControllers.length) return '';
    final line = _cellControllers[row];
    if (col < 0 || col >= line.length) return '';
    return line[col].text.trim();
  }

  int liveColumnTotal(int col) {
    var sum = 0;
    var any = false;
    for (var r = 0; r < _roundLabelControllers.length; r++) {
      final raw = _cellText(r, col);
      final value = int.tryParse(raw);
      if (value == null) continue;
      any = true;
      sum += r < _roundMalus.length && _roundMalus[r] ? -value : value;
    }
    return any ? sum : 0;
  }

  List<String> contenderNames() {
    final names = <String>[];
    for (final controller in _playerControllers) {
      final name = controller.text.trim();
      if (name.isNotEmpty && !names.contains(name)) names.add(name);
    }
    return names;
  }

  BoardgameScoreGrid buildGrid() {
    final players = _playerControllers.map((c) => c.text).toList();
    final teams = _teamControllers.map((c) {
      final t = c.text.trim();
      return t.isEmpty ? null : t;
    }).toList();
    final rounds = <BoardgameScoreRound>[];
    for (var r = 0; r < _roundLabelControllers.length; r++) {
      final scores = <int?>[];
      for (var c = 0; c < _playerControllers.length; c++) {
        final raw = _cellText(r, c);
        scores.add(raw.isEmpty ? null : int.tryParse(raw));
      }
      rounds.add(
        BoardgameScoreRound(
          label: _roundLabelControllers[r].text.trim().isEmpty
              ? null
              : _roundLabelControllers[r].text.trim(),
          scores: scores,
          malus: r < _roundMalus.length && _roundMalus[r],
        ),
      );
    }
    return BoardgameScoreGrid(
      players: players,
      rounds: rounds,
      teams: teams,
      playerColors: List<int?>.from(_playerColorIndices),
      teamColorMap: Map<String, int>.from(_teamColorIndices),
      teamScoreMode: _teamScoreMode,
    );
  }

  void _resetPlans() {
    _plans.clear();
    if (!widget.useTeams) return;
    final existing = <String, int>{};
    for (final c in _teamControllers) {
      final name = c.text.trim();
      if (name.isEmpty) continue;
      existing[name] = (existing[name] ?? 0) + 1;
    }
    if (widget.oneVsAll) {
      final n = _playerControllers.isEmpty
          ? 4
          : _playerControllers.length.clamp(2, 24);
      _plannedPlayers = n;
      _plans.add(_TeamSeat('Seul', 1));
      _plans.add(_TeamSeat('Les autres', n - 1));
    } else if (existing.isNotEmpty) {
      for (final e in existing.entries) {
        _plans.add(_TeamSeat(e.key, e.value));
      }
      _plannedPlayers = existing.values.fold<int>(0, (a, b) => a + b);
      if (_plannedPlayers < 2) _plannedPlayers = 2;
    } else {
      _plannedPlayers = 4;
      _rebalance(2);
      return;
    }
    _syncDefinedTeams();
  }

  void _rebalance(int teamCount) {
    final count = widget.oneVsAll ? 2 : teamCount.clamp(1, 8);
    final seats = widget.oneVsAll
        ? [1, (_plannedPlayers - 1).clamp(1, 24)]
        : _balancedSeats(_plannedPlayers, count);
    final names = [for (final p in _plans) p.name];
    _plans.clear();
    for (var i = 0; i < seats.length; i++) {
      final fallback = widget.oneVsAll
          ? (i == 0 ? 'Seul' : 'Les autres')
          : 'Équipe ${String.fromCharCode(65 + i)}';
      _plans.add(_TeamSeat(i < names.length && names[i].isNotEmpty ? names[i] : fallback, seats[i]));
    }
    _syncDefinedTeams();
    final kept = {for (final plan in _plans) plan.name};
    for (var i = 0; i < _teamControllers.length; i++) {
      final team = _teamControllers[i].text.trim();
      if (team.isEmpty || kept.contains(team)) {
        final color = _teamColorIndices[team];
        if (color != null && i < _playerColorIndices.length) {
          _playerColorIndices[i] = color;
        }
        continue;
      }
      final next = _firstFreeTeam() ?? _plans.first.name;
      _teamControllers[i].text = next;
      final color = _teamColorIndices[next];
      if (color != null && i < _playerColorIndices.length) {
        _playerColorIndices[i] = color;
      }
    }
  }

  void _setTeamScoreMode(TeamScoreMode next) {
    if (_teamScoreMode == TeamScoreMode.shared &&
        next == TeamScoreMode.divided) {
      final seen = <String>{};
      for (var i = 0; i < _teamControllers.length; i++) {
        final team = _teamControllers[i].text.trim();
        if (team.isEmpty || seen.add(team)) continue;
        for (final row in _cellControllers) {
          if (i < row.length) row[i].text = '0';
        }
      }
    }
    setState(() => _teamScoreMode = next);
    _localRefresh();
  }

  void _assignSoloColors() {
    final free = <int>[
      for (var c = 0; c < kBoardgameColumnPalette.length; c++) c,
    ]..shuffle(Random());
    for (var i = 0; i < _playerControllers.length; i++) {
      final chosen = free.isNotEmpty
          ? free.removeAt(0)
          : i % kBoardgameColumnPalette.length;
      if (i < _playerColorIndices.length) _playerColorIndices[i] = chosen;
    }
  }

  void _applyTeamColorsToPlayers() {
    for (var i = 0; i < _teamControllers.length && i < _playerColorIndices.length; i++) {
      final color = _teamColorIndices[_teamControllers[i].text.trim()];
      if (color != null) _playerColorIndices[i] = color;
    }
  }

  List<int> _balancedSeats(int players, int teams) {
    final n = players < teams ? teams : players;
    final base = n ~/ teams;
    final extra = n % teams;
    return [for (var i = 0; i < teams; i++) base + (i < extra ? 1 : 0)];
  }

  void _syncDefinedTeams() {
    for (final c in _definedTeamControllers) {
      c.dispose();
    }
    _definedTeamControllers = [
      for (final p in _plans) TextEditingController(text: p.name),
    ];
    for (final p in _plans) {
      _teamColorIndices.putIfAbsent(p.name, () {
        final next = _pickNextColorIndex();
        return next >= 0 ? next : 0;
      });
    }
  }

  int _filled(String team) {
    var n = 0;
    for (final c in _teamControllers) {
      if (c.text.trim() == team) n++;
    }
    return n;
  }

  String? _firstFreeTeam() {
    if (widget.hideRoster && !widget.oneVsAll && _plans.isNotEmpty) {
      return _plans
          .reduce((a, b) => _filled(b.name) < _filled(a.name) ? b : a)
          .name;
    }
    for (final p in _plans) {
      if (_filled(p.name) < p.seats) return p.name;
    }
    return _plans.isEmpty ? null : _plans.first.name;
  }

  void _renamePlan(int index, String next) {
    final name = next.trim();
    if (name.isEmpty || index < 0 || index >= _plans.length) return;
    final previous = _plans[index].name;
    if (previous == name) return;
    final color = _teamColorIndices.remove(previous);
    _plans[index].name = name;
    if (color != null) _teamColorIndices[name] = color;
    for (final c in _teamControllers) {
      if (c.text.trim() == previous) c.text = name;
    }
    if (index < _definedTeamControllers.length) {
      _definedTeamControllers[index].text = name;
    }
    _localRefresh();
  }

  void _movePlayer(int playerIndex, String team, {bool refresh = true}) {
    if (playerIndex < 0 || playerIndex >= _teamControllers.length) return;
    _teamControllers[playerIndex].text = team;
    final color = _teamColorIndices[team];
    if (color != null) _playerColorIndices[playerIndex] = color;
    if (refresh) _localRefresh();
  }

  void _shuffleTeams() {
    if (_plans.isEmpty) return;
    final named = <int>[];
    for (var i = 0; i < _playerControllers.length; i++) {
      if (_playerControllers[i].text.trim().isNotEmpty) named.add(i);
    }
    final seats = <String>[
      if (!widget.hideRoster)
        for (final p in _plans)
          for (var i = 0; i < p.seats; i++) p.name
      else
        for (var i = 0; i < named.length; i++)
          widget.oneVsAll
              ? (i == 0 ? _plans.first.name : _plans.last.name)
              : _plans[i % _plans.length].name,
    ];
    final rng = widget.random ?? Random();
    seats.shuffle(rng);
    for (var i = 0; i < named.length && i < seats.length; i++) {
      _movePlayer(named[i], seats[i], refresh: false);
    }
    _localRefresh();
  }

  /// Aligne les lignes de la grille sur les catégories, sans toucher aux joueurs
  /// ni aux scores des lignes conservées.
  void setLineSpecs(List<ScoreLineSpec> lines) {
    final specs = [
      for (final line in lines)
        if (line.name.trim().isNotEmpty)
          ScoreLineSpec(line.name.trim(), sign: line.sign),
    ];
    final oldNames = [
      for (final controller in _roundLabelControllers) controller.text.trim(),
    ];
    final used = List<bool>.filled(oldNames.length, false);
    final source = List<int?>.filled(specs.length, null);
    for (var s = 0; s < specs.length; s++) {
      for (var j = 0; j < oldNames.length; j++) {
        if (!used[j] && oldNames[j] == specs[s].name) {
          used[j] = true;
          source[s] = j;
          break;
        }
      }
    }
    final unused = [
      for (var j = 0; j < oldNames.length; j++)
        if (!used[j]) j,
    ];
    final missing = [
      for (var s = 0; s < source.length; s++)
        if (source[s] == null) s,
    ];
    if (unused.length == missing.length) {
      for (var k = 0; k < unused.length; k++) {
        source[missing[k]] = unused[k];
        used[unused[k]] = true;
      }
    }
    final labels = <TextEditingController>[];
    final malus = <bool>[];
    final cells = <List<TextEditingController>>[];
    final reused = <int>{};
    _applyingSpecs = true;
    try {
      for (var s = 0; s < specs.length; s++) {
        final src = source[s];
        if (src != null) {
          reused.add(src);
          final controller = _roundLabelControllers[src];
          if (controller.text != specs[s].name) controller.text = specs[s].name;
          labels.add(controller);
          malus.add(specs[s].malus);
          cells.add(_cellControllers[src]);
        } else {
          final width = _playerControllers.length;
          labels.add(TextEditingController(text: specs[s].name));
          malus.add(specs[s].malus);
          cells.add(List.generate(width, (_) => TextEditingController()));
        }
      }
      for (var j = 0; j < oldNames.length; j++) {
        if (reused.contains(j)) continue;
        _roundLabelControllers[j].dispose();
        for (final cell in _cellControllers[j]) {
          cell.dispose();
        }
      }
      _roundLabelControllers = labels;
      _roundMalus = malus;
      _cellControllers = cells;
    } finally {
      _applyingSpecs = false;
    }
    _localRefresh();
  }

  List<ScoreLineSpec> lineSpecs() {
    final specs = <ScoreLineSpec>[];
    for (var i = 0; i < _roundLabelControllers.length; i++) {
      final name = _roundLabelControllers[i].text.trim();
      if (name.isEmpty) continue;
      specs.add(
        ScoreLineSpec(
          name,
          sign: i < _roundMalus.length && _roundMalus[i]
              ? ScoreLineSign.malus
              : ScoreLineSign.bonus,
        ),
      );
    }
    return specs;
  }

  List<String> roundLabels() =>
      _roundLabelControllers.map((c) => c.text.trim()).where((s) => s.isNotEmpty).toList();

  Widget _buildTeamBento(ColorScheme scheme) {
    final seatSum = _plans.fold<int>(0, (a, p) => a + p.seats);
    final mismatch = seatSum != _plannedPlayers;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            // Sinon l'effectif suit les joueurs choisis par l'écran hôte.
            if (!widget.hideRoster) _countBubble(
              label: 'Nombre de joueurs',
              value: _plannedPlayers,
              onChanged: (n) {
                setState(() {
                  _plannedPlayers = n.clamp(2, 24);
                  _rebalance(_plans.length);
                });
              },
            ),
            _countBubble(
              label: 'Nombre d\'équipes',
              value: _plans.length,
              enabled: !widget.oneVsAll,
              onChanged: (n) {
                setState(() => _rebalance(n));
              },
            ),
            if (!widget.hideRoster &&
                (mismatch ||
                    _plans.any((plan) => _filled(plan.name) > plan.seats)))
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.warning_amber_rounded,
                    color: _teamOverColor,
                    size: 20,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    'Le nombre ne correspond pas',
                    style: const TextStyle(
                      color: _teamOverColor,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
          ],
        ),
        const SizedBox(height: 8),
        Material(
          color: scheme.surfaceContainerHighest.withValues(alpha: 0.35),
          borderRadius: BorderRadius.circular(16),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                InkWell(
                  onTap: () => setState(() => _teamsOpen = !_teamsOpen),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Équipes',
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                      ),
                      TextButton(
                        onPressed: _shuffleTeams,
                        child: const Text('Aléatoire'),
                      ),
                      Icon(_teamsOpen ? Icons.expand_less : Icons.expand_more),
                    ],
                  ),
                ),
                if (_teamsOpen)
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final two = constraints.maxWidth > 520;
                      final cards = [
                        for (var i = 0; i < _plans.length; i++) _teamCard(i, scheme),
                      ];
                      if (!two) {
                        return Column(children: cards);
                      }
                      return Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final card in cards)
                            SizedBox(width: (constraints.maxWidth - 8) / 2, child: card),
                        ],
                      );
                    },
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _countBubble({
    required String label,
    required int value,
    required ValueChanged<int> onChanged,
    bool enabled = true,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(child: Text('$label : ')),
          IconButton(
            visualDensity: VisualDensity.compact,
            onPressed: !enabled || value <= 1 ? null : () => onChanged(value - 1),
            icon: const Icon(Icons.remove, size: 16),
          ),
          Text('$value', style: const TextStyle(fontWeight: FontWeight.w800)),
          IconButton(
            visualDensity: VisualDensity.compact,
            onPressed: !enabled || value >= 24 ? null : () => onChanged(value + 1),
            icon: const Icon(Icons.add, size: 16),
          ),
        ],
      ),
    );
  }

  int? _teamPalette;

  /// Couleur au choix ; l'équipe qui l'avait reçoit l'ancienne.
  Widget _teamSwatches(String team) {
    final current = _teamColorIndices[team];
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          for (var i = 0; i < kBoardgameColumnPalette.length; i++)
            InkWell(
              key: ValueKey('team_swatch_$i'),
              onTap: () {
                setState(() {
                  if (current != null) {
                    for (final other in _plans) {
                      if (other.name != team &&
                          _teamColorIndices[other.name] == i) {
                        _applyTeamColor(other.name, current);
                      }
                    }
                  }
                  _applyTeamColor(team, i);
                  _teamPalette = null;
                });
                _localRefresh();
              },
              child: Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  color: kBoardgameColumnPalette[i],
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    width: 2.5,
                    color: current == i
                        ? Theme.of(context).colorScheme.onSurface
                        : Colors.transparent,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _teamCard(int index, ColorScheme scheme) {
    final plan = _plans[index];
    final color = _teamColorIndices[plan.name];
    final players = <int>[];
    for (var i = 0; i < _teamControllers.length; i++) {
      if (_teamControllers[i].text.trim() == plan.name &&
          _playerControllers[i].text.trim().isNotEmpty) {
        players.add(i);
      }
    }
    final overCapacity = !widget.hideRoster && players.length > plan.seats;
    return Card(
      margin: const EdgeInsets.only(top: 8),
      color: overCapacity ? _teamOverFill : null,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: overCapacity ? _teamOverColor : Colors.transparent,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                InkWell(
                  onTap: () {
                    if (widget.hideRoster) {
                      setState(
                        () => _teamPalette =
                            _teamPalette == index ? null : index,
                      );
                      return;
                    }
                    final next = _pickNextColorIndex();
                    if (next < 0) return;
                    setState(() => _applyTeamColor(plan.name, next));
                  },
                  child: CircleAvatar(
                    radius: 10,
                    backgroundColor: color == null
                        ? scheme.surfaceContainerHighest
                        : kBoardgameColumnPalette[color],
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextFormField(
                    key: ValueKey('team-$index-${plan.name}'),
                    initialValue: plan.name,
                    decoration: const InputDecoration(
                      isDense: true,
                      labelText: 'Équipe',
                    ),
                    textInputAction: TextInputAction.done,
                    onFieldSubmitted: (v) => _renamePlan(index, v),
                    onTapOutside: dismissScoreFocus,
                  ),
                ),
              ],
            ),
            if (_teamPalette == index) _teamSwatches(plan.name),
            const SizedBox(height: 6),
            if (!widget.hideRoster) Row(
              children: [
                Expanded(
                  child: Text(
                    '${plan.name} : ${plan.seats <= 1 ? '${plan.seats} joueur' : '${plan.seats} joueurs'}',
                    style: TextStyle(
                      color: overCapacity ? _teamOverColor : null,
                      fontWeight: overCapacity ? FontWeight.w800 : null,
                    ),
                  ),
                ),
                if (!widget.oneVsAll) ...[
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    onPressed: plan.seats <= 1
                        ? null
                        : () => setState(() => plan.seats--),
                    icon: const Icon(Icons.remove, size: 16),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    onPressed: () => setState(() => plan.seats++),
                    icon: const Icon(Icons.add, size: 16),
                  ),
                ],
              ],
            ),
            Wrap(
              spacing: 6,
              children: [
                for (final i in players)
                  ActionChip(
                    label: Text(_playerControllers[i].text.trim()),
                    onPressed: () async {
                      final target = await showModalBottomSheet<String>(
                        context: context,
                        showDragHandle: true,
                        builder: (ctx) => SafeArea(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              for (final other in _plans)
                                ListTile(
                                  title: Text(other.name),
                                  onTap: () => Navigator.pop(ctx, other.name),
                                ),
                            ],
                          ),
                        ),
                      );
                      if (target != null) _movePlayer(i, target);
                    },
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _localRefresh() {
    setState(() => _revision++);
    if (_applyingSpecs) return;
    widget.onScoresChanged?.call();
  }

  bool get _hasTableContent {
    if (_roundLabelControllers.isNotEmpty) return true;
    if (_playerControllers.any((c) => c.text.trim().isNotEmpty)) return true;
    return _playerControllers.isNotEmpty;
  }

  void _addPlayerColumn({String? name, String? team, int? colorIndex}) {
    int? ci = colorIndex;
    if (ci != null && ci < 0) ci = null;
    if (widget.useTeams && team != null && team.isNotEmpty) {
      ci = _teamColorIndices[team] ?? ci;
      if (ci == null || ci < 0) {
        final next = _pickNextColorIndex();
        ci = next >= 0 ? next : null;
      }
      if (ci != null) _teamColorIndices[team] = ci;
    } else {
      if (ci == null ||
          !_isColorAvailable(ci, forPlayerIndex: _playerControllers.length)) {
        final next = _pickNextColorIndex();
        ci = next >= 0 ? next : null;
      }
    }
    _playerControllers.add(TextEditingController(text: name ?? ''));
    _teamControllers.add(TextEditingController(text: team ?? ''));
    _playerColorIndices.add(ci);
    for (var r = 0; r < _cellControllers.length; r++) {
      _cellControllers[r].add(TextEditingController());
    }
    if (_roundLabelControllers.isEmpty) {
      _addRound();
    }
    if (widget.useTeams) _sortColumnsByTeam();
    _localRefresh();
  }

  void _reorderColumns(List<int> order) {
    if (order.length != _playerControllers.length) return;
    _playerControllers = order.map((i) => _playerControllers[i]).toList();
    _teamControllers = order.map((i) => _teamControllers[i]).toList();
    _playerColorIndices = order.map((i) => _playerColorIndices[i]).toList();
    for (var r = 0; r < _cellControllers.length; r++) {
      final row = _cellControllers[r];
      _cellControllers[r] = [
        for (final i in order)
          i >= 0 && i < row.length ? row[i] : TextEditingController(),
      ];
    }
  }

  void _sortColumnsByTeam() {
    if (!widget.useTeams || _playerControllers.isEmpty) return;
    final order = List.generate(_playerControllers.length, (i) => i);
    order.sort((a, b) {
      final ta = _teamControllers[a].text.trim();
      final tb = _teamControllers[b].text.trim();
      if (ta.isEmpty && tb.isEmpty) {
        return _playerControllers[a].text.trim().toLowerCase().compareTo(
          _playerControllers[b].text.trim().toLowerCase(),
        );
      }
      if (ta.isEmpty) return 1;
      if (tb.isEmpty) return -1;
      final cmp = ta.toLowerCase().compareTo(tb.toLowerCase());
      if (cmp != 0) return cmp;
      return _playerControllers[a].text.trim().toLowerCase().compareTo(
        _playerControllers[b].text.trim().toLowerCase(),
      );
    });
    _reorderColumns(order);
  }

  List<String> get _availableSuggestions {
    final atTable = _playerControllers
        .map((c) => c.text.trim().toLowerCase())
        .where((s) => s.isNotEmpty)
        .toSet();
    return widget.suggestedPlayerNames
        .where((n) => !atTable.contains(n.toLowerCase()))
        .toList();
  }

  void _addSuggestedPlayer(String name) {
    var team = widget.useTeams ? _newTeamController.text.trim() : '';
    if (widget.useTeams && team.isEmpty) team = _firstFreeTeam() ?? '';
    _addPlayerColumn(
      name: name,
      team: team.isEmpty ? null : team,
      colorIndex: _newPlayerColorIndex,
    );
  }

  int _indexOfPlayer(String name) => _playerControllers.indexWhere(
    (c) => c.text.trim().toLowerCase() == name.trim().toLowerCase(),
  );

  /// Ajoute un joueur à la table, s'il n'y est pas déjà.
  void addPlayer(String name) {
    if (name.trim().isEmpty || _indexOfPlayer(name) >= 0) return;
    _addSuggestedPlayer(name.trim());
  }

  Future<void> openAddPlayer() => _openAddPlayerSheet();

  /// Couleur (indice de la palette) de la colonne d'un joueur.
  int colorIndexOf(String name) => _columnColor(_indexOfPlayer(name));

  int _columnColor(int i) {
    if (i < 0) return 0;
    final chosen =
        i < _playerColorIndices.length ? _playerColorIndices[i] : null;
    return (chosen ?? i) % kBoardgameColumnPalette.length;
  }

  /// Donne une couleur à un joueur ; son propriétaire actuel reçoit l'ancienne.
  void setPlayerColor(String name, int color) {
    final index = _indexOfPlayer(name);
    if (index < 0 || index >= _playerColorIndices.length) return;
    final previous = _columnColor(index);
    for (var i = 0; i < _playerColorIndices.length; i++) {
      if (i != index && _columnColor(i) == color) {
        _playerColorIndices[i] = previous;
      }
    }
    _playerColorIndices[index] = color;
    _localRefresh();
  }

  void removePlayer(String name) => _removePlayer(_indexOfPlayer(name));

  Future<void> _openScorePad(int row, int col) async {
    var r = row;
    var c = col;
    var fresh = true;
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      barrierColor: Colors.black26,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setPad) {
          final cell = _cellController(r, c);
          void write(String value) {
            cell.text = value;
            fresh = false;
            _localRefresh();
            setPad(() {});
          }

          void digit(String d) {
            final base = fresh || cell.text == '0' ? '' : cell.text;
            if (base.length < 5) write('$base$d');
          }

          void next() {
            if (c + 1 < _playerControllers.length) {
              c++;
            } else if (r + 1 < _cellControllers.length) {
              r++;
              c = 0;
            } else {
              Navigator.pop(ctx);
              return;
            }
            fresh = true;
            setPad(() {});
          }

          Widget key(Widget child, VoidCallback onTap) => Expanded(
            child: Padding(
              padding: const EdgeInsets.all(4),
              child: FilledButton.tonal(
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(56),
                  textStyle: const TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                onPressed: onTap,
                child: child,
              ),
            ),
          );
          Widget number(String d) => key(Text(d), () => digit(d));

          final player = _playerControllers[c].text.trim();
          final round = _roundLabelControllers[r].text.trim();
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '$player · $round',
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      color: _colorForColumn(c),
                    ),
                  ),
                  Text(
                    cell.text.isEmpty ? '·' : cell.text,
                    style: const TextStyle(
                      fontSize: 44,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  Row(children: [number('1'), number('2'), number('3')]),
                  Row(children: [number('4'), number('5'), number('6')]),
                  Row(children: [number('7'), number('8'), number('9')]),
                  Row(
                    children: [
                      key(const Text('±'), () {
                        final v = cell.text;
                        write(v.startsWith('-') ? v.substring(1) : '-$v');
                      }),
                      number('0'),
                      key(const Icon(Icons.backspace_outlined), () {
                        final v = cell.text;
                        if (v.isNotEmpty) write(v.substring(0, v.length - 1));
                      }),
                    ],
                  ),
                  Row(
                    children: [
                      key(const Text('OK'), () => Navigator.pop(ctx)),
                      key(const Text('Suivant ›'), next),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  void _removePlayer(int index) {
    if (index < 0 || index >= _playerControllers.length) return;
    if (identical(_playerControllers[index], _firstPlayer)) _firstPlayer = null;
    _playerControllers.removeAt(index).dispose();
    _teamControllers.removeAt(index).dispose();
    _playerColorIndices.removeAt(index);
    for (final row in _cellControllers) {
      if (index < row.length) row.removeAt(index).dispose();
    }
    _localRefresh();
  }

  void _addRound() {
    final n = _playerControllers.length;
    final idx = _roundLabelControllers.length;
    _roundLabelControllers.add(TextEditingController(text: 'Tour ${idx + 1}'));
    _roundMalus.add(false);
    _cellControllers.add(List.generate(n, (_) => TextEditingController()));
    _localRefresh();
  }

  void _removeRound(int index) {
    if (_roundLabelControllers.length <= 1) return;
    _roundLabelControllers.removeAt(index).dispose();
    if (index < _roundMalus.length) _roundMalus.removeAt(index);
    for (final c in _cellControllers.removeAt(index)) {
      c.dispose();
    }
    _localRefresh();
  }

  Future<void> _editPlayer(int index) async {
    final nameCtrl = TextEditingController(
      text: _playerControllers[index].text,
    );
    final teamCtrl = TextEditingController(text: _teamControllers[index].text);
    var selectedColor = _playerColorIndices[index];
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Modifier le joueur'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(labelText: 'Prénom'),
                textInputAction: TextInputAction.done,
                onTapOutside: dismissScoreFocus,
              ),
              if (widget.useTeams) ...[
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  initialValue: teamCtrl.text.trim().isEmpty
                      ? null
                      : teamCtrl.text.trim(),
                  decoration: const InputDecoration(labelText: 'Équipe'),
                  items: [
                    for (final c in _definedTeamControllers)
                      if (c.text.trim().isNotEmpty)
                        DropdownMenuItem(
                          value: c.text.trim(),
                          child: Text(c.text.trim()),
                        ),
                    if (teamCtrl.text.trim().isNotEmpty &&
                        !_definedTeamControllers.any(
                          (c) => c.text.trim() == teamCtrl.text.trim(),
                        ))
                      DropdownMenuItem(
                        value: teamCtrl.text.trim(),
                        child: Text(teamCtrl.text.trim()),
                      ),
                  ],
                  onChanged: (v) => teamCtrl.text = v ?? '',
                ),
              ],
              const SizedBox(height: 16),
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  widget.useTeams ? 'Couleur de l’équipe' : 'Couleur du joueur',
                  style: Theme.of(context).textTheme.labelLarge,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: List.generate(kBoardgameColumnPalette.length, (i) {
                  final selected = selectedColor == i;
                  final available = _isColorAvailable(
                    i,
                    forPlayerIndex: index,
                    forTeam: widget.useTeams ? teamCtrl.text.trim() : null,
                  );
                  return Opacity(
                    opacity: available || selected ? 1 : 0.25,
                    child: GestureDetector(
                      onTap: available || selected
                          ? () => setDialogState(() => selectedColor = i)
                          : null,
                      child: Container(
                        width: 28,
                        height: 28,
                        decoration: BoxDecoration(
                          color: kBoardgameColumnPalette[i],
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: selected
                                ? Theme.of(context).colorScheme.onSurface
                                : Colors.transparent,
                            width: 3,
                          ),
                        ),
                      ),
                    ),
                  );
                }),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Annuler'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('OK'),
            ),
          ],
        ),
      ),
    );
    if (ok == true) {
      final name = _samePersonName(nameCtrl.text);
      final team = teamCtrl.text.trim();
      _deferRefresh(() {
        _playerControllers[index].text = name;
        if (selectedColor != null &&
            _isColorAvailable(
              selectedColor!,
              forPlayerIndex: index,
              forTeam: widget.useTeams ? team : null,
            )) {
          _playerColorIndices[index] = selectedColor;
        }
        if (widget.useTeams) {
          _teamControllers[index].text = team;
          if (team.isNotEmpty) {
            var ci = selectedColor ?? _teamColorIndices[team];
            if (ci == null || !_isColorAvailable(ci, forTeam: team)) {
              final next = _pickNextColorIndex();
              ci = next >= 0 ? next : null;
            }
            if (ci != null) _applyTeamColor(team, ci);
          }
          _sortColumnsByTeam();
        }
      });
    }
    nameCtrl.dispose();
    teamCtrl.dispose();
  }

  void _shuffleRoster() {
    final n = _playerControllers.length;
    if (n <= 1) return;
    final rng = Random();

    // Entité complète : joueur + couleur + scores (+ équipe).
    final order = List.generate(n, (i) => i)..shuffle(rng);

    if (widget.useTeams && _definedTeamControllers.isNotEmpty) {
      final labels =
          _definedTeamControllers
              .map((c) => c.text.trim())
              .where((t) => t.isNotEmpty)
              .toList()
            ..sort();
      if (labels.isEmpty) {
        _reorderColumns(order);
      } else {
        _reorderColumns(order);
        final k = labels.length;
        final base = n ~/ k;
        final extra = n % k;
        final slots = <String>[];
        for (var i = 0; i < k; i++) {
          final count = base + (i < extra ? 1 : 0);
          slots.addAll(List.filled(count, labels[i]));
        }
        slots.shuffle(rng);
        for (var i = 0; i < n; i++) {
          final team = slots[i];
          _teamControllers[i].text = team;
          final ci = _teamColorIndices[team];
          if (ci != null) _playerColorIndices[i] = ci;
        }
        _sortColumnsByTeam();
      }
    } else {
      // Mélange noms + couleurs + scores ensemble (sièges = entités).
      _reorderColumns(order);
    }
    _localRefresh();
  }

  /// Index de colonne du premier joueur tiré (suit les réordonnancements).
  int? get firstPlayerIndex {
    final c = _firstPlayer;
    if (c == null) return null;
    final i = _playerControllers.indexOf(c);
    return i < 0 ? null : i;
  }

  Future<void> _pickFirstPlayer() async {
    final candidates = [
      for (var i = 0; i < _playerControllers.length; i++)
        if (_playerControllers[i].text.trim().isNotEmpty) i,
    ];
    if (candidates.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Ajoute d\'abord des joueurs.')),
      );
      return;
    }
    final rng = widget.random ?? Random();
    setState(() {
      _drawingFirst = true;
      _firstPlayer = null;
    });
    if (candidates.length > 1) {
      var last = -1;
      for (var step = 0; step < 12; step++) {
        var next = candidates[rng.nextInt(candidates.length)];
        if (next == last) {
          next = candidates[(candidates.indexOf(next) + 1) % candidates.length];
        }
        last = next;
        if (!mounted) return;
        setState(() => _drawHighlight = next);
        await Future<void>.delayed(Duration(milliseconds: 50 + step * 12));
      }
    }
    if (!mounted) return;
    final chosen = candidates[rng.nextInt(candidates.length)];
    setState(() {
      _firstPlayer = _playerControllers[chosen];
      _drawHighlight = null;
      _drawingFirst = false;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          '🎲 ${_playerControllers[chosen].text.trim()} commence !',
        ),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  String? _ownerOfColor(int colorIndex, {int? exceptPlayer}) {
    if (widget.useTeams) {
      for (final e in _teamColorIndices.entries) {
        if (e.value == colorIndex) return e.key;
      }
      return null;
    }
    for (var p = 0; p < _playerColorIndices.length; p++) {
      if (exceptPlayer != null && p == exceptPlayer) continue;
      if (_playerColorIndices[p] == colorIndex) {
        final n = _playerControllers[p].text.trim();
        return n.isEmpty ? 'un joueur' : n;
      }
    }
    return null;
  }

  Future<bool> _confirmStealColor(String ownerName) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Couleur déjà prise'),
        content: Text('Voulez-vous VOLER la couleur de $ownerName ?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Voler'),
          ),
        ],
      ),
    );
    return ok == true;
  }

  Future<void> _openAddPlayerSheet() async {
    final nameCtrl = TextEditingController();
    final teamCtrl = TextEditingController(text: _newTeamController.text);
    var colorIndex = _pickNextColorIndex();
    if (colorIndex < 0) colorIndex = 0;
    var isFriend = false;
    FriendChoice? friend;

    final result = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) {
        return _DisposeOnUnmount(
          onDispose: () {
            nameCtrl.dispose();
            teamCtrl.dispose();
          },
          child: StatefulBuilder(
          builder: (context, setSheetState) {
            final scheme = Theme.of(context).colorScheme;
            return Padding(
              padding: EdgeInsets.fromLTRB(
                20,
                0,
                20,
                MediaQuery.viewInsetsOf(context).bottom + 24,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Ajouter un joueur',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: nameCtrl,
                    autofocus: kSafeAutofocus,
                    maxLength: 18,
                    textInputAction: TextInputAction.done,
                    onTapOutside: dismissScoreFocus,
                    decoration: InputDecoration(
                      labelText: 'Nom',
                      suffixIcon: widget.onPickPlayer == null &&
                              widget.friendChoices.isEmpty
                          ? null
                          : IconButton(
                              key: const ValueKey('pick_from_contacts'),
                              icon: const Icon(Icons.person_search_outlined),
                              tooltip: 'Amis ou contacts',
                              onPressed: () async {
                                final picked = await showModalBottomSheet<Object>(
                                  context: context,
                                  showDragHandle: true,
                                  builder: (pickCtx) => SafeArea(
                                    child: ListView(
                                      shrinkWrap: true,
                                      children: [
                                        const ListTile(
                                          title: Text(
                                            'Mes amis sur l\'app',
                                            style: TextStyle(
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                        ),
                                        if (widget.friendChoices.isEmpty)
                                          const ListTile(
                                            dense: true,
                                            title: Text('Aucun ami pour l\'instant'),
                                          )
                                        else
                                          for (final f in widget.friendChoices)
                                            ListTile(
                                              leading: FriendAvatarButton(
                                                profileId: f.profileId,
                                                username: f.username,
                                                avatarUrl: f.avatarUrl,
                                                accentColor: f.accentColor,
                                              ),
                                              title: Text(f.username),
                                              trailing: const Icon(Icons.add),
                                              onTap: () =>
                                                  Navigator.pop(pickCtx, f),
                                            ),
                                        if (widget.onPickPlayer != null) ...[
                                          const Divider(),
                                          ListTile(
                                            leading: const Icon(
                                              Icons.contacts_outlined,
                                            ),
                                            title: const Text(
                                              'Contacts enregistrés',
                                            ),
                                            onTap: () async {
                                              final name =
                                                  await widget.onPickPlayer!();
                                              if (pickCtx.mounted) {
                                                Navigator.pop(
                                                  pickCtx,
                                                  name ?? '',
                                                );
                                              }
                                            },
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                );
                                if (!context.mounted || picked == null) return;
                                setSheetState(() {
                                  if (picked is FriendChoice) {
                                    friend = picked;
                                    isFriend = true;
                                    nameCtrl.text = picked.username;
                                  } else {
                                    final name = picked.toString().trim();
                                    if (name.isEmpty) return;
                                    nameCtrl.text = name;
                                  }
                                  nameCtrl.selection = TextSelection.collapsed(
                                    offset: nameCtrl.text.length,
                                  );
                                });
                              },
                            ),
                    ),
                  ),
                  if (isFriend && friend != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        'Lié à ${friend!.username} sur l\'app',
                        style: TextStyle(
                          color: Colors.teal.shade700,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  if (widget.useTeams) ...[
                    const SizedBox(height: 10),
                    DropdownButtonFormField<String>(
                      initialValue: teamCtrl.text.trim().isEmpty
                          ? null
                          : teamCtrl.text.trim(),
                      decoration: const InputDecoration(labelText: 'Équipe'),
                      items: [
                        for (final c in _definedTeamControllers)
                          if (c.text.trim().isNotEmpty)
                            DropdownMenuItem(
                              value: c.text.trim(),
                              child: Text(c.text.trim()),
                            ),
                      ],
                      onChanged: (v) {
                        teamCtrl.text = v ?? '';
                        if (v != null && _teamColorIndices.containsKey(v)) {
                          setSheetState(
                            () => colorIndex = _teamColorIndices[v]!,
                          );
                        }
                      },
                    ),
                  ],
                  const SizedBox(height: 14),
                  Text(
                    'Couleur',
                    style: Theme.of(context).textTheme.labelLarge,
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (var i = 0; i < kBoardgameColumnPalette.length; i++)
                        GestureDetector(
                          onTap: () async {
                            final owner = _ownerOfColor(i);
                            final team = teamCtrl.text.trim();
                            final mine =
                                widget.useTeams &&
                                team.isNotEmpty &&
                                _teamColorIndices[team] == i;
                            if (owner != null && !mine) {
                              final steal = await _confirmStealColor(owner);
                              if (!steal || !context.mounted) return;
                            }
                            setSheetState(() => colorIndex = i);
                          },
                          child: Container(
                            width: 32,
                            height: 32,
                            decoration: BoxDecoration(
                              color: kBoardgameColumnPalette[i],
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: colorIndex == i
                                    ? scheme.onSurface
                                    : scheme.outlineVariant.withValues(
                                        alpha: 0.35,
                                      ),
                                width: colorIndex == i ? 2.5 : 1,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    onPressed: () {
                      final name = _samePersonName(nameCtrl.text);
                      if (name.isEmpty) return;
                      Navigator.pop(ctx, {
                        'name': name,
                        'typed': nameCtrl.text.trim(),
                        'team': teamCtrl.text.trim(),
                        'color': colorIndex,
                        if (isFriend && friend != null) 'friend': friend,
                      });
                    },
                    icon: const Icon(Icons.check),
                    label: const Text('Ajouter'),
                  ),
                ],
              ),
            );
          },
          ),
        );
      },
    );
    if (result == null || !mounted) return;

    var name = result['name'] as String;
    final resolve = widget.resolveNewName;
    if (resolve != null && result['friend'] == null) {
      final resolved = await resolve(result['typed'] as String);
      if (resolved == null || !mounted) return;
      name = resolved;
      if (_indexOfPlayer(name) >= 0) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('$name est déjà à la table.')),
        );
        return;
      }
    }
    var team = (result['team'] as String?)?.trim();
    if (widget.useTeams && (team == null || team.isEmpty)) {
      team = _firstFreeTeam();
    }
    final color = result['color'] as int?;

    // Vol : libérer la couleur chez l'ancien propriétaire.
    if (color != null) {
      if (widget.useTeams) {
        _teamColorIndices.removeWhere((_, v) => v == color);
      } else {
        for (var p = 0; p < _playerColorIndices.length; p++) {
          if (_playerColorIndices[p] == color) {
            _playerColorIndices[p] = null;
          }
        }
      }
    }

    _addPlayerColumn(
      name: name,
      team: (team != null && team.isNotEmpty) ? team : null,
      colorIndex: color,
    );
    final linked = result['friend'];
    if (linked is FriendChoice) widget.onFriendLinked?.call(name, linked);
  }

  double _measureTextWidth(String text, {double fontSize = 12}) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(fontSize: fontSize, fontWeight: FontWeight.w600),
      ),
      maxLines: 1,
      textDirection: TextDirection.ltr,
    )..layout();
    return tp.width;
  }

  String _samePersonName(String raw) {
    var trimmed = raw.trim();
    if (trimmed.length > 18) trimmed = trimmed.substring(0, 18);
    final lower = trimmed.toLowerCase();
    if (lower.isEmpty) return trimmed;
    for (final controller in _playerControllers) {
      final current = controller.text.trim();
      if (current.toLowerCase() == lower) return current;
    }
    final identity = PlayerAliasService.instance.identityFor(trimmed);
    if (identity != null && identity.primary.isNotEmpty) return identity.primary;
    return trimmed;
  }

  double _colWidth(int index) {
    final name = _playerControllers[index].text.trim();
    final team = widget.useTeams ? _teamControllers[index].text.trim() : '';
    final w = max(
      _measureTextWidth(name.isEmpty ? 'Joueur' : name, fontSize: 12),
      team.isEmpty ? 0.0 : _measureTextWidth(team, fontSize: 10),
    );
    final badge = identical(_playerControllers[index], _firstPlayer)
        ? _measureTextWidth(kFirstPlayerBadge, fontSize: 10) + 12
        : 0.0;
    return (w + badge + 28).clamp(_minColWidth, 260.0);
  }

  double _labelColWidth() {
    var width = _measureTextWidth('Joueurs', fontSize: 13);
    for (final label in ['Équipes', 'Total', 'Score']) {
      width = max(width, _measureTextWidth(label, fontSize: 13));
    }
    for (final controller in _roundLabelControllers) {
      final text = controller.text.trim().isEmpty
          ? 'Catégorie'
          : controller.text.trim();
      width = max(width, _measureTextWidth(text, fontSize: 13));
    }
    return (width + 36).clamp(96.0, 420.0);
  }

  Widget _multiWordLabel(String text, {TextStyle? style}) {
    final words = text.trim().split(RegExp(r'\s+'));
    return Column(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: words
          .map(
            (w) => Text(
              w,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.visible,
              softWrap: false,
              style: style,
            ),
          )
          .toList(),
    );
  }

  List<({int start, int span, String team, double width})> _teamSpans() {
    final spans = <({int start, int span, String team, double width})>[];
    final colCount = _playerControllers.length;
    var i = 0;
    while (i < colCount) {
      final team = _teamControllers[i].text.trim();
      var span = 1;
      var width = _colWidth(i);
      while (i + span < colCount &&
          _teamControllers[i + span].text.trim() == team) {
        width += _colWidth(i + span);
        span++;
      }
      spans.add((start: i, span: span, team: team, width: width));
      i += span;
    }
    return spans;
  }

  Widget _singleLineText(
    String text, {
    TextStyle? style,
    TextAlign align = TextAlign.center,
  }) {
    return Text(
      text,
      textAlign: align,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      softWrap: false,
      style: style,
    );
  }

  Widget _stretchRow(List<Widget> children) {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // ignore: unused_local_variable
    final _ = _revision;

    final scheme = Theme.of(context).colorScheme;
    _minColWidth = MediaQuery.sizeOf(context).width >= 700 ? 112 : 72;
    final grid = buildGrid();
    final totals = grid.columnTotals();
    final teamTotals = grid.teamTotals();
    final winners = widget.winnersOf?.call(grid) ??
        grid.winningColumnIndices(
          widget.winCondition,
          targetScore: widget.targetScore,
          template: widget.template,
        );
    final colCount = _playerControllers.length;
    final labelW = _labelColWidth();
    final sharedTeams =
        widget.useTeams &&
        _teamScoreMode == TeamScoreMode.shared &&
        colCount > 0;

    final sheet = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.enabled) ...[
          // ── Configuration des équipes (si type = Équipes) ──
          if (widget.useTeams) ...[
            _buildTeamBento(scheme),
            const SizedBox(height: 10),
          ],
          if (widget.useTeams && widget.showScoreTable) ...[
            Text(
              'Score d\'équipe',
              style: Theme.of(context).textTheme.labelMedium,
            ),
            const SizedBox(height: 4),
            SegmentedButton<TeamScoreMode>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(
                  value: TeamScoreMode.shared,
                  label: Text('Commun'),
                  tooltip: 'Un score partagé par équipe',
                ),
                ButtonSegment(
                  value: TeamScoreMode.divided,
                  label: Text('Par joueur'),
                  tooltip: 'Chaque joueur a son score',
                ),
              ],
              selected: {_teamScoreMode},
              onSelectionChanged: (s) => _setTeamScoreMode(s.first),
            ),
            const SizedBox(height: 4),
            Text(
              _teamScoreMode == TeamScoreMode.shared
                  ? 'Un total commun pour toute l\'équipe'
                  : 'Chaque joueur marque ses propres points',
              style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
            ),
            const SizedBox(height: 20),
          ],

          if (!widget.hideRoster) ...[
          // ── Bloc 3 : ajout de joueurs ──
          Text(
            'Joueurs à la table',
            style: Theme.of(context).textTheme.labelLarge,
          ),
          const SizedBox(height: 10),
          FilledButton.tonalIcon(
            onPressed: _openAddPlayerSheet,
            icon: const Icon(Icons.person_add_alt_1),
            label: const Text('Ajouter un joueur'),
          ),
          if (_availableSuggestions.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: _availableSuggestions.map((name) {
                return ActionChip(
                  label: Text(name),
                  onPressed: () => _addSuggestedPlayer(name),
                );
              }).toList(),
            ),
          ],
          ],
          const SizedBox(height: 8),
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (!widget.hideRoster)
                IconButton(
                  onPressed: _shuffleRoster,
                  icon: const Icon(Icons.shuffle),
                  tooltip: 'Mélanger',
                ),
              TextButton(
                key: const ValueKey('who_starts'),
                onPressed: _drawingFirst ? null : _pickFirstPlayer,
                child: const Text('🎲 Qui commence ?'),
              ),
              if (widget.onQuickSave != null)
                IconButton(
                  onPressed: widget.onQuickSave,
                  icon: const Icon(Icons.save_outlined),
                  tooltip: 'Enregistrer',
                ),
            ],
          ),

          // ── Bloc 4 : badges joueurs ──
          if (!widget.hideRoster &&
              _playerControllers.any((c) => c.text.trim().isNotEmpty)) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (var i = 0; i < colCount; i++)
                  if (_playerControllers[i].text.trim().isNotEmpty)
                    InputChip(
                      avatar: CircleAvatar(
                        radius: 10,
                        backgroundColor: _colorForColumn(i),
                      ),
                      label: Text(
                        (widget.useTeams &&
                                    _teamControllers[i].text.trim().isNotEmpty
                                ? '${_playerControllers[i].text.trim()} (${_teamControllers[i].text.trim()})'
                                : _playerControllers[i].text.trim()) +
                            (identical(_playerControllers[i], _firstPlayer)
                                ? '  $kFirstPlayerBadge'
                                : ''),
                        style: const TextStyle(fontSize: 13),
                      ),
                      onPressed: widget.enabled ? () => _editPlayer(i) : null,
                      onDeleted: widget.enabled ? () => _removePlayer(i) : null,
                    ),
              ],
            ),
          ],
          const SizedBox(height: 8),
        ],

        if (!widget.wideLayout)
          _scoreTable(
            scheme,
            grid,
            sharedTeams,
            teamTotals,
            winners,
            labelW,
            colCount,
            totals,
          ),
      ],
    );
    if (!widget.wideLayout) return sheet;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: ListView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: const EdgeInsets.fromLTRB(16, 8, 12, 32),
            children: [
              if (widget.leading != null) widget.leading!,
              sheet,
              if (widget.trailing != null) widget.trailing!,
            ],
          ),
        ),
        const VerticalDivider(width: 1),
        Expanded(
          child: ListView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: const EdgeInsets.fromLTRB(12, 16, 16, 32),
            children: [
              _scoreTable(
                scheme,
                grid,
                sharedTeams,
                teamTotals,
                winners,
                labelW,
                colCount,
                totals,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _scoreTable(
    ColorScheme scheme,
    BoardgameScoreGrid grid,
    bool sharedTeams,
    Map<String, int> teamTotals,
    Set<int> winners,
    double labelW,
    int colCount,
    List<int> totals,
  ) {
    if (!widget.showScoreTable || !_hasTableContent) {
      return const SizedBox.shrink();
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
          const SizedBox(height: 16),
          Wrap(
            spacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                'Grille de score',
                style: Theme.of(
                  context,
                ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
              ),
              if (widget.enabled)
                TextButton.icon(
                  onPressed: () =>
                      setState(() => _playersAsRows = !_playersAsRows),
                  icon: Icon(
                    _playersAsRows
                        ? Icons.view_column_outlined
                        : Icons.table_rows_outlined,
                    size: 18,
                  ),
                  label: Text(
                    _playersAsRows ? 'Joueurs → colonnes' : 'Joueurs → lignes',
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          if (_playersAsRows)
            _buildTransposedScoreTable(scheme, grid, sharedTeams, teamTotals,
                winners, labelW, colCount)
          else
          SingleChildScrollView(
            controller: _gridHScroll,
            scrollDirection: Axis.horizontal,
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.manual,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: scheme.outlineVariant),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (widget.useTeams && !sharedTeams && colCount > 0)
                        _stretchRow([
                          _cornerLabel(
                            'Équipes',
                            labelW,
                            scheme,
                            bg: scheme.tertiaryContainer.withValues(
                              alpha: 0.35,
                            ),
                          ),
                          ..._teamSpans().map((s) {
                            final ci = s.team.isNotEmpty
                                ? _teamColorIndices[s.team]
                                : null;
                            final teamBg = ci != null
                                ? kBoardgameColumnPalette[ci].withValues(
                                    alpha: 0.35,
                                  )
                                : scheme.tertiaryContainer.withValues(
                                    alpha: 0.35,
                                  );
                            return Container(
                              width: s.width,
                              alignment: Alignment.center,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 10,
                              ),
                              color: teamBg,
                              child: _singleLineText(
                                s.team.isEmpty ? '—' : s.team,
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: scheme.onSurface,
                                ),
                              ),
                            );
                          }),
                        ]),
                      if (widget.useTeams && !sharedTeams && colCount > 0)
                        Container(
                          height: 2,
                          color: scheme.outline.withValues(alpha: 0.45),
                        ),
                      if (colCount > 0)
                        _stretchRow([
                          _cornerLabel(
                            'Joueurs',
                            labelW,
                            scheme,
                            bg: scheme.primaryContainer.withValues(alpha: 0.25),
                          ),
                          if (sharedTeams)
                            ...grid.uniqueTeamNames().map((team) {
                              final indices = grid.indicesForTeam(team);
                              if (indices.isEmpty) {
                                return const SizedBox.shrink();
                              }
                              final w = indices.fold<double>(
                                0,
                                (a, i) => a + _colWidth(i),
                              );
                              final names = indices
                                  .map((i) => _playerControllers[i].text.trim())
                                  .where((n) => n.isNotEmpty)
                                  .join(' & ');
                              final ci = _teamColorIndices[team];
                              return Container(
                                width: w,
                                padding: const EdgeInsets.all(6),
                                color: ci != null
                                    ? kBoardgameColumnPalette[ci].withValues(
                                        alpha: 0.35,
                                      )
                                    : scheme.primaryContainer.withValues(
                                        alpha: 0.25,
                                      ),
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    _singleLineText(
                                      team,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w800,
                                        fontSize: 12,
                                      ),
                                    ),
                                    if (names.isNotEmpty)
                                      _singleLineText(
                                        names,
                                        style: TextStyle(
                                          fontSize: 14,
                                          fontWeight: FontWeight.w700,
                                          color: scheme.onSurface,
                                        ),
                                      ),
                                  ],
                                ),
                              );
                            })
                          else
                            ...List.generate(
                              colCount,
                              (i) => _playerHeaderCell(i, scheme, _colWidth(i)),
                            ),
                        ]),
                      for (var r = 0; r < _roundLabelControllers.length; r++)
                        _stretchRow([
                          _roundLabelCell(r, scheme, labelW),
                          if (sharedTeams)
                            ...grid.uniqueTeamNames().map((team) {
                              final indices = grid.indicesForTeam(team);
                              if (indices.isEmpty) {
                                return const SizedBox.shrink();
                              }
                              final lead = indices.first;
                              final w = indices.fold<double>(
                                0,
                                (a, i) => a + _colWidth(i),
                              );
                              return _scoreCell(
                                r,
                                lead,
                                scheme,
                                w,
                              );
                            })
                          else
                            ...List.generate(
                              colCount,
                              (c) => _scoreCell(r, c, scheme, _colWidth(c)),
                            ),
                        ]),
                      if (widget.useTeams &&
                          _teamScoreMode == TeamScoreMode.divided &&
                          !sharedTeams &&
                          colCount > 0)
                        _teamTotalRow(
                          grid,
                          teamTotals,
                          labelW,
                          scheme,
                          winners,
                        )
                      else if (colCount > 0)
                        _stretchRow([
                          _cornerLabel(
                            widget.winCondition ==
                                    BoardgameWinCondition.cooperative
                                ? 'Score'
                                : 'Total',
                            labelW,
                            scheme,
                            bg: scheme.secondaryContainer.withValues(
                              alpha: 0.55,
                            ),
                            bold: true,
                          ),
                          if (sharedTeams)
                            ...grid.uniqueTeamNames().map((team) {
                              final indices = grid.indicesForTeam(team);
                              if (indices.isEmpty) {
                                return const SizedBox.shrink();
                              }
                              final w = indices.fold<double>(
                                0,
                                (a, i) => a + _colWidth(i),
                              );
                              final total = teamTotals[team] ?? 0;
                              final isWinner =
                                  !_hideTotals &&
                                  indices.any(winners.contains) &&
                                  widget.winCondition !=
                                      BoardgameWinCondition.cooperative;
                              return _totalCell(
                                _hideTotals ? '?' : '$total',
                                w,
                                scheme,
                                isWinner: isWinner,
                              );
                            })
                          else
                            ...List.generate(colCount, (i) {
                              final hasName = _playerControllers[i].text
                                  .trim()
                                  .isNotEmpty;
                              String text = '—';
                              if (_hideTotals && hasName && grid.hasScores) {
                                text = '?';
                              } else if (hasName && grid.hasScores) {
                                if (widget.useTeams &&
                                    widget.winCondition !=
                                        BoardgameWinCondition.cooperative) {
                                  final team = _teamControllers[i].text.trim();
                                  text = team.isNotEmpty
                                      ? '${teamTotals[team] ?? 0}'
                                      : '${liveColumnTotal(i)}';
                                } else {
                                  text = '${liveColumnTotal(i)}';
                                }
                              }
                              final isWinner =
                                  !_hideTotals &&
                                  winners.contains(i) &&
                                  widget.winCondition !=
                                      BoardgameWinCondition.cooperative;
                              return _totalCell(
                                text,
                                _colWidth(i),
                                scheme,
                                isWinner: isWinner,
                              );
                            }),
                        ]),
                    ],
                  ),
                ),
                if (widget.enabled)
                  Padding(
                    padding: const EdgeInsets.only(left: 4),
                    child: IconButton(
                      onPressed: () =>
                          setState(() => _hideTotals = !_hideTotals),
                      icon: Icon(
                        _hideTotals
                            ? Icons.visibility_off_outlined
                            : Icons.visibility_outlined,
                      ),
                      tooltip: _hideTotals
                          ? 'Afficher les totaux'
                          : 'Masquer les totaux (anti-spoil)',
                    ),
                  ),
              ],
            ),
          ),
          if (widget.enabled) ...[
            const SizedBox(height: 8),
            Wrap(
              children: [
                TextButton.icon(
                  onPressed: _addRound,
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('Tour · Ajouter'),
                ),
                if (_roundLabelControllers.length > 1)
                  TextButton.icon(
                    onPressed: () =>
                        _removeRound(_roundLabelControllers.length - 1),
                    icon: const Icon(Icons.remove, size: 18),
                    label: const Text('Tour · Retirer'),
                  ),
              ],
            ),
          ],
      ],
    );
  }

  /// Joueurs en lignes, tours en colonnes — mêmes contrôleurs / couleurs / scores.
  Widget _buildTransposedScoreTable(
    ColorScheme scheme,
    BoardgameScoreGrid grid,
    bool sharedTeams, // réservé mode équipes (layout simple ici)
    Map<String, int> teamTotals,
    Set<int> winners,
    double labelW,
    int colCount,
  ) {
    // Mode équipes partagées : totaux équipe déjà calculés côté parent.
    // ignore: unused_local_variable
    final _ = (sharedTeams, teamTotals);
    final roundCount = _roundLabelControllers.length;
    final roundW = _labelColWidth().clamp(_minColWidth, 420.0);
    final playerLabelW = (labelW + 24).clamp(96.0, 420.0);

    Widget table = Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: scheme.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _stretchRow([
            _cornerLabel(
              'Joueurs \\ Tours',
              playerLabelW,
              scheme,
              bg: scheme.primaryContainer.withValues(alpha: 0.25),
              bold: true,
            ),
            for (var r = 0; r < roundCount; r++)
              SizedBox(
                width: roundW,
                child: _roundLabelCell(r, scheme, roundW),
              ),
            _cornerLabel(
              widget.winCondition == BoardgameWinCondition.cooperative
                  ? 'Score'
                  : 'Total',
              roundW,
              scheme,
              bg: scheme.surfaceContainerHighest.withValues(alpha: 0.5),
              bold: true,
            ),
          ]),
          for (var p = 0; p < colCount; p++) ...[
            _stretchRow([
              _playerHeaderCell(p, scheme, playerLabelW),
              for (var r = 0; r < roundCount; r++)
                _scoreCell(r, p, scheme, roundW),
              Builder(
                builder: (_) {
                  final hasName = _playerControllers[p].text.trim().isNotEmpty;
                  String text = '—';
                  if (_hideTotals && hasName && grid.hasScores) {
                    text = '?';
                  } else if (hasName && grid.hasScores) {
                    if (widget.useTeams) {
                      final team = _teamControllers[p].text.trim();
                      text = team.isNotEmpty
                          ? '${teamTotals[team] ?? 0}'
                          : '${liveColumnTotal(p)}';
                    } else {
                      text = '${liveColumnTotal(p)}';
                    }
                  }
                  final isWinner = !_hideTotals &&
                      winners.contains(p) &&
                      widget.winCondition !=
                          BoardgameWinCondition.cooperative;
                  return _totalCell(text, roundW, scheme, isWinner: isWinner);
                },
              ),
            ]),
          ],
        ],
      ),
    );

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Scrollbar(
        controller: _gridHScroll,
        child: SingleChildScrollView(
          controller: _gridHScroll,
          scrollDirection: Axis.horizontal,
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.manual,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              table,
              if (widget.enabled)
                Padding(
                  padding: const EdgeInsets.only(left: 4),
                  child: IconButton(
                    onPressed: () =>
                        setState(() => _hideTotals = !_hideTotals),
                    icon: Icon(
                      _hideTotals
                          ? Icons.visibility_off_outlined
                          : Icons.visibility_outlined,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  void _panGridFromPointer(Offset delta) {
    if (_gridHScroll.hasClients) {
      final h = _gridHScroll.position;
      _gridHScroll.jumpTo(
        (h.pixels - delta.dx).clamp(0.0, h.maxScrollExtent),
      );
    }
    if (_gridVScroll.hasClients) {
      final v = _gridVScroll.position;
      _gridVScroll.jumpTo(
        (v.pixels - delta.dy).clamp(0.0, v.maxScrollExtent),
      );
    }
  }

  Widget _cornerLabel(
    String text,
    double width,
    ColorScheme scheme, {
    Color? bg,
    bool bold = false,
  }) {
    return Container(
      width: width,
      alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
      color: bg,
      child: _multiWordLabel(
        text,
        style: TextStyle(
          fontSize: 11,
          fontWeight: bold ? FontWeight.w700 : FontWeight.w600,
        ),
      ),
    );
  }

  Widget _playerHeaderCell(int index, ColorScheme scheme, double width) {
    final raw = _playerControllers[index].text.trim();
    final color = _colorForColumn(index);
    final isFirst = identical(_playerControllers[index], _firstPlayer);
    final highlighted = _drawHighlight == index;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 90),
      width: width,
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: highlighted ? 0.85 : 0.35),
        border: highlighted
            ? Border.all(color: scheme.onSurface, width: 1.5)
            : null,
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Flexible(
            child: _singleLineText(
              raw.isEmpty ? '—' : raw,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
            ),
          ),
          if (isFirst) ...[const SizedBox(width: 4), const FirstPlayerBadge()],
        ],
      ),
    );
  }

  Widget _roundLabelCell(int row, ColorScheme scheme, double width) {
    if (!widget.enabled) {
      return SizedBox(
        width: width,
        child: Padding(
          padding: const EdgeInsets.all(6),
          child: _multiWordLabel(
            _roundLabelControllers[row].text,
            style: const TextStyle(fontSize: 11),
          ),
        ),
      );
    }
    return SizedBox(
      width: width,
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: TextField(
          key: ValueKey('round_$row'),
          controller: _roundLabelControllers[row],
          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          textAlign: TextAlign.left,
          minLines: 1,
          maxLines: 1,
          maxLength: 20,
          decoration: InputDecoration(
            isDense: true,
            counterText: '',
            hintText: 'Catégorie',
            filled: true,
            fillColor: scheme.surfaceContainerHighest.withValues(alpha: 0.35),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 4,
              vertical: 8,
            ),
          ),
          onTapOutside: dismissScoreFocus,
          onChanged: (_) => _localRefresh(),
        ),
      ),
    );
  }

  Widget _scoreCell(
    int row,
    int col,
    ColorScheme scheme,
    double width,
  ) {
    final color = _colorForColumn(col).withValues(alpha: 0.12);
    if (!widget.enabled) {
      return SizedBox(
        width: width,
        child: Padding(
          padding: const EdgeInsets.all(6),
          child: _singleLineText(_cellText(row, col)),
        ),
      );
    }
    // Listener : pan horizontal/vertical même pendant la saisie (GSM).
    return Listener(
      onPointerMove: (e) {
        if (e.delta.distanceSquared < 1.5) return;
        _gridPointerDragging = true;
        _panGridFromPointer(e.delta);
      },
      onPointerUp: (_) => _gridPointerDragging = false,
      onPointerCancel: (_) => _gridPointerDragging = false,
      child: SizedBox(
        width: width,
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: TextField(
            key: ValueKey('cell_${row}_$col'),
            controller: _cellController(row, col),
            textAlign: TextAlign.center,
            keyboardType: const TextInputType.numberWithOptions(signed: true),
            readOnly: widget.scorePad,
            showCursor: !widget.scorePad,
            onTap: widget.scorePad ? () => _openScorePad(row, col) : null,
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'-?\d*')),
            ],
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
            scrollPadding: const EdgeInsets.all(72),
            decoration: InputDecoration(
              isDense: true,
              hintText: '·',
              filled: true,
              fillColor: color,
              border:
                  OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
              contentPadding: const EdgeInsets.symmetric(vertical: 10),
            ),
            onTapOutside: dismissScoreFocus,
            onChanged: (v) {
              if (_gridPointerDragging) return;
              _localRefresh();
            },
          ),
        ),
      ),
    );
  }

  Widget _totalCell(
    String text,
    double width,
    ColorScheme scheme, {
    required bool isWinner,
  }) {
    return Container(
      width: width,
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
      color: scheme.secondaryContainer.withValues(alpha: 0.55),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: Text(
              text,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontWeight: FontWeight.w800,
                color: isWinner ? scheme.primary : scheme.onSecondaryContainer,
              ),
            ),
          ),
          if (isWinner) ...[
            const SizedBox(width: 2),
            Icon(Icons.emoji_events, size: 16, color: scheme.primary),
          ],
        ],
      ),
    );
  }

  Widget _teamTotalRow(
    BoardgameScoreGrid grid,
    Map<String, int> teamTotals,
    double labelW,
    ColorScheme scheme,
    Set<int> winners,
  ) {
    return _stretchRow([
      _cornerLabel(
        'Total équipe',
        labelW,
        scheme,
        bg: scheme.secondaryContainer.withValues(alpha: 0.55),
        bold: true,
      ),
      ..._teamSpans().map((s) {
        final total = s.team.isEmpty
            ? '—'
            : (_hideTotals ? '?' : '${teamTotals[s.team] ?? 0}');
        final isWinner = !_hideTotals &&
            s.team.isNotEmpty &&
            winners.any((i) =>
                i >= s.start &&
                i < s.start + s.span) &&
            widget.winCondition != BoardgameWinCondition.cooperative;
        return _totalCell(total, s.width, scheme, isWinner: isWinner);
      }),
    ]);
  }
}

class _TeamSeat {
  String name;
  int seats;
  _TeamSeat(this.name, this.seats);
}