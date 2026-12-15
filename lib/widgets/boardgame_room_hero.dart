import 'dart:collection';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/image_edge_color_cache.dart';
import '../utils/cover_image_url.dart';
import 'bgg_network_image.dart';
import 'boardgame_room_box_format.dart';
import 'boardgame_room_kallax_layout.dart';
import 'boardgame_room_piece_art.dart';
import 'boardgame_room_sound.dart';
import 'boardgame_room_surface.dart';
import 'boardgame_room_table_box3d.dart';
import 'boardgame_room_true_dice.dart';

/// Modèle léger indépendant pour brancher facilement tes CollectionItem Paloma.
class BoardgameTableItem {
  const BoardgameTableItem({
    required this.id,
    required this.title,
    this.imageUrl,
    this.bggId,
    this.minPlayers,
    this.maxPlayers,
    this.playingTime,
    this.gamesPlayed = 0,
    this.rating,
    this.isFavorite = false,
    this.isLoaned = false,
    this.loanedTo,
    this.categories = const [],
    this.isExpansion = false,
  });

  final String id;
  final String title;
  final String? imageUrl;
  final int? bggId;
  final int? minPlayers;
  final int? maxPlayers;
  final int? playingTime;
  final int gamesPlayed;
  final double? rating;
  final bool isFavorite;
  final bool isLoaned;
  final String? loanedTo;
  final List<String> categories;
  final bool isExpansion;

  String get playersLabel {
    if (minPlayers == null && maxPlayers == null) return '—';
    if (minPlayers == maxPlayers || maxPlayers == null) {
      return '${minPlayers ?? maxPlayers} j';
    }
    return '$minPlayers–$maxPlayers j';
  }

  String get durationLabel => playingTime != null ? '$playingTime min' : '—';
}

enum BoardgameRoomCamera { table, shelf }

enum ShelfWoodTheme { rustic, lightOak, darkWalnut, anthracite }

enum ShelfDisplayMode { mixed, spines, covers }

enum TableCardStyle { realCovers, minimalist }

enum TableLayoutMode { fan, free }

enum ChipFilterType { myTable, favorites, unplayed, express, twoPlayers, topRated }

class PokerChipSlot {
  const PokerChipSlot({
    required this.filter,
    required this.color,
    required this.symbol,
  });

  final ChipFilterType filter;
  final Color color;
  final String symbol;

  String get label => switch (filter) {
        ChipFilterType.myTable => 'Ma table',
        ChipFilterType.favorites => 'Favoris',
        ChipFilterType.unplayed => 'Jamais joué',
        ChipFilterType.express => 'Express <30m',
        ChipFilterType.twoPlayers => '2 joueurs',
        ChipFilterType.topRated => 'Mieux notés',
      };

  PokerChipSlot copyWith({
    ChipFilterType? filter,
    Color? color,
    String? symbol,
  }) =>
      PokerChipSlot(
        filter: filter ?? this.filter,
        color: color ?? this.color,
        symbol: symbol ?? this.symbol,
      );
}

class _BoxPiece {
  _BoxPiece({
    required this.motif,
    required this.color,
    required this.targetOffset,
    required this.rotation,
  }) : currentOffset = targetOffset;

  final BoardgamePieceMotif motif;
  final Color color;
  final Offset targetOffset;
  Offset currentOffset;
  final double rotation;
}

class _ShelfCubby {
  _ShelfCubby({required this.itemIds, this.displayAsCover = false});
  final List<String> itemIds;
  bool displayAsCover;
}

class FreeTablePiece {
  FreeTablePiece({
    required this.gameId,
    required this.nx,
    required this.ny,
    this.stackParentId,
    this.tipAngle = 0,
    this.fallT = 0,
    this.vx = 0,
    this.vy = 0,
    this.falling = false,
    this.rotation = 0,
  });

  String gameId;
  double nx;
  double ny;
  String? stackParentId;
  double tipAngle;
  double fallT;
  double vx;
  double vy;
  bool falling;
  double rotation;

  Map<String, dynamic> toJson() => {
        'id': gameId,
        'nx': nx,
        'ny': ny,
        'parent': stackParentId,
        'rot': rotation,
      };

  static FreeTablePiece fromJson(Map<String, dynamic> j) => FreeTablePiece(
        gameId: j['id'] as String,
        nx: (j['nx'] as num?)?.toDouble() ?? 0.5,
        ny: (j['ny'] as num?)?.toDouble() ?? 0.5,
        stackParentId: j['parent'] as String?,
        rotation: (j['rot'] as num?)?.toDouble() ?? 0,
      );
}

class _TidyPose {
  const _TidyPose({required this.nx, required this.ny, required this.rot});
  final double nx;
  final double ny;
  final double rot;
}

/// Layouts de rangement Table libre (coords normalisées, hors zone dé/jetons).
@visibleForTesting
List<({double nx, double ny, double rot})> computeFreeTableTidyPoses({
  required int layout,
  required int count,
  double xMin = 0.07,
  double xMax = 0.93,
  double yMin = 0.08,
  double yMax = 0.66,
}) {
  if (count <= 0) return const [];
  switch (layout % 3) {
    case 0:
      return _tidyPosesRowsPublic(count, xMin, xMax, yMin, yMax);
    case 1:
      return _tidyPosesArcPublic(count, xMin, xMax, yMin, yMax);
    default:
      return _tidyPosesOrganicPublic(count, xMin, xMax, yMin, yMax);
  }
}

List<({double nx, double ny, double rot})> _tidyPosesRowsPublic(
  int n,
  double xMin,
  double xMax,
  double yMin,
  double yMax,
) {
  final rows = n <= 5 ? 1 : 2;
  final topCount = rows == 1 ? n : (n + 1) ~/ 2;
  final bottomCount = n - topCount;
  final poses = <({double nx, double ny, double rot})>[];

  void placeRow(int count, double y) {
    if (count <= 0) return;
    for (var i = 0; i < count; i++) {
      final t = count == 1 ? 0.5 : i / (count - 1);
      final nx = (xMin + t * (xMax - xMin)).clamp(xMin, xMax).toDouble();
      poses.add((nx: nx, ny: y, rot: 0));
    }
  }

  if (rows == 1) {
    placeRow(n, (yMin + yMax) * 0.5);
  } else {
    placeRow(topCount, yMin + (yMax - yMin) * 0.28);
    placeRow(bottomCount, yMin + (yMax - yMin) * 0.72);
  }
  return poses;
}

List<({double nx, double ny, double rot})> _tidyPosesArcPublic(
  int n,
  double xMin,
  double xMax,
  double yMin,
  double yMax,
) {
  final poses = <({double nx, double ny, double rot})>[];
  final cx = (xMin + xMax) * 0.5;
  final cy = (yMin + yMax) * 0.52;
  final rx = (xMax - xMin) * 0.42;
  final ry = (yMax - yMin) * 0.28;
  for (var i = 0; i < n; i++) {
    final t = n == 1 ? 0.5 : i / (n - 1);
    final a = (t - 0.5) * 1.55;
    final nx = (cx + math.sin(a) * rx).clamp(xMin, xMax);
    final ny = (cy - math.cos(a) * ry + ry * 0.15).clamp(yMin, yMax);
    final rot = (t - 0.5) * (20 * math.pi / 180);
    poses.add((nx: nx.toDouble(), ny: ny.toDouble(), rot: rot));
  }
  return poses;
}

List<({double nx, double ny, double rot})> _tidyPosesOrganicPublic(
  int n,
  double xMin,
  double xMax,
  double yMin,
  double yMax,
) {
  final cols = math.max(2, (math.sqrt(n * 1.15)).ceil());
  final rows = (n / cols).ceil();
  final poses = <({double nx, double ny, double rot})>[];
  var i = 0;
  for (var r = 0; r < rows && i < n; r++) {
    final rowCount = math.min(cols, n - i);
    final odd = r.isOdd;
    for (var c = 0; c < rowCount; c++) {
      final denom = rowCount + (odd ? 0.5 : 0.0);
      final tx = rowCount == 1
          ? 0.5
          : ((c + 0.5 + (odd ? 0.5 : 0.0)) / denom).clamp(0.0, 1.0);
      final ty = rows == 1 ? 0.5 : (r + 0.5) / rows;
      final nx = (xMin + tx * (xMax - xMin)).clamp(xMin, xMax);
      final ny = (yMin + ty * (yMax - yMin)).clamp(yMin, yMax);
      final seed = (i * 37 + 11) % 100;
      final rot = ((seed / 100) * 2 - 1) * (3.5 * math.pi / 180);
      poses.add((nx: nx.toDouble(), ny: ny.toDouble(), rot: rot));
      i++;
    }
  }
  return poses;
}

/// Scène interactive complète "Ludothèque Paloma" (100 % Flutter natif).
class BoardgameRoomHero extends StatefulWidget {
  const BoardgameRoomHero({
    super.key,
    required this.items,
    required this.totalGamesCount,
    required this.baseGamesCount,
    required this.expansionsCount,
    required this.wishlistCount,
    required this.favoritesCount,
    required this.totalPlaysCount,
    required this.loanedCount,
    required this.onOpenGame,
    required this.onOpenCollection,
    required this.onOpenWishlist,
    required this.onOpenDiscover,
    required this.onOpenPlays,
    this.onOpenSearch,
    this.onOpenLoans,
    this.onOpenFingerPick,
  });

  final List<BoardgameTableItem> items;
  final int totalGamesCount;
  final int baseGamesCount;
  final int expansionsCount;
  final int wishlistCount;
  final int favoritesCount;
  final int totalPlaysCount;
  final int loanedCount;
  final ValueChanged<BoardgameTableItem> onOpenGame;
  final VoidCallback onOpenCollection;
  final VoidCallback onOpenWishlist;
  final VoidCallback onOpenDiscover;
  final VoidCallback onOpenPlays;
  final VoidCallback? onOpenSearch;
  final VoidCallback? onOpenLoans;
  final VoidCallback? onOpenFingerPick;

  @override
  State<BoardgameRoomHero> createState() => _BoardgameRoomHeroState();
}

class _BoardgameRoomHeroState extends State<BoardgameRoomHero>
    with TickerProviderStateMixin {
  static const Color _bgDark = Color(0xFF121214);
  static const Color _cardDark = Color(0xFF1A1A1F);
  static const Color _amber = Color(0xFFF59E0B);

  BoardgameRoomCamera _camera = BoardgameRoomCamera.table;
  ShelfWoodTheme _woodTheme = ShelfWoodTheme.rustic;
  ShelfDisplayMode _shelfDisplayMode = ShelfDisplayMode.covers;
  TableCardStyle _tableCardStyle = TableCardStyle.realCovers;
  TableLayoutMode _tableMode = TableLayoutMode.fan;
  TableSurfaceTheme _tableSurface = TableSurfaceTheme.greenFelt;
  RoomDecorSettings _decor = RoomDecorSettings();
  double _mugPuff = 0;
  String? _diceWinnerHaloId;
  static const _maxTableBoxes = 12;
  static const _freeTablePrefsKey = 'bg_free_table_v1';
  final Map<String, FreeTablePiece> _freePieces = {};
  final BoardgameRoomSound _sound = BoardgameRoomSound.instance;
  bool _soundEnabled = true;

  bool _lampOn = true;
  bool _tavernCandleMode = false;
  final List<DateTime> _pullHistory = [];
  double _cordAngle = 0.0;
  double _cordAngularVel = 0.0;
  double _cordLength = 94.0;
  double _cordLengthVel = 0.0;
  static const double _cordRestLength = 94.0;
  bool _isDraggingCord = false;
  bool _triggeredOnCurrentDrag = false;
  double _candleTime = 0.0;
  late final Ticker _physicsTicker;
  Duration _lastTick = Duration.zero;

  late List<_ShelfCubby> _cubbies;
  late List<String> _tableGameIds;
  String? _draggingGameId;
  Offset? _panGrabOffset;
  bool _panOutsideHint = false;
  double _lampSwayTime = 0;
  int _tidyLayoutIndex = 0;
  final Map<String, _TidyPose> _tidyFrom = {};
  final Map<String, _TidyPose> _tidyTo = {};
  late final AnimationController _tidyCtrl;

  int? _hoveredCardIndex;
  Offset _hoverLocalNorm = Offset.zero;
  String? _selectedGameId;
  bool _isBoxOpen = false;
  List<_BoxPiece> _activePieces = [];
  bool _isSuctioning = false;

  bool _isRollingDice = false;
  int _activeChipIndex = 0;
  List<String> _manualTableIds = [];
  final Map<String, Color> _dominantColors = {};
  final Set<String> _colorQueued = {};
  final Queue<BoardgameTableItem> _colorQueue = Queue<BoardgameTableItem>();
  int _colorWorkers = 0;
  static const _colorPrefsKey = 'bg_spine_colors_v1';
  static const _maxColorWorkers = 3;

  KallaxLayoutConfig _kallax = KallaxLayoutConfig();
  int _diceFace = 0;
  int? _diceRollingFace;
  int? _highlightedCubbyIndex;
  double _cubbyPulse = 0;
  List<PokerChipSlot> _chips = const [
    PokerChipSlot(
      filter: ChipFilterType.myTable,
      color: Color(0xFFD97706),
      symbol: '⌂',
    ),
    PokerChipSlot(
      filter: ChipFilterType.favorites,
      color: Color(0xFFF59E0B),
      symbol: '★',
    ),
    PokerChipSlot(
      filter: ChipFilterType.unplayed,
      color: Color(0xFF14B8A6),
      symbol: '0',
    ),
    PokerChipSlot(
      filter: ChipFilterType.express,
      color: Color(0xFF8B5CF6),
      symbol: '⚡',
    ),
  ];

  String? _toastMessage;
  int _toastToken = 0;

  late final AnimationController _shuffleCtrl;
  late final AnimationController _diceCtrl;
  late final AnimationController _diceHoldCtrl;
  late final AnimationController _boxOpenCtrl;
  late final AnimationController _suctionCtrl;

  Map<String, BoardgameTableItem> get _byId => {
        for (final item in widget.items) item.id: item,
      };

  @override
  void initState() {
    super.initState();
    _initLayout();

    _shuffleCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 520),
    );
    _diceCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 680),
    );
    _diceHoldCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 550),
    )..addStatusListener((status) {
        if (status == AnimationStatus.completed) {
          _diceHoldCtrl.reset();
          HapticFeedback.mediumImpact();
          if (widget.onOpenFingerPick != null) {
            widget.onOpenFingerPick!();
          } else {
            _showToast('✋ Jeu du doigt déclenché !');
          }
        }
      });

    _boxOpenCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 480),
    );
    _suctionCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 620),
    );
    _tidyCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 320),
    )..addListener(_onTidyTick)..addStatusListener((status) {
        if (status == AnimationStatus.completed) {
          _tidyFrom.clear();
          _tidyTo.clear();
          _saveFreeTable();
        }
      });

    _physicsTicker = createTicker(_onPhysicsTick)..start();
    _bootstrapRoomPrefs();
  }

  void _onTidyTick() {
    if (!mounted || _tidyTo.isEmpty) return;
    final t = Curves.easeOutCubic.transform(_tidyCtrl.value);
    setState(() {
      for (final id in _tidyTo.keys) {
        if (_draggingGameId == id) continue;
        final p = _freePieces[id];
        final from = _tidyFrom[id];
        final to = _tidyTo[id];
        if (p == null || from == null || to == null) continue;
        p.nx = from.nx + (to.nx - from.nx) * t;
        p.ny = from.ny + (to.ny - from.ny) * t;
        p.rotation = from.rot + (to.rot - from.rot) * t;
        p.tipAngle = 0;
        p.stackParentId = null;
        p.falling = false;
        p.fallT = 0;
      }
    });
  }

  Future<void> _bootstrapRoomPrefs() async {
    final layout = await KallaxLayoutConfig.load();
    await _loadColorCache();
    await ImageEdgeColorCache.instance.ensurePrefsLoaded();
    await BoxFormatStore.load();
    await _sound.load();
    await _loadFreeTable();
    final surface = await TableSurfaceTheme.load();
    final decor = await RoomDecorSettings.load();
    if (!mounted) return;
    setState(() {
      _kallax = layout;
      _tableSurface = surface;
      _decor = decor;
      _soundEnabled = _sound.enabled;
      _initLayout(preserveTable: true);
      _ensureFreePiecesForTable();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      for (final item in widget.items) {
        _enqueueDominantColor(item);
      }
    });
  }

  BoxFormat _formatOf(BoardgameTableItem item) => BoxFormatStore.resolve(
        id: item.id,
        title: item.title,
        isExpansion: item.isExpansion,
        playingTime: item.playingTime,
      );

  Future<void> _setBoxFormat(String id, BoxFormat format) async {
    await BoxFormatStore.set(id, format);
    if (mounted) setState(() {});
  }

  Future<void> _toggleSound() async {
    await _sound.ensureStarted();
    setState(() {
      _soundEnabled = !_soundEnabled;
      _sound.enabled = _soundEnabled;
    });
    if (_soundEnabled) await _sound.playClick();
  }

  Future<void> _loadFreeTable() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final mode = prefs.getString('bg_table_mode_v1');
      if (mode == 'free') _tableMode = TableLayoutMode.free;
      final raw = prefs.getString(_freeTablePrefsKey);
      if (raw == null || raw.isEmpty) return;
      final list = jsonDecode(raw) as List<dynamic>;
      _freePieces
        ..clear()
        ..addEntries(
          list.whereType<Map>().map((m) {
            final p = FreeTablePiece.fromJson(Map<String, dynamic>.from(m));
            return MapEntry(p.gameId, p);
          }),
        );
    } catch (_) {}
  }

  Future<void> _saveFreeTable() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        'bg_table_mode_v1',
        _tableMode == TableLayoutMode.free ? 'free' : 'fan',
      );
      await prefs.setString(
        _freeTablePrefsKey,
        jsonEncode([for (final p in _freePieces.values) p.toJson()]),
      );
    } catch (_) {}
  }

  void _ensureFreePiecesForTable() {
    for (final id in _tableGameIds) {
      _freePieces.putIfAbsent(
        id,
        () => FreeTablePiece(
          gameId: id,
          nx: 0.28 + (_freePieces.length % 5) * 0.12,
          ny: 0.35 + (_freePieces.length % 3) * 0.15,
        ),
      );
    }
    _freePieces.removeWhere((k, _) => !_tableGameIds.contains(k));
  }

  @override
  void didUpdateWidget(covariant BoardgameRoomHero oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.items.length != widget.items.length) {
      _initLayout(preserveTable: true);
    }
  }

  @override
  void dispose() {
    _physicsTicker.dispose();
    _shuffleCtrl.dispose();
    _diceCtrl.dispose();
    _diceHoldCtrl.dispose();
    _boxOpenCtrl.dispose();
    _suctionCtrl.dispose();
    _tidyCtrl.dispose();
    super.dispose();
  }

  void _initLayout({bool preserveTable = false}) {
    final all = widget.items;
    final prevTable = preserveTable ? List<String>.from(_tableGameIds) : null;
    final favs = all.where((e) => e.isFavorite).toList();
    final tableSource = favs.length >= 4 ? favs : all;
    if (!preserveTable || _tableGameIds.isEmpty) {
      _tableGameIds = tableSource.take(_maxTableBoxes).map((e) => e.id).toList();
      _manualTableIds = List<String>.from(_tableGameIds);
    } else if (prevTable != null) {
      final ids = all.map((e) => e.id).toSet();
      _tableGameIds = prevTable.where(ids.contains).toList();
      _manualTableIds =
          _manualTableIds.where(ids.contains).toList();
    }

    final placed = <String>{..._tableGameIds};
    final remaining =
        all.where((e) => !placed.contains(e.id)).toList();

    // 1 boîte / case — agrandir les rangées pour toute la collection.
    final perRow = math.max(
      1,
      _kallax.leftWingCols + _kallax.centerCols + _kallax.rightWingCols,
    );
    final neededRows = remaining.isEmpty
        ? _kallax.rows
        : math.max(_kallax.rows, (remaining.length / perRow).ceil());
    _kallax.rows = neededRows.clamp(2, 30);
    _kallax.clamp();

    _cubbies = List.generate(
      _kallax.slotCount,
      (_) => _ShelfCubby(itemIds: []),
    );
    var cursor = 0;
    for (var c = 0; c < _cubbies.length && cursor < remaining.length; c++) {
      _cubbies[c] = _ShelfCubby(
        itemIds: [remaining[cursor].id],
        displayAsCover: true,
      );
      cursor++;
    }
    // Si encore trop : élargir le centre puis re-pack
    while (cursor < remaining.length && _kallax.centerCols < 7) {
      _kallax.centerCols += 1;
      _kallax.clamp();
      final moreRows =
          math.max(_kallax.rows, ((remaining.length) /
                  math.max(
                    1,
                    _kallax.leftWingCols +
                        _kallax.centerCols +
                        _kallax.rightWingCols,
                  ))
              .ceil());
      _kallax.rows = moreRows.clamp(2, 30);
      _kallax.clamp();
      _cubbies = List.generate(
        _kallax.slotCount,
        (_) => _ShelfCubby(itemIds: []),
      );
      cursor = 0;
      for (var c = 0; c < _cubbies.length && cursor < remaining.length; c++) {
        _cubbies[c] = _ShelfCubby(
          itemIds: [remaining[cursor].id],
          displayAsCover: true,
        );
        cursor++;
      }
    }
  }

  Future<void> _applyKallax(KallaxLayoutConfig next) async {
    next.clamp();
    final old = _kallax;
    final oldCubbies = List<_ShelfCubby>.from(_cubbies);

    final keyed = <String, _ShelfCubby>{};
    void indexSection(List<int> indices, int cols, String section) {
      if (cols <= 0) return;
      for (var i = 0; i < indices.length; i++) {
        final r = i ~/ cols;
        final c = i % cols;
        final idx = indices[i];
        if (idx < 0 || idx >= oldCubbies.length) continue;
        keyed['$section:$r:$c'] = oldCubbies[idx];
      }
    }

    indexSection(old.leftIndices, old.leftWingCols, 'L');
    indexSection(old.centerIndices, old.centerCols, 'C');
    indexSection(old.rightIndices, old.rightWingCols, 'R');

    setState(() {
      _kallax = next;
      _cubbies = List.generate(
        _kallax.slotCount,
        (_) => _ShelfCubby(itemIds: []),
      );

      final usedKeys = <String>{};
      void placeSection(List<int> indices, int cols, String section) {
        if (cols <= 0) return;
        for (var i = 0; i < indices.length; i++) {
          final r = i ~/ cols;
          final c = i % cols;
          final key = '$section:$r:$c';
          final src = keyed[key];
          if (src == null) continue;
          usedKeys.add(key);
          _cubbies[indices[i]] = _ShelfCubby(
            itemIds: List<String>.from(src.itemIds),
            displayAsCover: src.displayAsCover,
          );
        }
      }

      placeSection(_kallax.leftIndices, _kallax.leftWingCols, 'L');
      placeSection(_kallax.centerIndices, _kallax.centerCols, 'C');
      placeSection(_kallax.rightIndices, _kallax.rightWingCols, 'R');

      // Cases supprimées + surplus d'anciennes piles 2×2 → cases libres / nouvelles rangées
      final stranded = <String>[
        for (final e in keyed.entries)
          if (!usedKeys.contains(e.key)) ...e.value.itemIds,
        // Anciennes piles (>1) : garder 1, libérer le reste
        for (final c in _cubbies)
          if (c.itemIds.length > 1) ...c.itemIds.skip(1),
      ];
      for (final c in _cubbies) {
        if (c.itemIds.length > 1) {
          final keep = c.itemIds.first;
          c.itemIds
            ..clear()
            ..add(keep);
          c.displayAsCover = true;
        }
      }

      var cursor = 0;
      for (var c = 0; c < _cubbies.length && cursor < stranded.length; c++) {
        if (_cubbies[c].itemIds.isNotEmpty) continue;
        final id = stranded[cursor++];
        _cubbies[c] = _ShelfCubby(itemIds: [id], displayAsCover: true);
      }

      // Agrandir les rangées plutôt que d'envoyer sur la table
      while (cursor < stranded.length && _kallax.rows < 30) {
        _kallax.rows += 1;
        _kallax.clamp();
        final old = _cubbies;
        _cubbies = List.generate(
          _kallax.slotCount,
          (i) => i < old.length ? old[i] : _ShelfCubby(itemIds: []),
        );
        for (var c = 0; c < _cubbies.length && cursor < stranded.length; c++) {
          if (_cubbies[c].itemIds.isNotEmpty) continue;
          _cubbies[c] = _ShelfCubby(
            itemIds: [stranded[cursor++]],
            displayAsCover: true,
          );
        }
      }
      if (cursor < stranded.length) {
        for (; cursor < stranded.length; cursor++) {
          final id = stranded[cursor];
          if (!_tableGameIds.contains(id)) _tableGameIds.add(id);
          if (!_manualTableIds.contains(id)) _manualTableIds.add(id);
        }
        _showToast('Jeux en trop posés sur la table');
      }
      _tableGameIds = _tableGameIds.toSet().toList();
    });
    await _kallax.save();
  }

  void _onPhysicsTick(Duration elapsed) {
    final dt = _lastTick == Duration.zero
        ? 0.016
        : ((elapsed - _lastTick).inMicroseconds / 1e6).clamp(0.001, 0.033);
    _lastTick = elapsed;

    bool needsRepaint = false;
    _lampSwayTime += dt;
    // Soft lampshade sway always needs a light repaint.
    if ((_lampSwayTime * 20).floor() != ((_lampSwayTime - dt) * 20).floor()) {
      needsRepaint = true;
    }
    if (_tavernCandleMode && _lampOn) {
      _candleTime += dt;
      needsRepaint = true;
    }

    if (!_isDraggingCord) {
      const gravity = 26.0;
      const angularDamping = 3.2;
      const springK = 140.0;
      const lengthDamping = 14.0;

      final aAcc =
          -gravity * math.sin(_cordAngle) - angularDamping * _cordAngularVel;
      _cordAngularVel += aAcc * dt;
      _cordAngle += _cordAngularVel * dt;

      final lAcc = -springK * (_cordLength - _cordRestLength) -
          lengthDamping * _cordLengthVel;
      _cordLengthVel += lAcc * dt;
      _cordLength += _cordLengthVel * dt;

      if (_cordAngle.abs() > 0.001 ||
          _cordAngularVel.abs() > 0.001 ||
          (_cordLength - _cordRestLength).abs() > 0.1) {
        needsRepaint = true;
      }
    }

    // Free-table tip / fall
    for (final p in _freePieces.values) {
      if (p.falling) {
        p.fallT = (p.fallT + dt * 0.85).clamp(0.0, 1.0);
        p.tipAngle += dt * 1.4;
        p.ny += dt * 0.28;
        p.nx += p.vx * dt;
        needsRepaint = true;
        if (p.fallT >= 1.0) {
          final id = p.gameId;
          final name = _byId[id]?.title ?? 'La boîte';
          p.falling = false;
          p.vx = 0;
          p.vy = 0;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) return;
            if (!_tableGameIds.contains(id)) return;
            _returnGameToShelf(id, toast: 'Oups ! $name est tombé de la table');
          });
        }
      } else if (p.tipAngle.abs() > 0.01 || p.vx.abs() > 0.01 || p.vy.abs() > 0.01) {
        // damped settle after overhang slide
        p.vx *= (1 - 4.5 * dt).clamp(0.0, 1.0);
        p.vy *= (1 - 4.5 * dt).clamp(0.0, 1.0);
        p.nx = (p.nx + p.vx * dt).clamp(0.02, 0.98);
        p.ny = (p.ny + p.vy * dt).clamp(0.02, 0.98);
        p.tipAngle *= (1 - 5.0 * dt).clamp(0.0, 1.0);
        needsRepaint = true;
      }
    }

    if (_highlightedCubbyIndex != null) {
      _cubbyPulse = (_cubbyPulse + dt * 3.2) % (math.pi * 2);
      needsRepaint = true;
    }

    if (needsRepaint && mounted) {
      setState(() {});
    }
  }

  bool _isClearlyOutsideTable(double nx, double ny) {
    // ~28px beyond wood frame in normalized free-table space.
    return nx < -0.22 || nx > 1.22 || ny < -0.26 || ny > 1.26;
  }

  bool _isNearOutsideTable(double nx, double ny) {
    return nx < -0.10 || nx > 1.10 || ny < -0.14 || ny > 1.14;
  }

  void _checkTableEdgeDrop(String id) {
    final p = _freePieces[id];
    if (p == null) return;
    // Fall ONLY if released frankly outside the wood frame.
    if (_isClearlyOutsideTable(p.nx, p.ny)) {
      p.falling = true;
      p.vx = (p.nx < 0.5 ? -0.18 : 0.18);
      _sound.playFall();
    } else {
      p.nx = p.nx.clamp(0.0, 1.0);
      p.ny = p.ny.clamp(0.0, 1.0);
      p.tipAngle = 0;
    }
  }

  void _showToast(String msg) {
    final token = ++_toastToken;
    setState(() => _toastMessage = msg);
    Future.delayed(const Duration(milliseconds: 2200), () {
      if (mounted && _toastToken == token) {
        setState(() => _toastMessage = null);
      }
    });
  }

  void _triggerLampToggle() {
    HapticFeedback.selectionClick();
    _sound.ensureStarted();
    _sound.playClick(softCrackle: _tavernCandleMode);
    final now = DateTime.now();
    _pullHistory.removeWhere((t) => now.difference(t).inMilliseconds > 1500);
    _pullHistory.add(now);

    setState(() {
      if (_pullHistory.length >= 3) {
        _pullHistory.clear();
        _lampOn = true;
        _tavernCandleMode = !_tavernCandleMode;
        _showToast(
          _tavernCandleMode
              ? '🕯️ Mode Taverne · Bougie activé !'
              : '💡 Retour à l’éclairage standard',
        );
      } else {
        _lampOn = !_lampOn;
        if (!_lampOn) _tavernCandleMode = false;
      }
    });
  }

  List<BoardgameTableItem> _filteredGamesForChip(ChipFilterType type) {
    final all = widget.items;
    List<BoardgameTableItem> list = switch (type) {
      ChipFilterType.myTable => [
          for (final id in _manualTableIds)
            if (_byId[id] != null) _byId[id]!,
        ],
      ChipFilterType.favorites => all.where((e) => e.isFavorite).toList(),
      ChipFilterType.unplayed => all.where((e) => e.gamesPlayed == 0).toList(),
      ChipFilterType.express =>
        all.where((e) => (e.playingTime ?? 999) <= 30).toList(),
      ChipFilterType.twoPlayers => all
          .where((e) => (e.minPlayers ?? 9) <= 2 && (e.maxPlayers ?? 0) >= 2)
          .toList(),
      ChipFilterType.topRated => (all.toList()
        ..sort((a, b) => (b.rating ?? 0).compareTo(a.rating ?? 0))),
    };
    if (list.isEmpty && type != ChipFilterType.myTable) list = all;
    return list;
  }

  Future<void> _onTapPokerChip(int index) async {
    if (_isBoxOpen) await _closeBoxWithSuction();
    HapticFeedback.lightImpact();
    _sound.playChip();
    final chip = _chips[index];
    setState(() {
      _activeChipIndex = index;
      _selectedGameId = null;
    });

    if (chip.filter == ChipFilterType.myTable) {
      setState(() {
        _tableGameIds = List<String>.from(_manualTableIds);
        _camera = BoardgameRoomCamera.table;
      });
      _showToast('Ma table · sélection manuelle');
      return;
    }

    final pool = _filteredGamesForChip(chip.filter).toList()..shuffle();
    await _shuffleCtrl.forward(from: 0.0);
    if (!mounted) return;
    setState(() {
      _tableGameIds = pool.take(_maxTableBoxes).map((e) => e.id).toList();
      _ensureFreePiecesForTable();
      _camera = BoardgameRoomCamera.table;
    });
    await _shuffleCtrl.reverse();
    _showToast('Main distribuée · ${chip.label}');
  }

  List<(int, String)> get _shelfDicePool => [
        for (var ci = 0; ci < _cubbies.length; ci++)
          for (final id in _cubbies[ci].itemIds) (ci, id),
      ];

  List<BoardgameTableItem> get _tableDicePool => [
        for (final id in _tableGameIds)
          if (_byId[id] != null) _byId[id]!,
      ];

  /// Faces du dé = taille réelle du pool tiré (jamais plus large que le pool).
  int get _diceSides {
    final n = _camera == BoardgameRoomCamera.shelf
        ? _shelfDicePool.length
        : _tableDicePool.length;
    return math.max(n, 1);
  }

  int get _diceDisplayFace {
    if (_diceFace <= 0) return 0;
    return _diceFace.clamp(1, _diceSides);
  }

  Future<void> _rollDice3D() async {
    if (_isRollingDice || widget.items.isEmpty) return;
    if (_isBoxOpen) await _closeBoxWithSuction();
    HapticFeedback.mediumImpact();
    _sound.playDiceRoll();
    final rng = math.Random();

    if (_camera == BoardgameRoomCamera.shelf) {
      final flat = _shelfDicePool;
      if (flat.isEmpty) {
        setState(() {
          _isRollingDice = false;
          _diceFace = 0;
          _diceRollingFace = null;
        });
        _showToast('Armoire vide');
        return;
      }
      final sides = flat.length;
      setState(() {
        _isRollingDice = true;
        _diceRollingFace = 1 + rng.nextInt(sides);
        _highlightedCubbyIndex = null;
      });
      _diceCtrl.forward(from: 0.0);
      for (var i = 0; i < 8; i++) {
        await Future.delayed(const Duration(milliseconds: 70));
        if (!mounted) return;
        setState(() => _diceRollingFace = 1 + rng.nextInt(sides));
      }
      await Future.delayed(const Duration(milliseconds: 120));
      if (!mounted) return;
      final result = 1 + rng.nextInt(sides);
      final pick = flat[result - 1];
      final winner = _byId[pick.$2];
      setState(() {
        _isRollingDice = false;
        _diceFace = result;
        _diceRollingFace = null;
        _highlightedCubbyIndex = pick.$1;
        _selectedGameId = pick.$2;
        _cubbyPulse = 0;
      });
      _showToast(
        winner != null
            ? '🎲 d$sides → $result · ${winner.title}'
            : '🎲 d$sides → $result',
      );
      return;
    }

    // Table view — sides = pool.length strict
    final pool = _tableDicePool;
    if (pool.isEmpty) {
      setState(() {
        _isRollingDice = false;
        _diceFace = 0;
        _diceRollingFace = null;
      });
      _showToast('Table vide — placez des jeux');
      return;
    }
    final sides = pool.length;
    setState(() {
      _isRollingDice = true;
      _diceRollingFace = 1 + rng.nextInt(sides);
      _highlightedCubbyIndex = null;
    });
    _diceCtrl.forward(from: 0.0);
    for (var i = 0; i < 8; i++) {
      await Future.delayed(const Duration(milliseconds: 70));
      if (!mounted) return;
      setState(() => _diceRollingFace = 1 + rng.nextInt(sides));
    }
    await Future.delayed(const Duration(milliseconds: 120));
    if (!mounted) return;
    final result = 1 + rng.nextInt(sides);
    final winner = pool[result - 1];
    setState(() {
      _isRollingDice = false;
      _diceFace = result;
      _diceRollingFace = null;
      _selectedGameId = winner.id;
      _diceWinnerHaloId = winner.id;
      // Bring to front (Z-order)
      _tableGameIds.remove(winner.id);
      _tableGameIds.add(winner.id);
      if (_tableMode == TableLayoutMode.free) {
        final p = _freePieces[winner.id];
        if (p != null) {
          p.nx = 0.48;
          p.ny = 0.42;
          p.stackParentId = null;
          p.rotation = 0;
        }
      } else {
        _tableMode = TableLayoutMode.free;
        _ensureFreePiecesForTable();
        final p = _freePieces[winner.id];
        if (p != null) {
          p.nx = 0.48;
          p.ny = 0.42;
          p.stackParentId = null;
        }
      }
    });
    _saveFreeTable();
    _showToast('🎲 d$sides → $result · ${winner.title}');
    Future.delayed(const Duration(milliseconds: 2200), () {
      if (mounted && _diceWinnerHaloId == winner.id) {
        setState(() => _diceWinnerHaloId = null);
      }
    });
  }

  void _openSelectedBox(BoardgameTableItem item) {
    HapticFeedback.mediumImpact();
    _sound.playCardRustle();
    setState(() {
      _isBoxOpen = true;
      _isSuctioning = false;
      _activePieces = _buildPiecesForGame(item);
    });
    _suctionCtrl.reset();
    _boxOpenCtrl.forward(from: 0.0);
  }

  Future<void> _closeBoxWithSuction() async {
    if (!_isBoxOpen || _isSuctioning) return;
    HapticFeedback.lightImpact();
    _sound.playSuction();
    setState(() => _isSuctioning = true);
    await _suctionCtrl.forward(from: 0.0);
    if (!mounted) return;
    await _boxOpenCtrl.reverse();
    if (!mounted) return;
    setState(() {
      _isBoxOpen = false;
      _isSuctioning = false;
      _activePieces = [];
    });
  }

  List<_BoxPiece> _buildPiecesForGame(BoardgameTableItem item) {
    final baseOffsets = const [
      Offset(-195, -88),
      Offset(195, -92),
      Offset(-215, 22),
      Offset(215, 16),
      Offset(-135, 108),
      Offset(145, 102),
    ];
    final accent = _spineColor(item);
    final specs = pieceKitForGame(
      title: item.title,
      bggId: item.bggId,
      categories: item.categories,
      accent: accent,
    );
    return List.generate(specs.length, (i) {
      final s = specs[i];
      return _BoxPiece(
        motif: s.motif,
        color: s.color,
        targetOffset: baseOffsets[i],
        rotation: (i.isEven ? -1 : 1) * (0.14 + i * 0.03),
      );
    });
  }

  Color _colorForId(String id) {
    const palette = [
      Color(0xFF1D4ED8),
      Color(0xFF0F766E),
      Color(0xFFB45309),
      Color(0xFF7E22CE),
      Color(0xFFBE123C),
      Color(0xFF15803D),
      Color(0xFF0369A1),
      Color(0xFFC2410C),
      Color(0xFFDB2777),
      Color(0xFF0891B2),
      Color(0xFF65A30D),
      Color(0xFFEA580C),
    ];
    var acc = 0;
    for (final c in id.codeUnits) {
      acc = ((acc * 31) + c) & 0x7FFFFFFF;
    }
    return palette[acc % palette.length];
  }

  Color _spineColor(BoardgameTableItem item) =>
      _dominantColors[item.id] ?? _colorForId(item.id);

  Future<void> _loadColorCache() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_colorPrefsKey);
      if (raw == null || raw.isEmpty) return;
      final map = jsonDecode(raw) as Map<String, dynamic>;
      for (final e in map.entries) {
        final v = e.value;
        if (v is int) {
          _dominantColors[e.key] = Color(v);
        } else if (v is String) {
          final parsed = int.tryParse(v);
          if (parsed != null) _dominantColors[e.key] = Color(parsed);
        }
      }
    } catch (_) {}
  }

  Future<void> _saveColorCache() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _colorPrefsKey,
        jsonEncode({
          for (final e in _dominantColors.entries) e.key: e.value.toARGB32(),
        }),
      );
    } catch (_) {}
  }

  void _ensureDominantColor(BoardgameTableItem item) {
    _enqueueDominantColor(item);
  }

  void _enqueueDominantColor(BoardgameTableItem item) {
    final url = item.imageUrl;
    if (url == null || url.isEmpty) return;
    if (_dominantColors.containsKey(item.id)) return;
    if (_colorQueued.contains(item.id)) return;
    _colorQueued.add(item.id);
    _colorQueue.add(item);
    _pumpColorQueue();
  }

  void _pumpColorQueue() {
    while (_colorWorkers < _maxColorWorkers && _colorQueue.isNotEmpty) {
      final item = _colorQueue.removeFirst();
      _colorWorkers++;
      _extractDominantColor(item).whenComplete(() {
        _colorWorkers--;
        if (mounted) _pumpColorQueue();
      });
    }
  }

  Future<void> _extractDominantColor(BoardgameTableItem item) async {
    final url = item.imageUrl;
    if (url == null || url.isEmpty) return;
    if (_dominantColors.containsKey(item.id)) return;
    try {
      final proxied = coverUrlForDisplay(url, large: false);
      final scheme = await ColorScheme.fromImageProvider(
        provider: CachedNetworkImageProvider(proxied),
      );
      if (!mounted) return;
      setState(() => _dominantColors[item.id] = scheme.primary);
      await _saveColorCache();
    } catch (_) {
      // hash fallback already used
    }
  }

  void _moveGameToCubby(String gameId, int targetCubbyIndex) {
    final item = _byId[gameId];
    setState(() {
      _tableGameIds.remove(gameId);
      _manualTableIds.remove(gameId);
      _freePieces.remove(gameId);
      for (final c in _cubbies) {
        c.itemIds.remove(gameId);
      }
      final target = _cubbies[targetCubbyIndex];
      if (target.displayAsCover && target.itemIds.isNotEmpty) {
        final displaced = target.itemIds.removeAt(0);
        target.itemIds.add(gameId);
        final free = _cubbies.firstWhere(
          (c) => !c.displayAsCover &&
              c.itemIds.length < KallaxLayoutConfig.maxStackPerCubby,
          orElse: () => _cubbies.last,
        );
        free.itemIds.add(displaced);
      } else {
        target.itemIds.add(gameId);
        if (target.itemIds.length > 1) target.displayAsCover = false;
      }
    });
    HapticFeedback.selectionClick();
    _sound.playBoxPlace(pitch: item != null ? _formatOf(item).soundPitch : 1.0);
    _saveFreeTable();
    _showToast('📦 Boîte rangée dans la case #${targetCubbyIndex + 1}');
  }

  void _dropGameOnTable(String gameId, {double? nx, double? ny, String? stackOn}) {
    final item = _byId[gameId];
    setState(() {
      for (final c in _cubbies) {
        c.itemIds.remove(gameId);
      }
      _tableGameIds.remove(gameId);
      _tableGameIds.add(gameId);
      _tableGameIds = _tableGameIds.toSet().toList();
      if (_tableGameIds.length > _maxTableBoxes) {
        final overflow = _tableGameIds.sublist(0, _tableGameIds.length - _maxTableBoxes);
        _tableGameIds = _tableGameIds.sublist(_tableGameIds.length - _maxTableBoxes);
        for (final id in overflow) {
          _placeInStackCubby(id);
          _freePieces.remove(id);
        }
      }
      _manualTableIds.remove(gameId);
      _manualTableIds.add(gameId);
      _manualTableIds = _manualTableIds.toSet().toList();
      if (_manualTableIds.length > 24) {
        _manualTableIds = _manualTableIds.take(24).toList();
      }
      _activeChipIndex = 0;
      _camera = BoardgameRoomCamera.table;
      _selectedGameId = gameId;
      if (_tableMode == TableLayoutMode.free || nx != null) {
        _tableMode = TableLayoutMode.free;
        final parent = stackOn;
        _freePieces[gameId] = FreeTablePiece(
          gameId: gameId,
          nx: nx ?? (0.3 + (_tableGameIds.length % 5) * 0.1),
          ny: ny ?? (0.35 + (_tableGameIds.length % 3) * 0.12),
          stackParentId: parent,
        );
      }
      _ensureFreePiecesForTable();
    });
    _saveFreeTable();
    HapticFeedback.mediumImpact();
    final pitch = item != null ? _formatOf(item).soundPitch : 1.0;
    _sound.playBoxPlace(pitch: pitch);
    _showToast('🃏 Posé sur la table !');
  }

  void _returnGameToShelf(String gameId, {String? toast}) {
    setState(() {
      _tableGameIds.remove(gameId);
      _manualTableIds.remove(gameId);
      _freePieces.remove(gameId);
      // clear stack children pointing here
      for (final p in _freePieces.values) {
        if (p.stackParentId == gameId) p.stackParentId = null;
      }
      if (!_placeInStackCubby(gameId)) {
        // force into first cubby
        if (_cubbies.isNotEmpty) {
          _cubbies.first.itemIds.add(gameId);
          _cubbies.first.displayAsCover = false;
        }
      }
      if (_selectedGameId == gameId) _selectedGameId = null;
    });
    _saveFreeTable();
    _sound.playFall();
    _showToast(toast ?? 'Boîte rangée');
  }

  bool _placeInStackCubby(String gameId, {int? exclude}) {
    for (var i = 0; i < _cubbies.length; i++) {
      if (exclude != null && i == exclude) continue;
      final c = _cubbies[i];
      if (c.displayAsCover) continue;
      if (c.itemIds.length < KallaxLayoutConfig.maxStackPerCubby) {
        c.itemIds.add(gameId);
        return true;
      }
    }
    return false;
  }

  void _toggleCubbyDisplay(int cubbyIndex, String gameId) {
    setState(() {
      final cubby = _cubbies[cubbyIndex];
      if (!cubby.itemIds.contains(gameId)) return;

      // Already sole cover of this game → back to stack
      if (cubby.displayAsCover &&
          cubby.itemIds.length == 1 &&
          cubby.itemIds.first == gameId) {
        cubby.displayAsCover = false;
        return;
      }

      final others = cubby.itemIds.where((id) => id != gameId).toList();
      cubby.itemIds
        ..clear()
        ..add(gameId);
      cubby.displayAsCover = true;

      final stranded = <String>[];
      for (final id in others) {
        if (!_placeInStackCubby(id, exclude: cubbyIndex)) {
          stranded.add(id);
        }
      }
      if (stranded.isEmpty) return;

      // Expand center columns rather than lose games
      while (stranded.isNotEmpty && _kallax.centerCols < 7) {
        _kallax.centerCols += 1;
        _kallax.clamp();
        final old = _cubbies;
        _cubbies = List.generate(
          _kallax.slotCount,
          (i) => i < old.length ? old[i] : _ShelfCubby(itemIds: []),
        );
        final still = <String>[];
        for (final id in stranded) {
          if (!_placeInStackCubby(id, exclude: cubbyIndex)) {
            still.add(id);
          }
        }
        stranded
          ..clear()
          ..addAll(still);
      }

      if (stranded.isNotEmpty) {
        // Restore rather than lose
        cubby.itemIds.addAll(stranded);
        cubby.displayAsCover = false;
        _showToast('Armoire pleine — bascule annulée (aucun jeu perdu)');
      } else {
        _kallax.save();
      }
    });
  }

  void _openRulebookDialog() {
    HapticFeedback.lightImpact();
    _sound.playPageTurn();
    showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Dialog(
          backgroundColor: const Color(0xFF18181D),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(color: _amber.withValues(alpha: 0.35), width: 1.2),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(22),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.menu_book_rounded, color: _amber, size: 24),
                      const SizedBox(width: 10),
                      const Expanded(
                        child: Text(
                          'Livre de règles · Personnalisation',
                          style: TextStyle(
                            color: Color(0xFFF4F4F5),
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.pop(ctx),
                        icon: const Icon(Icons.close, color: Color(0xFFA1A1AA)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Sons de la ludothèque',
                          style: TextStyle(
                            color: Color(0xFFD4D4D8),
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: _soundEnabled ? 'Couper le son' : 'Activer le son',
                        onPressed: () async {
                          await _toggleSound();
                          setModalState(() {});
                        },
                        icon: Icon(
                          _soundEnabled
                              ? Icons.volume_up_rounded
                              : Icons.volume_off_rounded,
                          color: _soundEnabled ? _amber : const Color(0xFFA1A1AA),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Bois de la bibliothèque',
                    style: TextStyle(
                      color: Color(0xFFD4D4D8),
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: ShelfWoodTheme.values.map((theme) {
                      final active = _woodTheme == theme;
                      final palette = _woodColors(theme);
                      return InkWell(
                        onTap: () {
                          setState(() => _woodTheme = theme);
                          setModalState(() {});
                        },
                        borderRadius: BorderRadius.circular(12),
                        child: Container(
                          width: 135,
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: const Color(0xFF222228),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: active
                                  ? _amber
                                  : Colors.white.withValues(alpha: 0.1),
                              width: active ? 1.8 : 1,
                            ),
                          ),
                          child: Column(
                            children: [
                              Container(
                                height: 28,
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(6),
                                  gradient: LinearGradient(
                                    colors: [
                                      palette.frameLight,
                                      palette.frameDark,
                                    ],
                                  ),
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                palette.label,
                                style: const TextStyle(
                                  color: Color(0xFFF4F4F5),
                                  fontSize: 12,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    }).toList(),
                  ),

                  const SizedBox(height: 18),
                  const Text(
                    'Tapis de jeu',
                    style: TextStyle(
                      color: Color(0xFFD4D4D8),
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: TableSurfaceTheme.values.map((s) {
                      final active = _tableSurface == s;
                      return InkWell(
                        onTap: () async {
                          setState(() => _tableSurface = s);
                          await s.save();
                          setModalState(() {});
                        },
                        borderRadius: BorderRadius.circular(12),
                        child: Container(
                          width: 92,
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: active
                                  ? _amber
                                  : Colors.white.withValues(alpha: 0.12),
                              width: active ? 1.6 : 1,
                            ),
                            color: const Color(0xFF1F1F26),
                          ),
                          child: Column(
                            children: [
                              Container(
                                height: 36,
                                decoration: BoxDecoration(
                                  color: s.previewColor,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                s.label,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: active
                                      ? _amber
                                      : const Color(0xFFD4D4D8),
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 18),
                  const Text(
                    'Décoration de la salle',
                    style: TextStyle(
                      color: Color(0xFFD4D4D8),
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 8),
                  ...[
                    ('Plante tombante', _decor.hangingPlant, (v) {
                      _decor.hangingPlant = v;
                    }),
                    ('Lanterne', _decor.vintageLantern, (v) {
                      _decor.vintageLantern = v;
                    }),
                    ('Abat-jour visible', _decor.showLampshade, (v) {
                      _decor.showLampshade = v;
                    }),
                    ('Piste à dés', _decor.diceTray, (v) {
                      _decor.diceTray = v;
                    }),
                    ('Tasse chaude', _decor.mugCoaster, (v) {
                      _decor.mugCoaster = v;
                    }),
                  ].map((e) {
                    return SwitchListTile.adaptive(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        e.$1,
                        style: const TextStyle(
                          color: Color(0xFFE4E4E7),
                          fontSize: 13,
                        ),
                      ),
                      value: e.$2,
                      activeThumbColor: _amber,
                      onChanged: (v) async {
                        setState(() => e.$3(v));
                        await _decor.save();
                        setModalState(() {});
                      },
                    );
                  }),
                  const SizedBox(height: 18),
                  const Text(
                    'Disposition des armoires',
                    style: TextStyle(
                      color: Color(0xFFD4D4D8),
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _ruleChip(
                        'Compact 3×4',
                        _kallax.rows == 3 &&
                            _kallax.centerCols == 4 &&
                            _kallax.leftWingCols == 0,
                        () async {
                          await _applyKallax(KallaxLayoutConfig.presetCompact());
                          setModalState(() {});
                        },
                      ),
                      _ruleChip(
                        'Standard U',
                        _kallax.rows == 3 &&
                            _kallax.centerCols == 5 &&
                            _kallax.leftWingCols == 1,
                        () async {
                          await _applyKallax(KallaxLayoutConfig.presetStandardU());
                          setModalState(() {});
                        },
                      ),
                      _ruleChip(
                        'Grande 4×6',
                        _kallax.rows == 4 && _kallax.centerCols == 6,
                        () async {
                          await _applyKallax(KallaxLayoutConfig.presetLarge());
                          setModalState(() {});
                        },
                      ),
                      _ruleChip(
                        'Mur géant',
                        _kallax.rows == 4 && _kallax.centerCols == 7,
                        () async {
                          await _applyKallax(KallaxLayoutConfig.presetGiant());
                          setModalState(() {});
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  _kallaxStepper(
                    'Rangées',
                    _kallax.rows,
                    2,
                    5,
                    (v) async {
                      await _applyKallax(_kallax.copyWith(rows: v));
                      setModalState(() {});
                    },
                  ),
                  _kallaxStepper(
                    'Colonnes centre',
                    _kallax.centerCols,
                    3,
                    7,
                    (v) async {
                      await _applyKallax(_kallax.copyWith(centerCols: v));
                      setModalState(() {});
                    },
                  ),
                  _kallaxStepper(
                    'Aile gauche',
                    _kallax.leftWingCols,
                    0,
                    2,
                    (v) async {
                      await _applyKallax(_kallax.copyWith(leftWingCols: v));
                      setModalState(() {});
                    },
                  ),
                  _kallaxStepper(
                    'Aile droite',
                    _kallax.rightWingCols,
                    0,
                    2,
                    (v) async {
                      await _applyKallax(_kallax.copyWith(rightWingCols: v));
                      setModalState(() {});
                    },
                  ),
                  const SizedBox(height: 18),
                  const Text(
                    'Style des boîtes sur la table',
                    style: TextStyle(
                      color: Color(0xFFD4D4D8),
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: [
                      _ruleChip(
                        'Vraies jaquettes BGG',
                        _tableCardStyle == TableCardStyle.realCovers,
                        () {
                          setState(
                            () => _tableCardStyle = TableCardStyle.realCovers,
                          );
                          setModalState(() {});
                        },
                      ),
                      _ruleChip(
                        'Minimaliste Paloma',
                        _tableCardStyle == TableCardStyle.minimalist,
                        () {
                          setState(
                            () => _tableCardStyle = TableCardStyle.minimalist,
                          );
                          setModalState(() {});
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  const Text(
                    'Affichage sur les étagères',
                    style: TextStyle(
                      color: Color(0xFFD4D4D8),
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: [
                      _ruleChip(
                        'Mixte',
                        _shelfDisplayMode == ShelfDisplayMode.mixed,
                        () {
                          setState(
                            () => _shelfDisplayMode = ShelfDisplayMode.mixed,
                          );
                          setModalState(() {});
                        },
                      ),
                      _ruleChip(
                        'Toutes en tranches',
                        _shelfDisplayMode == ShelfDisplayMode.spines,
                        () {
                          setState(
                            () => _shelfDisplayMode = ShelfDisplayMode.spines,
                          );
                          setModalState(() {});
                        },
                      ),
                      _ruleChip(
                        '100 % couvertures',
                        _shelfDisplayMode == ShelfDisplayMode.covers,
                        () {
                          setState(
                            () => _shelfDisplayMode = ShelfDisplayMode.covers,
                          );
                          setModalState(() {});
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  const Text(
                    'Rôle des 3 jetons de poker',
                    style: TextStyle(
                      color: Color(0xFFD4D4D8),
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 8),
                  ...List.generate(_chips.length, (i) {
                    final chip = _chips[i];
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Row(
                        children: [
                          Container(
                            width: 24,
                            height: 24,
                            decoration: BoxDecoration(
                              color: chip.color,
                              shape: BoxShape.circle,
                              border: Border.all(color: Colors.white, width: 2),
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              chip.symbol,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 11,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: DropdownButtonFormField<ChipFilterType>(
                              initialValue: chip.filter,
                              dropdownColor: const Color(0xFF222228),
                              style: const TextStyle(
                                color: Color(0xFFF4F4F5),
                                fontSize: 13,
                              ),
                              decoration: InputDecoration(
                                isDense: true,
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 8,
                                ),
                                filled: true,
                                fillColor: const Color(0xFF222228),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(10),
                                  borderSide: BorderSide(
                                    color: Colors.white.withValues(alpha: 0.1),
                                  ),
                                ),
                              ),
                              items: ChipFilterType.values
                                  .map(
                                    (f) => DropdownMenuItem(
                                      value: f,
                                      child: Text(
                                        PokerChipSlot(
                                          filter: f,
                                          color: chip.color,
                                          symbol: chip.symbol,
                                        ).label,
                                      ),
                                    ),
                                  )
                                  .toList(),
                              onChanged: (val) {
                                if (val == null) return;
                                setState(() {
                                  final updated =
                                      List<PokerChipSlot>.from(_chips);
                                  updated[i] = updated[i].copyWith(filter: val);
                                  _chips = updated;
                                });
                                setModalState(() {});
                              },
                            ),
                          ),
                        ],
                      ),
                    );
                  }),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _kallaxStepper(
    String label,
    int value,
    int min,
    int max,
    ValueChanged<int> onChanged,
  ) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: const TextStyle(color: Color(0xFFD4D4D8), fontSize: 12.5),
            ),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            onPressed: value > min ? () => onChanged(value - 1) : null,
            icon: const Icon(Icons.remove_circle_outline, size: 20),
          ),
          Text(
            '$value',
            style: const TextStyle(
              color: Color(0xFFF4F4F5),
              fontWeight: FontWeight.w800,
            ),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            onPressed: value < max ? () => onChanged(value + 1) : null,
            icon: const Icon(Icons.add_circle_outline, size: 20),
          ),
        ],
      ),
    );
  }

  Widget _ruleChip(String label, bool selected, VoidCallback onTap) {
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => onTap(),
      selectedColor: _amber.withValues(alpha: 0.25),
      backgroundColor: const Color(0xFF222228),
      side: BorderSide(
        color: selected ? _amber : Colors.white.withValues(alpha: 0.12),
      ),
      labelStyle: TextStyle(
        color: selected ? _amber : const Color(0xFFD4D4D8),
        fontSize: 12,
        fontWeight: FontWeight.w600,
      ),
    );
  }

  _WoodPalette _woodColors(ShelfWoodTheme t) => switch (t) {
        ShelfWoodTheme.rustic => const _WoodPalette(
            label: 'Bois rustique',
            frameLight: Color(0xFF8C5A34),
            frameDark: Color(0xFF4E2F18),
            back: Color(0xFF24160C),
          ),
        ShelfWoodTheme.lightOak => const _WoodPalette(
            label: 'Chêne clair',
            frameLight: Color(0xFFC99D68),
            frameDark: Color(0xFF8C663B),
            back: Color(0xFF3A2B1A),
          ),
        ShelfWoodTheme.darkWalnut => const _WoodPalette(
            label: 'Noyer sombre',
            frameLight: Color(0xFF5A3B28),
            frameDark: Color(0xFF2C1B12),
            back: Color(0xFF160E09),
          ),
        ShelfWoodTheme.anthracite => const _WoodPalette(
            label: 'Kallax Anthracite',
            frameLight: Color(0xFF3F3F46),
            frameDark: Color(0xFF27272A),
            back: Color(0xFF141417),
          ),
      };

  @override
  Widget build(BuildContext context) {
    final windowH = MediaQuery.sizeOf(context).height;
    return Container(
      color: _bgDark,
      width: double.infinity,
      child: Center(
        child: LayoutBuilder(
          builder: (context, outer) {
            final avail = outer.maxWidth;
            final maxW = avail >= 900
                ? math.min(1640.0, avail * 0.94)
                : 1440.0;
            return ConstrainedBox(
              constraints: BoxConstraints(maxWidth: maxW),
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  avail >= 900 ? 10 : 16,
                  8,
                  avail >= 900 ? 10 : 16,
                  24,
                ),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final isDesktop = constraints.maxWidth >= 900;
                    final w = constraints.maxWidth;
                    final stageHeight = isDesktop
                        ? windowH.clamp(620.0, 760.0)
                        : (w >= 760 ? 560.0 : 520.0);

                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _buildSceneToolbar(isDesktop),
                        const SizedBox(height: 8),
                        _buildStage(constraints.maxWidth, stageHeight, isDesktop),
                        const SizedBox(height: 18),
                        _buildQuickAccessGrid(isDesktop),
                        const SizedBox(height: 14),
                        _buildStatsBar(),
                      ],
                    );
                  },
                ),
              ),
            );
          },
        ),
      ),
    );
  }


  void _openPlaceGamePicker() {
    _sound.ensureStarted();
    _sound.playClick();
    var query = '';
    showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) {
          final q = query.trim().toLowerCase();
          final placed = <String>{
            ..._tableGameIds,
            for (final c in _cubbies) ...c.itemIds,
          };
          final unplaced = widget.items
              .where((e) => !placed.contains(e.id))
              .toList();
          final filtered = unplaced.where((e) {
            if (q.isEmpty) return true;
            return e.title.toLowerCase().contains(q);
          }).toList();
          return Dialog(
            backgroundColor: const Color(0xFF18181D),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
              side: BorderSide(color: _amber.withValues(alpha: 0.3)),
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440, maxHeight: 520),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            unplaced.isEmpty
                                ? 'Toute la collection est rangée'
                                : '${unplaced.length} jeux non placés',
                            style: const TextStyle(
                              color: Color(0xFFF4F4F5),
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        IconButton(
                          onPressed: () => Navigator.pop(ctx),
                          icon: const Icon(Icons.close, color: Color(0xFFA1A1AA)),
                        ),
                      ],
                    ),
                    TextField(
                      autofocus: true,
                      style: const TextStyle(color: Color(0xFFF4F4F5)),
                      decoration: InputDecoration(
                        hintText: 'Rechercher dans la collection…',
                        hintStyle: const TextStyle(color: Color(0xFF71717A)),
                        prefixIcon: const Icon(
                          Icons.search,
                          color: Color(0xFFA1A1AA),
                        ),
                        filled: true,
                        fillColor: const Color(0xFF27272A),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide.none,
                        ),
                      ),
                      onChanged: (v) => setModal(() => query = v),
                    ),
                    const SizedBox(height: 10),
                    Expanded(
                      child: filtered.isEmpty
                          ? Center(
                              child: Text(
                                unplaced.isEmpty
                                    ? 'Tous les jeux sont déjà sur la table ou dans l’armoire.'
                                    : 'Aucun jeu trouvé',
                                textAlign: TextAlign.center,
                                style: const TextStyle(color: Color(0xFFA1A1AA)),
                              ),
                            )
                          : ListView.separated(
                              itemCount: filtered.length,
                              separatorBuilder: (_, _) => Divider(
                                height: 1,
                                color: Colors.white.withValues(alpha: 0.06),
                              ),
                              itemBuilder: (_, i) {
                                final item = filtered[i];
                                return ListTile(
                                  dense: true,
                                  title: Text(
                                    item.title,
                                    style: const TextStyle(
                                      color: Color(0xFFF4F4F5),
                                      fontWeight: FontWeight.w600,
                                      fontSize: 13.5,
                                    ),
                                  ),
                                  subtitle: Text(
                                    '${item.playersLabel} · ${item.durationLabel}',
                                    style: const TextStyle(
                                      color: Color(0xFFA1A1AA),
                                      fontSize: 11.5,
                                    ),
                                  ),
                                  trailing: Wrap(
                                    spacing: 4,
                                    children: [
                                      IconButton(
                                        tooltip: 'Sur la table',
                                        onPressed: () {
                                          Navigator.pop(ctx);
                                          _dropGameOnTable(item.id);
                                          setState(() =>
                                              _camera = BoardgameRoomCamera.table);
                                        },
                                        icon: const Icon(
                                          Icons.table_restaurant_rounded,
                                          color: Color(0xFFF59E0B),
                                          size: 20,
                                        ),
                                      ),
                                      IconButton(
                                        tooltip: 'Dans l’armoire',
                                        onPressed: () {
                                          Navigator.pop(ctx);
                                          setState(() {
                                            _tableGameIds.remove(item.id);
                                            _manualTableIds.remove(item.id);
                                            _freePieces.remove(item.id);
                                            for (final c in _cubbies) {
                                              c.itemIds.remove(item.id);
                                            }
                                            if (!_placeInStackCubby(item.id)) {
                                              // expand or force first
                                              if (_cubbies.isNotEmpty) {
                                                _cubbies.first.itemIds.add(item.id);
                                                _cubbies.first.displayAsCover =
                                                    false;
                                              }
                                            }
                                            _camera = BoardgameRoomCamera.shelf;
                                          });
                                          _sound.playBoxPlace(
                                            pitch: _formatOf(item).soundPitch,
                                          );
                                          _showToast(
                                            '📦 ${item.title} rangé dans l’armoire',
                                          );
                                        },
                                        icon: const Icon(
                                          Icons.shelves,
                                          color: Color(0xFFA1A1AA),
                                          size: 20,
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              },
                            ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildSceneToolbar(bool isDesktop) {
    return Row(
        children: [
          _cameraPill(
            icon: Icons.table_restaurant_rounded,
            label: 'Table',
            active: _camera == BoardgameRoomCamera.table,
            onTap: () => setState(() {
              _camera = BoardgameRoomCamera.table;
              _highlightedCubbyIndex = null;
            }),
          ),
          const SizedBox(width: 8),
          _cameraPill(
            icon: Icons.shelves,
            label: 'Armoire',
            active: _camera == BoardgameRoomCamera.shelf,
            onTap: () => setState(() {
              _isBoxOpen = false;
              _selectedGameId = null;
              _camera = BoardgameRoomCamera.shelf;
            }),
          ),
          const SizedBox(width: 8),
          _cameraPill(
            icon: Icons.add_rounded,
            label: 'Placer un jeu',
            active: false,
            onTap: _openPlaceGamePicker,
          ),
          const Spacer(),
          _cameraPill(
            icon: _soundEnabled
                ? Icons.volume_up_rounded
                : Icons.volume_off_rounded,
            label: _soundEnabled ? 'Son' : 'Muet',
            active: _soundEnabled,
            onTap: _toggleSound,
          ),
        ],
    );
  }

  Widget _buildTableModePill() {
    return Material(
      color: Colors.black.withValues(alpha: 0.45),
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: () {
          setState(() {
            _tableMode = _tableMode == TableLayoutMode.free
                ? TableLayoutMode.fan
                : TableLayoutMode.free;
            if (_tableMode == TableLayoutMode.free) {
              _ensureFreePiecesForTable();
            }
          });
          _saveFreeTable();
          _sound.playClick();
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                _tableMode == TableLayoutMode.free
                    ? Icons.grid_on_rounded
                    : Icons.style_rounded,
                size: 14,
                color: _amber,
              ),
              const SizedBox(width: 6),
              Text(
                _tableMode == TableLayoutMode.free ? 'Table libre' : 'Éventail',
                style: const TextStyle(
                  color: Color(0xFFF4F4F5),
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTidyPill() {
    return Material(
      color: Colors.black.withValues(alpha: 0.45),
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: _cycleFreeTableTidy,
        child: const Padding(
          padding: EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.auto_awesome_mosaic_rounded,
                size: 14,
                color: Color(0xFFF59E0B),
              ),
              SizedBox(width: 6),
              Text(
                'Ranger',
                style: TextStyle(
                  color: Color(0xFFF4F4F5),
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTableTopLeftControls() {
    final showTidy =
        _tableMode == TableLayoutMode.free && _tableGameIds.length >= 2;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _buildTableModePill(),
        if (showTidy) ...[
          const SizedBox(width: 8),
          _buildTidyPill(),
        ],
      ],
    );
  }

  List<_TidyPose> _computeTidyPoses(int layout, int count) {
    return [
      for (final p in computeFreeTableTidyPoses(layout: layout, count: count))
        _TidyPose(nx: p.nx, ny: p.ny, rot: p.rot),
    ];
  }

  void _cycleFreeTableTidy() {
    if (_tableMode != TableLayoutMode.free) return;
    final seen = <String>{};
    final ids = <String>[
      for (final id in _tableGameIds)
        if (seen.add(id)) id,
    ];
    if (ids.length < 2) return;

    _ensureFreePiecesForTable();
    final layout = _tidyLayoutIndex % 3;
    final poses = _computeTidyPoses(layout, ids.length);
    if (poses.length != ids.length) return;

    _tidyFrom
      ..clear()
      ..addEntries([
        for (final id in ids)
          MapEntry(
            id,
            _TidyPose(
              nx: _freePieces[id]?.nx ?? 0.5,
              ny: _freePieces[id]?.ny ?? 0.5,
              rot: _freePieces[id]?.rotation ?? 0,
            ),
          ),
      ]);
    _tidyTo
      ..clear()
      ..addEntries([
        for (var i = 0; i < ids.length; i++) MapEntry(ids[i], poses[i]),
      ]);

    // Snap targets into piece state at end via animation; clear stacks now.
    for (final id in ids) {
      final p = _freePieces[id];
      if (p == null) continue;
      p.stackParentId = null;
      p.falling = false;
      p.fallT = 0;
      p.tipAngle = 0;
      p.vx = 0;
      p.vy = 0;
    }

    _tidyLayoutIndex = (_tidyLayoutIndex + 1) % 3;
    _tidyCtrl.forward(from: 0);

    final toast = switch (layout) {
      0 => '✨ Rangé en ligne',
      1 => '✨ Rangé en arc',
      _ => '✨ Rangé en groupe aéré',
    };
    _showToast(toast);
    _sound.playCardRustle();
  }

  void _cancelTidyFor(String id) {
    _tidyFrom.remove(id);
    _tidyTo.remove(id);
  }

  Widget _buildStage(double width, double height, bool isDesktop) {
    final flicker = _tavernCandleMode && _lampOn
        ? 0.88 +
            0.08 * math.sin(_candleTime * 9.5) +
            0.04 * math.sin(_candleTime * 17.3)
        : 1.0;

    final glowColor = _tavernCandleMode
        ? const Color(0xFFFF8A1F)
        : const Color(0xFFF59E0B);

    final selectedItem =
        _selectedGameId != null ? _byId[_selectedGameId] : null;
    final isShelf = _camera == BoardgameRoomCamera.shelf;

    return Container(
      height: height,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: const Color(0xFF141418),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
      ),
      child: Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {
                if (_isBoxOpen) {
                  _closeBoxWithSuction();
                  return;
                }
                if (_selectedGameId != null ||
                    _highlightedCubbyIndex != null) {
                  setState(() {
                    _selectedGameId = null;
                    _highlightedCubbyIndex = null;
                    _diceWinnerHaloId = null;
                  });
                  return;
                }
                if (!isShelf) {
                  _sound.playClick();
                  setState(() => _camera = BoardgameRoomCamera.shelf);
                }
              },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 450),
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: const Alignment(0.0, -0.55),
                    radius: _lampOn ? 1.05 : 0.7,
                    colors: [
                      _lampOn
                          ? glowColor.withValues(alpha: 0.24 * flicker)
                          : const Color(0xFF1E1E26).withValues(alpha: 0.3),
                      const Color(0xFF141418),
                      const Color(0xFF0E0E11),
                    ],
                  ),
                ),
              ),
            ),
          ),

          // --- SHELF VIEW: full U armoire + bottom table ledge ---
          if (isShelf) ...[
            AnimatedPositioned(
              duration: const Duration(milliseconds: 420),
              curve: Curves.easeOutCubic,
              top: 10,
              left: isDesktop ? width * 0.02 : 6,
              right: isDesktop ? width * 0.02 : 6,
              bottom: height * 0.16,
              child: AnimatedOpacity(
                duration: const Duration(milliseconds: 320),
                opacity: _lampOn ? 1.0 : 0.45,
                child: _buildUShapedWoodenShelf(isDesktop),
              ),
            ),
            Positioned(
              left: isDesktop ? width * 0.02 : 6,
              right: isDesktop ? width * 0.02 : 6,
              bottom: 4,
              height: height * 0.16,
              child: DragTarget<String>(
                onAcceptWithDetails: (d) => _dropGameOnTable(d.data),
                builder: (context, candidates, _) {
                  final hot = candidates.isNotEmpty;
                  final peek = [
                    for (final id in _tableGameIds.take(6))
                      if (_byId[id] != null) _byId[id]!,
                  ];
                  return GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      _sound.playClick();
                      setState(() => _camera = BoardgameRoomCamera.table);
                    },
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          CustomPaint(
                            painter: TableSurfacePainter(
                              lampOn: _lampOn,
                              glowColor: glowColor,
                              flicker: flicker,
                              frameLight: _woodColors(_woodTheme).frameLight,
                              frameDark: _woodColors(_woodTheme).frameDark,
                              surface: _tableSurface,
                              highlightDrop: hot,
                            ),
                          ),
                          // Peek: centered in clear band (never behind dX / rules)
                          LayoutBuilder(
                            builder: (context, box) {
                              const leftSafe = 160.0;
                              const mini = 48.0;
                              const gap = 8.0;
                              final usable = (box.maxWidth - leftSafe - 16)
                                  .clamp(0.0, box.maxWidth);
                              final totalW = peek.isEmpty
                                  ? 0.0
                                  : peek.length * mini +
                                      (peek.length - 1) * gap;
                              final start = leftSafe +
                                  ((usable - totalW) / 2).clamp(0.0, usable);
                              return Stack(
                                children: [
                                  for (var i = 0; i < peek.length; i++)
                                    Positioned(
                                      left: start + i * (mini + gap),
                                      bottom: 10,
                                      width: mini,
                                      height: mini,
                                      child: Opacity(
                                        opacity: 0.92,
                                        child: _buildTableBox3D(
                                          peek[i],
                                          width: mini,
                                          stackElevation: 0,
                                        ),
                                      ),
                                    ),
                                ],
                              );
                            },
                          ),
                          if (hot)
                            Center(
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 6,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.black.withValues(alpha: 0.55),
                                  borderRadius: BorderRadius.circular(999),
                                  border: Border.all(color: _amber, width: 1.4),
                                ),
                                child: const Text(
                                  'Déposer sur la table',
                                  style: TextStyle(
                                    color: Color(0xFFF59E0B),
                                    fontWeight: FontWeight.w700,
                                    fontSize: 12,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ],

          // --- TABLE VIEW: big table + faint shelf décor ---
          if (!isShelf) ...[
            Positioned(
              top: -8,
              left: isDesktop ? width * 0.06 : 16,
              right: isDesktop ? width * 0.06 : 16,
              height: height * 0.28,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  if (_isBoxOpen) {
                    _closeBoxWithSuction();
                    return;
                  }
                  if (_selectedGameId != null ||
                      _highlightedCubbyIndex != null) {
                    setState(() {
                      _selectedGameId = null;
                      _highlightedCubbyIndex = null;
                      _diceWinnerHaloId = null;
                    });
                    return;
                  }
                  _sound.playClick();
                  setState(() => _camera = BoardgameRoomCamera.shelf);
                },
                child: ImageFiltered(
                  imageFilter: ui.ImageFilter.blur(sigmaX: 3.5, sigmaY: 3.5),
                  child: Opacity(
                    opacity: 0.26,
                    child: IgnorePointer(
                      child: _buildUShapedWoodenShelf(isDesktop),
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              left: isDesktop ? width * 0.02 : 6,
              right: isDesktop ? width * 0.02 : 6,
              top: height * 0.18,
              bottom: 8,
              child: DragTarget<String>(
                onAcceptWithDetails: (details) =>
                    _dropGameOnTable(details.data),
                builder: (context, candidates, _) {
                  final isHot = candidates.isNotEmpty;
                  return GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      if (_isBoxOpen) {
                        _closeBoxWithSuction();
                        return;
                      }
                      if (_selectedGameId != null ||
                          _highlightedCubbyIndex != null) {
                        setState(() {
                          _selectedGameId = null;
                          _highlightedCubbyIndex = null;
                          _diceWinnerHaloId = null;
                        });
                      }
                    },
                    child: Stack(
                      children: [
                        Positioned.fill(
                          child: RepaintBoundary(
                            child: CustomPaint(
                              painter: TableSurfacePainter(
                                lampOn: _lampOn,
                                glowColor: glowColor,
                                flicker: flicker,
                                frameLight: _woodColors(_woodTheme).frameLight,
                                frameDark: _woodColors(_woodTheme).frameDark,
                                surface: _tableSurface,
                                highlightDrop: isHot,
                              ),
                            ),
                          ),
                        ),
                        Positioned(
                          top: 14,
                          left: 14,
                          child: _buildTableTopLeftControls(),
                        ),
                        if (_decor.mugCoaster)
                          Positioned(
                            left: 18,
                            top: 22,
                            width: 44,
                            height: 56,
                            child: GestureDetector(
                              onTap: () {
                                setState(() => _mugPuff = 1.0);
                                Future.delayed(
                                  const Duration(milliseconds: 900),
                                  () {
                                    if (mounted) {
                                      setState(() => _mugPuff = 0);
                                    }
                                  },
                                );
                              },
                              child: const SizedBox.expand(),
                            ),
                          ),
                      ],
                    ),
                  );
                },
              ),
            ),
            Positioned.fill(
              child: Align(
                alignment: const Alignment(0, 0.18),
                child: _buildInteractiveFan(width, isDesktop),
              ),
            ),
            if (!_isBoxOpen)
              Positioned(
                right: isDesktop ? 34 : 14,
                bottom: isDesktop ? 26 : 16,
                child: _buildPokerChipsStack(),
              ),
          ],

          // Dice + rulebook always visible (both views)
          if (!_isBoxOpen)
            Positioned(
              left: isDesktop ? 28 : 12,
              bottom: isDesktop ? 22 : 12,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Stack(
                    alignment: Alignment.bottomCenter,
                    children: [
                      if (_decor.diceTray)
                        IgnorePointer(
                          child: CustomPaint(
                            size: const Size(78, 86),
                            painter: DiceTrayPainter(),
                          ),
                        ),
                      Padding(
                        padding: EdgeInsets.only(
                          bottom: _decor.diceTray ? 10 : 0,
                        ),
                        child: _buildDice3D(),
                      ),
                    ],
                  ),
                  const SizedBox(width: 12),
                  _buildRulebookButton(),
                ],
              ),
            ),

          if (_isBoxOpen && selectedItem != null)
            Positioned.fill(
              child: _buildOpenBoxOverlay(selectedItem, width, height),
            ),

          if (selectedItem != null && !_isBoxOpen)
            Positioned(
              bottom: isShelf ? 10 : 18,
              left: isDesktop ? 120 : 72,
              right: isDesktop ? 24 : 12,
              child: Align(
                alignment: Alignment.bottomCenter,
                child: _buildSelectedActionBar(selectedItem),
              ),
            ),

          if (_highlightedCubbyIndex != null &&
              selectedItem == null &&
              !_isBoxOpen)
            Positioned(
              bottom: isShelf ? 10 : 18,
              left: isDesktop ? 120 : 72,
              right: isDesktop ? 24 : 12,
              child: Align(
                alignment: Alignment.bottomCenter,
                child: _buildCubbyHighlightBar(),
              ),
            ),

          // Abat-jour: jamais en Vue Armoire ; petit en Vue Table si activé
          if (!isShelf)
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: 72,
              child: IgnorePointer(
                child: Center(
                  child: SizedBox(
                    width: 110,
                    height: 72,
                    child: CustomPaint(
                      painter: SuspendedLampshadePainter(
                        lampOn: _lampOn,
                        sway: _cordAngle * 0.35 +
                            math.sin(_lampSwayTime * 0.85) * 0.028,
                        flicker: flicker,
                        glowColor: glowColor,
                        drawShade: _decor.showLampshade,
                      ),
                    ),
                  ),
                ),
              ),
            ),

          Positioned(
            top: 0,
            right: isDesktop ? 18 : 6,
            child: _buildLampCord(),
          ),

          // Room decor (non-interactive; hidden on very small phones)
          if (width >= 520)
            Positioned.fill(
              child: IgnorePointer(
                child: RepaintBoundary(
                  child: CustomPaint(
                    painter: RoomDecorPainter(
                      settings: _decor,
                      lampOn: _lampOn,
                      tavern: _tavernCandleMode,
                      candleTime: _candleTime,
                      isShelfView: isShelf,
                      mugPuff: _mugPuff,
                    ),
                  ),
                ),
              ),
            ),

          if (_toastMessage != null)
            Positioned(
              top: 12,
              left: 0,
              right: 0,
              child: IgnorePointer(
                child: Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFF1F1F26).withValues(alpha: 0.94),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: _amber.withValues(alpha: 0.45),
                      ),
                    ),
                    child: Text(
                      _toastMessage!,
                      style: const TextStyle(
                        color: Color(0xFFF4F4F5),
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildSelectedActionBar(BoardgameTableItem selectedItem) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFF18181E).withValues(alpha: 0.94),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.55),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                selectedItem.title,
                style: const TextStyle(
                  color: Color(0xFFF4F4F5),
                  fontWeight: FontWeight.w700,
                  fontSize: 13.5,
                ),
              ),
              Text(
                '${selectedItem.playersLabel} · ${selectedItem.durationLabel}',
                style: const TextStyle(
                  color: Color(0xFFA1A1AA),
                  fontSize: 11,
                ),
              ),
            ],
          ),
          const SizedBox(width: 14),
          if (_camera == BoardgameRoomCamera.table)
            FilledButton.icon(
              onPressed: () => _openSelectedBox(selectedItem),
              style: FilledButton.styleFrom(
                backgroundColor: _amber,
                foregroundColor: Colors.black,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
              ),
              icon: const Icon(Icons.unarchive_outlined, size: 16),
              label: const Text(
                'Ouvrir la boîte',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5),
              ),
            ),
          if (_camera == BoardgameRoomCamera.table) const SizedBox(width: 8),
          if (_camera == BoardgameRoomCamera.shelf)
            FilledButton.icon(
              onPressed: () => _dropGameOnTable(selectedItem.id),
              style: FilledButton.styleFrom(
                backgroundColor: _amber,
                foregroundColor: Colors.black,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
              ),
              icon: const Icon(Icons.table_restaurant_rounded, size: 16),
              label: const Text(
                'Poser sur la table',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5),
              ),
            ),
          if (_camera == BoardgameRoomCamera.shelf) const SizedBox(width: 8),
          OutlinedButton(
            onPressed: () => widget.onOpenGame(selectedItem),
            style: OutlinedButton.styleFrom(
              foregroundColor: const Color(0xFFF4F4F5),
              side: BorderSide(color: Colors.white.withValues(alpha: 0.2)),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            ),
            child: const Text('Voir la fiche', style: TextStyle(fontSize: 12.5)),
          ),
          const SizedBox(width: 4),
          IconButton(
            visualDensity: VisualDensity.compact,
            onPressed: () => setState(() {
              _selectedGameId = null;
              _highlightedCubbyIndex = null;
            }),
            icon: const Icon(Icons.close, color: Color(0xFFA1A1AA), size: 18),
          ),
        ],
      ),
    );
  }

  Widget _buildCubbyHighlightBar() {
    final idx = _highlightedCubbyIndex;
    if (idx == null || idx < 0 || idx >= _cubbies.length) {
      return const SizedBox.shrink();
    }
    final ids = _cubbies[idx].itemIds;
    final item = ids.isEmpty ? null : _byId[ids.first];
    if (item == null) return const SizedBox.shrink();
    return _buildSelectedActionBar(item);
  }

  Widget _cameraPill({
    required IconData icon,
    required String label,
    required bool active,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
        decoration: BoxDecoration(
          color: active
              ? _amber.withValues(alpha: 0.2)
              : const Color(0xFF1A1A20).withValues(alpha: 0.85),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: active ? _amber : Colors.white.withValues(alpha: 0.12),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: active ? _amber : const Color(0xFFD4D4D8)),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                color: active ? _amber : const Color(0xFFE4E4E7),
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildUShapedWoodenShelf(bool isDesktop) {
    final wood = _woodColors(_woodTheme);
    const isZoomed = true;
    const gap = 8.0;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_kallax.leftWingCols > 0)
          Expanded(
            flex: 2 * _kallax.leftWingCols,
            child: Transform(
              alignment: Alignment.centerRight,
              // Perspective légère — pas de déformation des jaquettes
              transform: Matrix4.identity()
                ..setEntry(3, 2, 0.0006)
                ..rotateY(-0.10),
              child: _kallaxShelfPanel(
                indices: _kallax.leftIndices,
                cols: _kallax.leftWingCols,
                wood: wood,
                isZoomed: isZoomed,
                gap: gap,
              ),
            ),
          ),
        if (_kallax.leftWingCols > 0) const SizedBox(width: 10),
        Expanded(
          flex: 9,
          child: _kallaxShelfPanel(
            indices: _kallax.centerIndices,
            cols: _kallax.centerCols,
            wood: wood,
            isZoomed: isZoomed,
            gap: gap,
          ),
        ),
        if (_kallax.rightWingCols > 0) const SizedBox(width: 10),
        if (_kallax.rightWingCols > 0)
          Expanded(
            flex: 2 * _kallax.rightWingCols,
            child: Transform(
              alignment: Alignment.centerLeft,
              transform: Matrix4.identity()
                ..setEntry(3, 2, 0.0006)
                ..rotateY(0.10),
              child: _kallaxShelfPanel(
                indices: _kallax.rightIndices,
                cols: _kallax.rightWingCols,
                wood: wood,
                isZoomed: isZoomed,
                gap: gap,
              ),
            ),
          ),
      ],
    );
  }

  Widget _kallaxShelfPanel({
    required List<int> indices,
    required int cols,
    required _WoodPalette wood,
    required bool isZoomed,
    required double gap,
  }) {
    if (cols <= 0) return const SizedBox.shrink();
    final rows = <List<int>>[];
    for (var r = 0; r < _kallax.rows; r++) {
      final start = r * cols;
      if (start >= indices.length) break;
      final end = math.min(start + cols, indices.length);
      rows.add(indices.sublist(start, end));
    }
    return Container(
      padding: EdgeInsets.all(isZoomed ? 8 : 5),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [wood.frameLight, wood.frameDark],
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.55),
            blurRadius: 16,
            offset: const Offset(0, 8),
          ),
        ],
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.10),
          width: 1,
        ),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final innerW = constraints.maxWidth;
          final cellW = (innerW - gap * (cols - 1)) / cols;
          final cellH = cellW; // aspect ~1.0
          final contentH =
              rows.length * cellH + math.max(0, rows.length - 1) * gap;
          final needsScroll = contentH > constraints.maxHeight + 1;

          Widget grid = Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var r = 0; r < rows.length; r++) ...[
                if (r > 0) SizedBox(height: gap),
                SizedBox(
                  height: cellH,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var c = 0; c < rows[r].length; c++) ...[
                        if (c > 0) SizedBox(width: gap),
                        SizedBox(
                          width: cellW,
                          child: _buildShelfCubby(
                            rows[r][c],
                            wood,
                            isZoomed,
                          ),
                        ),
                      ],
                      // Pad incomplete last row
                      for (var c = rows[r].length; c < cols; c++) ...[
                        SizedBox(width: gap),
                        SizedBox(width: cellW),
                      ],
                    ],
                  ),
                ),
              ],
            ],
          );

          final scrollable = SingleChildScrollView(
            physics: const BouncingScrollPhysics(),
            child: grid,
          );

          return Stack(
            children: [
              Positioned.fill(
                child: needsScroll ? scrollable : Center(child: grid),
              ),
              if (needsScroll)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  height: 28,
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            wood.frameDark.withValues(alpha: 0),
                            wood.frameDark.withValues(alpha: 0.85),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildShelfCubby(int cubbyIndex, _WoodPalette wood, bool isZoomed) {
    final cubby = _cubbies[cubbyIndex];
    final items = cubby.itemIds
        .map((id) => _byId[id])
        .whereType<BoardgameTableItem>()
        .toList();

    final showAsCover = switch (_shelfDisplayMode) {
      ShelfDisplayMode.covers => items.isNotEmpty,
      ShelfDisplayMode.spines => false,
      ShelfDisplayMode.mixed => cubby.displayAsCover && items.length == 1,
    };

    return DragTarget<String>(
      onAcceptWithDetails: (d) => _moveGameToCubby(d.data, cubbyIndex),
      builder: (context, candidates, _) {
        final isHot = candidates.isNotEmpty;
        return Container(
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            color: wood.back,
            borderRadius: BorderRadius.circular(5),
            border: Border.all(
              color: isHot
                  ? _amber
                  : (_highlightedCubbyIndex == cubbyIndex
                      ? _amber.withValues(
                          alpha: 0.55 + 0.35 * math.sin(_cubbyPulse),
                        )
                      : Colors.black.withValues(alpha: 0.55)),
              width: isHot || _highlightedCubbyIndex == cubbyIndex ? 2.2 : 1,
            ),
            boxShadow: _highlightedCubbyIndex == cubbyIndex
                ? [
                    BoxShadow(
                      color: _amber.withValues(
                        alpha: 0.35 + 0.25 * math.sin(_cubbyPulse),
                      ),
                      blurRadius: 10,
                      spreadRadius: 1,
                    ),
                  ]
                : null,
          ),
          child: Stack(
            children: [
              // Planche / ombre de contact en bas de case
              Positioned(
                left: 2,
                right: 2,
                bottom: 2,
                height: 5,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(2),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.45),
                        blurRadius: 4,
                        offset: const Offset(0, 1),
                      ),
                    ],
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        wood.frameLight.withValues(alpha: 0.35),
                        wood.frameDark.withValues(alpha: 0.55),
                      ],
                    ),
                  ),
                ),
              ),
              Positioned.fill(
                child: items.isEmpty
                    ? const SizedBox.expand()
                    : Padding(
                        padding: const EdgeInsets.fromLTRB(5, 7, 5, 6),
                        child: showAsCover ||
                                _shelfDisplayMode == ShelfDisplayMode.covers
                            ? _buildShelfPhysicalBox(
                                items.first,
                                cubbyIndex,
                              )
                            : _buildShelfBoxWidget(
                                items.first,
                                cubbyIndex,
                                asCover: false,
                                isZoomed: isZoomed,
                              ),
                      ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildShelfPhysicalBox(
    BoardgameTableItem item,
    int cubbyIndex,
  ) {
    _ensureDominantColor(item);
    final edgeBg = (item.imageUrl != null && item.imageUrl!.isNotEmpty)
        ? (ImageEdgeColorCache.instance.cached(item.imageUrl!) ??
            ImageEdgeColorCache.fallback)
        : _spineColor(item);
    final side = 7.0;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: Tooltip(
        message: item.title,
        waitDuration: const Duration(milliseconds: 280),
        child: GestureDetector(
          onTap: () {
            HapticFeedback.selectionClick();
            setState(() {
              _selectedGameId = item.id;
              _highlightedCubbyIndex = cubbyIndex;
            });
          },
          onLongPress: () => _showShelfQuickMenu(item, cubbyIndex),
          child: Draggable<String>(
            data: item.id,
            feedback: Material(
              color: Colors.transparent,
              child: SizedBox(
                width: 72,
                height: 72,
                child: _shelfFaceArt(item, edgeBg),
              ),
            ),
            childWhenDragging: Opacity(
              opacity: 0.25,
              child: _shelfFaceArt(item, edgeBg),
            ),
            child: AnimatedScale(
              duration: const Duration(milliseconds: 140),
              scale: _selectedGameId == item.id ? 1.03 : 1.0,
              child: Align(
                alignment: Alignment.bottomCenter,
                child: AspectRatio(
                  aspectRatio: 1,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      // Contact shadow on wood
                      Positioned(
                        left: 4,
                        right: side,
                        bottom: -1,
                        height: 8,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(4),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.4),
                                blurRadius: 6,
                                offset: const Offset(0, 2),
                              ),
                            ],
                          ),
                        ),
                      ),
                      // Face
                      Positioned(
                        left: 0,
                        top: 0,
                        right: side * 0.7,
                        bottom: 2,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(5),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.12),
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.35),
                                blurRadius: 4,
                                offset: const Offset(1, 2),
                              ),
                            ],
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(4),
                            child: _shelfFaceArt(item, edgeBg),
                          ),
                        ),
                      ),
                      // Thin 3D side
                      Positioned(
                        right: 0,
                        top: 4,
                        bottom: 4,
                        width: side,
                        child: Transform(
                          alignment: Alignment.centerLeft,
                          transform: Matrix4.identity()
                            ..setEntry(3, 2, 0.001)
                            ..rotateY(-0.95),
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              borderRadius: const BorderRadius.horizontal(
                                right: Radius.circular(2),
                              ),
                              gradient: LinearGradient(
                                begin: Alignment.centerLeft,
                                end: Alignment.centerRight,
                                colors: [
                                  Color.lerp(edgeBg, Colors.black, 0.15)!,
                                  Color.lerp(edgeBg, Colors.black, 0.45)!,
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _shelfFaceArt(BoardgameTableItem item, Color edgeBg) {
    final url = item.imageUrl;
    if (url == null || url.isEmpty) {
      return ColoredBox(color: edgeBg);
    }
    return EdgeTintedCoverPad(
      imageUrl: url,
      borderRadius: 4,
      child: BggNetworkImage(
        url: url,
        fit: BoxFit.contain,
        boxedCover: false,
      ),
    );
  }

  double _organicSpineWidthFactor(String id) {
    var h = 0;
    for (final c in id.codeUnits) {
      h = (h * 31 + c) & 0x7fffffff;
    }
    return 0.85 + (h % 14) / 100.0; // 85%–98%
  }

  Widget _buildMatteSpineSlice(
    BoardgameTableItem item,
    Color color,
    bool isZoomed,
  ) {
    final fontSize = isZoomed ? 11.5 : 9.0;
    final wFactor = _organicSpineWidthFactor(item.id);
    return Align(
      alignment: Alignment.center,
      child: FractionallySizedBox(
        widthFactor: wFactor,
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(2.5),
            color: color,
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.45),
                blurRadius: 1.5,
                offset: const Offset(0, 1),
              ),
            ],
          ),
          clipBehavior: Clip.antiAlias,
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (item.imageUrl != null && item.imageUrl!.isNotEmpty)
                BggNetworkImage(
                  url: item.imageUrl!,
                  fit: BoxFit.cover,
                  boxedCover: false,
                ),
              ColoredBox(color: Colors.black.withValues(alpha: 0.42)),
              // Lid seam
              Align(
                alignment: Alignment.topCenter,
                child: Container(
                  height: 1,
                  margin: const EdgeInsets.only(top: 3),
                  color: Colors.white.withValues(alpha: 0.18),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Row(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(2),
                      child: SizedBox(
                        width: 18,
                        height: 18,
                        child: item.imageUrl != null &&
                                item.imageUrl!.isNotEmpty
                            ? BggNetworkImage(
                                url: item.imageUrl!,
                                fit: BoxFit.cover,
                                boxedCover: true,
                              )
                            : ColoredBox(color: color),
                      ),
                    ),
                    const SizedBox(width: 5),
                    Expanded(
                      child: Text(
                        item.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: fontSize,
                          fontWeight: FontWeight.w700,
                          height: 1.05,
                          shadows: const [
                            Shadow(
                              color: Colors.black87,
                              blurRadius: 2,
                              offset: Offset(0, 1),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildShelfBoxWidget(
    BoardgameTableItem item,
    int cubbyIndex, {
    required bool asCover,
    required bool isZoomed,
  }) {
    _ensureDominantColor(item);
    final color = _spineColor(item);

    Widget visual = asCover
        ? ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (item.imageUrl != null && item.imageUrl!.isNotEmpty)
                  BggNetworkImage(
                    url: item.imageUrl!,
                    fit: BoxFit.cover,
                    boxedCover: true,
                  )
                else
                  Container(color: color),
                Container(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Colors.transparent,
                        Colors.black.withValues(alpha: 0.72),
                      ],
                    ),
                  ),
                ),
                if (isZoomed)
                  Positioned(
                    left: 3,
                    right: 3,
                    bottom: 3,
                    child: Text(
                      item.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 9,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                if (item.isLoaned)
                  Positioned(
                    top: 2,
                    right: 2,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 3,
                        vertical: 1,
                      ),
                      color: const Color(0xFFFDE047),
                      child: const Text(
                        'PRÊTÉ',
                        style: TextStyle(
                          color: Colors.black,
                          fontSize: 7,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          )
        : _buildMatteSpineSlice(item, color, isZoomed);

    if (!isZoomed) return visual;

    return MouseRegion(
      cursor: _draggingGameId == item.id
          ? SystemMouseCursors.grabbing
          : SystemMouseCursors.grab,
      child: Draggable<String>(
        data: item.id,
        onDragStarted: () => setState(() => _draggingGameId = item.id),
        onDragEnd: (_) => setState(() => _draggingGameId = null),
        feedback: Material(
          color: Colors.transparent,
          child: Transform.rotate(
            angle: -0.06,
            child: SizedBox(
              width: 78,
              height: 106,
              child: _buildTableCardFace(item, isHovered: true),
            ),
          ),
        ),
        childWhenDragging: Opacity(opacity: 0.25, child: visual),
        child: GestureDetector(
          onTap: () => _showShelfQuickMenu(item, cubbyIndex),
          child: visual,
        ),
      ),
    );
  }

  void _showShelfQuickMenu(BoardgameTableItem item, int cubbyIndex) {
    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: const Color(0xFF1A1A21),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: Colors.white.withValues(alpha: 0.12)),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 340),
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  item.title,
                  style: const TextStyle(
                    color: Color(0xFFF4F4F5),
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${item.playersLabel} · ${item.durationLabel} · ${item.gamesPlayed} parties',
                  style: const TextStyle(
                    color: Color(0xFFA1A1AA),
                    fontSize: 12.5,
                  ),
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: () {
                    Navigator.pop(ctx);
                    _dropGameOnTable(item.id);
                  },
                  style: FilledButton.styleFrom(
                    backgroundColor: _amber,
                    foregroundColor: Colors.black,
                  ),
                  icon: const Icon(Icons.table_restaurant_rounded, size: 18),
                  label: const Text(
                    'Poser sur la table',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
                const SizedBox(height: 12),
                const Text(
                  'Format de boîte',
                  style: TextStyle(
                    color: Color(0xFFA1A1AA),
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: BoxFormat.values.map((f) {
                    final active = _formatOf(item) == f;
                    return ChoiceChip(
                      label: Text(f.label),
                      selected: active,
                      onSelected: (_) async {
                        await _setBoxFormat(item.id, f);
                        if (ctx.mounted) Navigator.pop(ctx);
                        _sound.playBoxPlace(pitch: f.soundPitch);
                      },
                      selectedColor: _amber.withValues(alpha: 0.35),
                      labelStyle: TextStyle(
                        color: active ? _amber : const Color(0xFFE4E4E7),
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                      backgroundColor: const Color(0xFF27272A),
                      side: BorderSide(
                        color: active
                            ? _amber
                            : Colors.white.withValues(alpha: 0.12),
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 8),
                if (cubbyIndex >= 0)
                  OutlinedButton.icon(
                    onPressed: () {
                      Navigator.pop(ctx);
                      _toggleCubbyDisplay(cubbyIndex, item.id);
                    },
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFFF4F4F5),
                      side: BorderSide(
                        color: Colors.white.withValues(alpha: 0.18),
                      ),
                    ),
                    icon: const Icon(Icons.rotate_90_degrees_cw, size: 17),
                    label: const Text('Basculer Tranche / Couverture'),
                  ),
                const SizedBox(height: 8),
                TextButton(
                  onPressed: () {
                    Navigator.pop(ctx);
                    widget.onOpenGame(item);
                  },
                  child: const Text(
                    'Ouvrir la fiche complète',
                    style: TextStyle(
                      color: _amber,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildInteractiveFan(double stageWidth, bool isDesktop) {
    final tableItems = _tableGameIds
        .map((id) => _byId[id])
        .whereType<BoardgameTableItem>()
        .toList();
    if (tableItems.isEmpty) {
      return const Text(
        'Ajoute des jeux à ta collection pour les voir sur la table',
        style: TextStyle(color: Color(0xFFA1A1AA)),
      );
    }

    if (_tableMode == TableLayoutMode.free) {
      return _buildFreeTable(stageWidth, isDesktop, tableItems);
    }

    final cardW = isDesktop ? 132.0 : 100.0;
    final cardH = cardW * 1.06;
    final spread = isDesktop ? 74.0 : 50.0;

    return AnimatedBuilder(
      animation: _shuffleCtrl,
      builder: (context, _) {
        final shuffleT = Curves.easeInOutCubic.transform(_shuffleCtrl.value);
        final count = tableItems.length;
        final mid = (count - 1) / 2.0;

        final order = List.generate(count, (i) => i);
        if (_hoveredCardIndex != null && _hoveredCardIndex! < count) {
          order.remove(_hoveredCardIndex);
          order.add(_hoveredCardIndex!);
        }
        final selIdx = tableItems.indexWhere((e) => e.id == _selectedGameId);
        if (selIdx != -1) {
          order.remove(selIdx);
          order.add(selIdx);
        }

        return SizedBox(
          width: stageWidth,
          height: cardH + 110,
          child: Stack(
            alignment: Alignment.center,
            clipBehavior: Clip.none,
            children: order.map((i) {
              final item = tableItems[i];
              final isSelected = item.id == _selectedGameId;
              final isHovered =
                  _hoveredCardIndex == i && _selectedGameId == null;
              final delta = i - mid;

              double hoverPush = 0;
              if (_hoveredCardIndex != null &&
                  _hoveredCardIndex != i &&
                  _selectedGameId == null) {
                hoverPush = i < _hoveredCardIndex! ? -18.0 : 18.0;
              }

              final baseX = (delta * spread + hoverPush) * (1 - shuffleT);
              final baseY = (delta * delta * 5.2) * (1 - shuffleT);
              final baseAngle = (delta * 0.115) * (1 - shuffleT);

              final targetX = isSelected ? 0.0 : baseX;
              final targetY =
                  isSelected ? -28.0 : (isHovered ? baseY - 26.0 : baseY);
              final targetAngle =
                  isSelected ? 0.0 : (isHovered ? 0.0 : baseAngle);
              final scale = isSelected ? 1.18 : (isHovered ? 1.09 : 1.0);
              final dimOpacity =
                  (_selectedGameId != null && !isSelected) ? 0.32 : 1.0;

              final rotX = isHovered ? -_hoverLocalNorm.dy * 0.16 : 0.0;
              final rotY = isHovered ? _hoverLocalNorm.dx * 0.22 : 0.0;

              return AnimatedPositioned(
                duration: const Duration(milliseconds: 240),
                curve: Curves.easeOutCubic,
                left: stageWidth / 2 - cardW / 2 + targetX,
                top: 48 + targetY,
                child: AnimatedOpacity(
                  duration: const Duration(milliseconds: 220),
                  opacity: _isBoxOpen ? 0.0 : dimOpacity,
                  child: MouseRegion(
                    cursor: SystemMouseCursors.grab,
                    onEnter: (_) => setState(() => _hoveredCardIndex = i),
                    onExit: (_) => setState(() {
                      if (_hoveredCardIndex == i) _hoveredCardIndex = null;
                      _hoverLocalNorm = Offset.zero;
                    }),
                    onHover: (e) {
                      if (_hoveredCardIndex == i) {
                        setState(() {
                          _hoverLocalNorm = Offset(
                            ((e.localPosition.dx / cardW) * 2 - 1)
                                .clamp(-1.0, 1.0),
                            ((e.localPosition.dy / cardH) * 2 - 1)
                                .clamp(-1.0, 1.0),
                          );
                        });
                      }
                    },
                    child: Draggable<String>(
                      data: item.id,
                      feedback: Material(
                        color: Colors.transparent,
                        child: SizedBox(
                          width: cardW * 0.85,
                          height: cardH * 0.85,
                          child: _buildTableBox3D(item, width: cardW * 0.85, isHovered: true),
                        ),
                      ),
                      childWhenDragging: const SizedBox.shrink(),
                      child: GestureDetector(
                        onTap: () {
                          HapticFeedback.selectionClick();
                          setState(() {
                            if (_selectedGameId == item.id) {
                              _openSelectedBox(item);
                            } else {
                              _selectedGameId = item.id;
                              _camera = BoardgameRoomCamera.table;
                            }
                          });
                        },
                        child: Transform(
                          alignment: Alignment.center,
                          transform: Matrix4.identity()
                            ..setEntry(3, 2, 0.0014)
                            ..rotateX(rotX)
                            ..rotateY(rotY)
                            ..rotateZ(targetAngle)
                            ..scaleByDouble(scale, scale, 1.0, 1.0),
                          child: _buildTableBox3D(
                            item,
                            width: cardW,
                            isHovered: isHovered || isSelected,
                            glintOffset:
                                isHovered ? _hoverLocalNorm : Offset.zero,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        );
      },
    );
  }

  Widget _buildTableBox3D(
    BoardgameTableItem item, {
    required double width,
    bool isHovered = false,
    Offset glintOffset = Offset.zero,
    int stackElevation = 0,
  }) {
    _ensureDominantColor(item);
    final format = _formatOf(item);
    final selected = _selectedGameId == item.id;
    return BoardgameRoomTableBox3D(
      title: item.title,
      color: _spineColor(item),
      format: format,
      imageUrl:
          _tableCardStyle == TableCardStyle.realCovers ? item.imageUrl : null,
      width: width,
      isHovered: isHovered,
      isSelected: selected,
      showTitle: isHovered || selected,
      stackElevation: stackElevation,
      glintOffset: glintOffset,
      goldHalo: _diceWinnerHaloId == item.id,
      childOverlay: item.isLoaned
          ? Positioned(
              top: 4,
              right: 4,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                color: const Color(0xFFFDE047),
                child: const Text(
                  'PRÊTÉ',
                  style: TextStyle(
                    color: Colors.black,
                    fontSize: 8,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            )
          : null,
    );
  }

  int? _cubbyIndexOf(String gameId) {
    for (var i = 0; i < _cubbies.length; i++) {
      if (_cubbies[i].itemIds.contains(gameId)) return i;
    }
    return null;
  }

  void _showTableQuickMenu(BoardgameTableItem item) {
    final cubby = _cubbyIndexOf(item.id);
    _showShelfQuickMenu(item, cubby ?? -1);
  }

  Widget _buildFreeTable(
    double stageWidth,
    bool isDesktop,
    List<BoardgameTableItem> tableItems,
  ) {
    final baseW = isDesktop ? 118.0 : 92.0;
    const matH = 320.0;
    final matLeft = stageWidth * 0.1;
    const matTop = 36.0;
    final matW = stageWidth * 0.8;

    // Z-order = order in _tableGameIds (last = top). Dedupe strictly.
    final seen = <String>{};
    final order = <BoardgameTableItem>[];
    for (final id in _tableGameIds) {
      if (!seen.add(id)) continue;
      final it = _byId[id];
      if (it != null && tableItems.any((t) => t.id == id)) {
        order.add(it);
      }
    }
    for (final it in tableItems) {
      if (seen.add(it.id)) order.add(it);
    }

    Offset localToNorm(Offset local, double boxW) {
      final nx = (local.dx - matLeft) / (matW - boxW);
      final ny = (local.dy - matTop) / (matH - boxW * 1.06);
      return Offset(nx, ny);
    }

    return DragTarget<String>(
      onAcceptWithDetails: (d) {
        final nx = 0.45 + (math.Random().nextDouble() - 0.5) * 0.2;
        final ny = 0.5 + (math.Random().nextDouble() - 0.5) * 0.2;
        _dropGameOnTable(d.data, nx: nx, ny: ny);
      },
      builder: (context, candidates, _) {
        return SizedBox(
          width: stageWidth,
          height: matH + 40,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned(
                left: stageWidth * 0.08,
                right: stageWidth * 0.08,
                top: 24,
                height: matH,
                child: const SizedBox.expand(),
              ),
              ...order.map((item) {
                final p = _freePieces[item.id] ??
                    FreeTablePiece(gameId: item.id, nx: 0.5, ny: 0.5);
                final fmt = _formatOf(item);
                final w = baseW *
                    (fmt == BoxFormat.bigBox
                        ? 1.12
                        : fmt == BoxFormat.pouch
                            ? 0.82
                            : 1.0);
                final dragging = _draggingGameId == item.id;
                final outsideHint =
                    dragging && _panOutsideHint;
                final left = matLeft +
                    p.nx * (matW - w) -
                    (p.falling ? p.fallT * 40 : 0);
                final top = matTop +
                    p.ny * (matH - w * 1.06) -
                    (p.falling ? p.fallT * 90 : 0);

                return Positioned(
                  left: left,
                  top: top,
                  child: Opacity(
                    opacity: _isBoxOpen && _selectedGameId != item.id
                        ? 0.15
                        : (1.0 - p.fallT * 0.7),
                    child: Transform.translate(
                      offset: Offset(0, dragging ? -10 : 0),
                      child: Transform.rotate(
                        angle: p.rotation +
                            p.tipAngle +
                            (outsideHint ? 0.12 : 0) +
                            (p.falling ? p.fallT * 1.1 : 0),
                        child: Listener(
                          onPointerSignal: (sig) {
                            if (sig is PointerScrollEvent) {
                              setState(() {
                                p.rotation +=
                                    (sig.scrollDelta.dy > 0 ? 0.06 : -0.06);
                              });
                              _saveFreeTable();
                            }
                          },
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () {
                              HapticFeedback.selectionClick();
                              setState(() {
                                _tableGameIds.remove(item.id);
                                _tableGameIds.add(item.id);
                                _tableGameIds =
                                    _tableGameIds.toSet().toList();
                                if (_selectedGameId == item.id) {
                                  _openSelectedBox(item);
                                } else {
                                  _selectedGameId = item.id;
                                  _camera = BoardgameRoomCamera.table;
                                }
                              });
                              _sound.playCardRustle();
                            },
                            onLongPress: () => _showTableQuickMenu(item),
                            onPanStart: (details) {
                              final box =
                                  context.findRenderObject() as RenderBox?;
                              if (box == null) return;
                              final local =
                                  box.globalToLocal(details.globalPosition);
                              setState(() {
                                _cancelTidyFor(item.id);
                                _draggingGameId = item.id;
                                _panOutsideHint = false;
                                _panGrabOffset = Offset(
                                  local.dx - left,
                                  local.dy - top,
                                );
                                // Bring to front immediately
                                _tableGameIds.remove(item.id);
                                _tableGameIds.add(item.id);
                                _tableGameIds =
                                    _tableGameIds.toSet().toList();
                                p.stackParentId = null;
                                p.falling = false;
                                p.fallT = 0;
                                p.tipAngle = 0;
                              });
                            },
                            onPanUpdate: (details) {
                              final box =
                                  context.findRenderObject() as RenderBox?;
                              if (box == null) return;
                              final local =
                                  box.globalToLocal(details.globalPosition);
                              final grab = _panGrabOffset ?? Offset(w / 2, w / 2);
                              final pieceLocal = Offset(
                                local.dx - grab.dx,
                                local.dy - grab.dy,
                              );
                              // pieceLocal = top-left in mat stack coords (1:1).
                              final norm = localToNorm(pieceLocal, w);
                              setState(() {
                                p.nx = norm.dx;
                                p.ny = norm.dy;
                                _panOutsideHint =
                                    _isNearOutsideTable(p.nx, p.ny);
                              });
                            },
                            onPanEnd: (_) {
                              final wasOutside =
                                  _isClearlyOutsideTable(p.nx, p.ny);
                              setState(() {
                                _draggingGameId = null;
                                _panGrabOffset = null;
                                _panOutsideHint = false;
                                _tableGameIds =
                                    _tableGameIds.toSet().toList();
                              });
                              if (wasOutside) {
                                _checkTableEdgeDrop(item.id);
                              } else {
                                setState(() {
                                  p.nx = p.nx.clamp(0.0, 1.0);
                                  p.ny = p.ny.clamp(0.0, 1.0);
                                  p.tipAngle = 0;
                                });
                                _saveFreeTable();
                                _sound.playBoxPlace(
                                  pitch: _formatOf(item).soundPitch,
                                );
                              }
                            },
                            onPanCancel: () {
                              setState(() {
                                _draggingGameId = null;
                                _panGrabOffset = null;
                                _panOutsideHint = false;
                                p.tipAngle = 0;
                                p.nx = p.nx.clamp(0.0, 1.0);
                                p.ny = p.ny.clamp(0.0, 1.0);
                              });
                              _saveFreeTable();
                            },
                            child: DecoratedBox(
                              decoration: outsideHint
                                  ? BoxDecoration(
                                      borderRadius: BorderRadius.circular(8),
                                      border: Border.all(
                                        color: _amber.withValues(alpha: 0.55),
                                        width: 1.5,
                                      ),
                                    )
                                  : const BoxDecoration(),
                              child: _buildTableBox3D(
                                item,
                                width: w,
                                isHovered: dragging ||
                                    _selectedGameId == item.id,
                                stackElevation: dragging ? 3 : 0,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              }),
            ],
          ),
        );
      },
    );
  }

  Widget _buildTableCardFace(
    BoardgameTableItem item, {
    bool isHovered = false,
    Offset glintOffset = Offset.zero,
  }) {
    _ensureDominantColor(item);
    final baseColor = _spineColor(item);
    final useReal = _tableCardStyle == TableCardStyle.realCovers &&
        item.imageUrl != null &&
        item.imageUrl!.isNotEmpty;

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isHovered ? 0.72 : 0.52),
            blurRadius: isHovered ? 26 : 14,
            offset: Offset(0, isHovered ? 16 : 8),
          ),
          if (isHovered)
            BoxShadow(
              color: _amber.withValues(alpha: 0.28),
              blurRadius: 18,
              spreadRadius: 1,
            ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (useReal)
              BggNetworkImage(
                url: item.imageUrl!,
                fit: BoxFit.cover,
                boxedCover: true,
              )
            else
              _minimalistCoverArt(item, baseColor),
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: const [0.55, 1.0],
                  colors: [
                    Colors.transparent,
                    Colors.black.withValues(alpha: 0.85),
                  ],
                ),
              ),
            ),
            if (isHovered)
              IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment(-1.0 + glintOffset.dx * 0.6, -1.0),
                      end: Alignment(1.0 + glintOffset.dx * 0.6, 1.0),
                      stops: const [0.25, 0.48, 0.65],
                      colors: [
                        Colors.transparent,
                        Colors.white.withValues(alpha: 0.22),
                        Colors.transparent,
                      ],
                    ),
                  ),
                ),
              ),
            Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: isHovered
                      ? _amber.withValues(alpha: 0.75)
                      : Colors.white.withValues(alpha: 0.16),
                  width: isHovered ? 1.6 : 1.1,
                ),
              ),
            ),
            Positioned(
              left: 8,
              right: 8,
              bottom: 8,
              child: Text(
                item.title.toUpperCase(),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.6,
                  shadows: [Shadow(color: Colors.black, blurRadius: 6)],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _minimalistCoverArt(BoardgameTableItem item, Color baseColor) {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.lerp(baseColor, Colors.black, 0.25)!,
            Color.lerp(baseColor, Colors.black, 0.65)!,
          ],
        ),
      ),
      child: Center(
        child: Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: _amber.withValues(alpha: 0.18),
            border: Border.all(color: _amber.withValues(alpha: 0.5), width: 1.5),
          ),
          child: const Icon(Icons.extension_rounded, color: _amber, size: 24),
        ),
      ),
    );
  }

  Widget _buildOpenBoxOverlay(BoardgameTableItem item, double w, double h) {
    return AnimatedBuilder(
      animation: Listenable.merge([_boxOpenCtrl, _suctionCtrl]),
      builder: (context, _) {
        final openT = Curves.easeOutBack.transform(_boxOpenCtrl.value);
        final suctionT = Curves.easeInCubic.transform(_suctionCtrl.value);
        final cx = w / 2;
        final cy = h / 2 - 12;

        return Stack(
          children: [
            Positioned.fill(
              child: GestureDetector(
                onTap: _closeBoxWithSuction,
                child: Container(
                  color: Colors.black.withValues(alpha: 0.68 * _boxOpenCtrl.value),
                ),
              ),
            ),
            Positioned(
              left: cx - 102,
              top: cy - 134,
              width: 204,
              height: 268,
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: const Color(0xFF171A1C),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: _amber.withValues(alpha: 0.45),
                    width: 2,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.75),
                      blurRadius: 30,
                      offset: const Offset(0, 14),
                    ),
                  ],
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Text(
                      'INTÉRIEUR DE LA BOÎTE',
                      style: TextStyle(
                        color: Color(0xFF71717A),
                        fontSize: 9.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1.2,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      item.title,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Color(0xFFF4F4F5),
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '${item.playersLabel} · ${item.durationLabel}',
                      style: const TextStyle(
                        color: _amber,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${item.gamesPlayed} partie(s)${item.rating != null ? ' · ★ ${item.rating!.toStringAsFixed(1)}' : ''}',
                      style: const TextStyle(
                        color: Color(0xFFA1A1AA),
                        fontSize: 12,
                      ),
                    ),
                    const SizedBox(height: 16),
                    OutlinedButton(
                      onPressed: () => widget.onOpenGame(item),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: const Color(0xFFF4F4F5),
                        side: BorderSide(
                          color: Colors.white.withValues(alpha: 0.25),
                        ),
                      ),
                      child: const Text('Voir la fiche'),
                    ),
                  ],
                ),
              ),
            ),
            Positioned(
              left: cx - 102 - (170 * openT),
              top: cy - 134 - (12 * openT),
              width: 196,
              height: 260,
              child: IgnorePointer(
                child: Transform.rotate(
                  angle: -0.14 * openT,
                  child: Opacity(
                    opacity: (1.0 - 0.12 * openT).clamp(0.0, 1.0),
                    child: _buildTableCardFace(item, isHovered: true),
                  ),
                ),
              ),
            ),
            ..._activePieces.asMap().entries.map((entry) {
              final idx = entry.key;
              final piece = entry.value;
              Offset pos;
              double scale;
              double rot;
              if (_isSuctioning) {
                final r = piece.currentOffset.distance * (1 - suctionT);
                final baseTheta = math.atan2(
                  piece.currentOffset.dy,
                  piece.currentOffset.dx,
                );
                final spiralTheta =
                    baseTheta + suctionT * (math.pi * 2.4 + idx * 0.2);
                pos = Offset(r * math.cos(spiralTheta), r * math.sin(spiralTheta));
                scale = (1 - suctionT * 0.85).clamp(0.15, 1.0);
                rot = piece.rotation + suctionT * 5.0;
              } else {
                pos = Offset.lerp(Offset.zero, piece.currentOffset, openT)!;
                scale = openT.clamp(0.0, 1.0);
                rot = piece.rotation;
              }
              return Positioned(
                left: cx + pos.dx - 32,
                top: cy + pos.dy - 32,
                child: GestureDetector(
                  onPanUpdate: _isSuctioning
                      ? null
                      : (d) => setState(() => piece.currentOffset += d.delta),
                  child: MouseRegion(
                    cursor: SystemMouseCursors.grab,
                    child: Transform.rotate(
                      angle: rot,
                      child: Transform.scale(
                        scale: scale,
                        child: _buildPieceToken(piece),
                      ),
                    ),
                  ),
                ),
              );
            }),
            Positioned(
              bottom: 18,
              left: 0,
              right: 0,
              child: Center(
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  decoration: BoxDecoration(
                    color: const Color(0xFF18181E).withValues(alpha: 0.95),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.14),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text(
                        'Déplace les pièces sur la table !',
                        style: TextStyle(color: Color(0xFFD4D4D8), fontSize: 12),
                      ),
                      const SizedBox(width: 12),
                      FilledButton.icon(
                        onPressed: _closeBoxWithSuction,
                        style: FilledButton.styleFrom(
                          backgroundColor: _amber,
                          foregroundColor: Colors.black,
                        ),
                        icon: const Icon(Icons.cyclone_rounded, size: 17),
                        label: const Text(
                          'Ranger la boîte',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildPieceToken(_BoxPiece p) {
    final isCard = p.motif == BoardgamePieceMotif.card;
    return SizedBox(
      width: isCard ? 54 : 52,
      height: isCard ? 74 : 52,
      child: CustomPaint(
        painter: BoardgamePieceArtPainter(motif: p.motif, color: p.color),
      ),
    );
  }

  Widget _buildLampCord() {
    const anchorX = 21.0;
    final pomY = _cordLength.clamp(58.0, 165.0);
    return SizedBox(
      width: 42,
      height: (pomY + 28).clamp(90.0, 200.0),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: IgnorePointer(
              child: CustomPaint(
                painter: _LampCordPainter(
                  anchorX: anchorX,
                  angle: _cordAngle,
                  length: _cordLength,
                  lampOn: _lampOn,
                  candleMode: _tavernCandleMode,
                ),
              ),
            ),
          ),
          // Hit zone strictly around cord + pompon
          Positioned(
            left: 0,
            right: 0,
            top: (pomY - 22).clamp(0.0, 160.0),
            height: 44,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {
                _cordLengthVel = 260;
                _cordAngularVel += 2.2;
                _triggerLampToggle();
              },
              onPanStart: (_) {
                _isDraggingCord = true;
                _triggeredOnCurrentDrag = false;
              },
              onPanUpdate: (details) {
                final localDy =
                    details.localPosition.dy + (pomY - 22).clamp(0.0, 160.0);
                final dx = details.localPosition.dx - anchorX;
                final dy = localDy.clamp(30.0, 175.0);
                final angle = math.atan2(dx, dy).clamp(-0.95, 0.95);
                final length = math.sqrt(dx * dx + dy * dy).clamp(58.0, 165.0);
                setState(() {
                  _cordAngle = angle;
                  _cordLength = length;
                });
                if (length > _cordRestLength + 28 && !_triggeredOnCurrentDrag) {
                  _triggeredOnCurrentDrag = true;
                  _triggerLampToggle();
                }
              },
              onPanEnd: (details) {
                _isDraggingCord = false;
                _cordAngularVel =
                    (details.velocity.pixelsPerSecond.dx / 180.0).clamp(-8.0, 8.0);
              },
              child: MouseRegion(
                cursor: SystemMouseCursors.grab,
                child: const SizedBox.expand(),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDice3D() {
    return AnimatedBuilder(
      animation: Listenable.merge([_diceHoldCtrl, _diceCtrl]),
      builder: (context, _) {
        return BoardgameTrueDice3D(
          animation: _diceCtrl,
          holdProgress: _diceHoldCtrl.value,
          sides: _diceSides,
          face: _diceDisplayFace,
          rollingFace: _diceRollingFace?.clamp(1, _diceSides).toInt(),
          onTap: _rollDice3D,
          onLongPressStart: () => _diceHoldCtrl.forward(from: 0.0),
          onLongPressEnd: () {
            if (_diceHoldCtrl.status != AnimationStatus.completed) {
              _diceHoldCtrl.reset();
            }
          },
        );
      },
    );
  }

  Widget _buildRulebookButton() {
    return GestureDetector(
      onTap: _openRulebookDialog,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CustomPaint(
              size: const Size(52, 58),
              painter: _RulebookPainter(),
            ),
            const SizedBox(height: 6),
            const Text(
              'Règles',
              style: TextStyle(
                color: Color(0xFFA1A1AA),
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPokerChipsStack() {
    final activeChip = _chips[_activeChipIndex];
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: 196,
          height: 74,
          child: Stack(
            alignment: Alignment.center,
            children: List.generate(_chips.length, (i) {
              final chip = _chips[i];
              final isActive = i == _activeChipIndex;
              return Positioned(
                left: i * 42.0,
                top: isActive ? 2 : 10,
                child: GestureDetector(
                  onTap: () => _onTapPokerChip(i),
                  child: MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: AnimatedScale(
                      duration: const Duration(milliseconds: 180),
                      scale: isActive ? 1.12 : 0.96,
                      child: CustomPaint(
                        size: const Size(54, 54),
                        painter: _PokerChipPainter(
                          color: chip.color,
                          symbol: chip.symbol,
                          active: isActive,
                        ),
                      ),
                    ),
                  ),
                ),
              );
            }),
          ),
        ),
        const SizedBox(height: 4),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          decoration: BoxDecoration(
            color: activeChip.color.withValues(alpha: 0.16),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: activeChip.color.withValues(alpha: 0.45)),
          ),
          child: Text(
            activeChip.label,
            style: TextStyle(
              color: activeChip.color,
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildQuickAccessGrid(bool isDesktop) {
    final tiles = [
      _AccessCardData(
        title: 'Ma collection',
        subtitle:
            '${widget.baseGamesCount} jeux · ${widget.expansionsCount} ext.',
        icon: Icons.grid_view_rounded,
        accent: const Color(0xFFF59E0B),
        onTap: widget.onOpenCollection,
      ),
      _AccessCardData(
        title: 'Wishlist',
        subtitle: '${widget.wishlistCount} envies',
        icon: Icons.favorite_border_rounded,
        accent: const Color(0xFFEC4899),
        onTap: widget.onOpenWishlist,
      ),
      _AccessCardData(
        title: 'Découvrir',
        subtitle: 'Tendances BGG',
        icon: Icons.explore_outlined,
        accent: const Color(0xFF38BDF8),
        onTap: widget.onOpenDiscover,
      ),
      _AccessCardData(
        title: 'Parties',
        subtitle: 'Scores & podium',
        icon: Icons.emoji_events_outlined,
        accent: const Color(0xFF10B981),
        onTap: widget.onOpenPlays,
      ),
    ];

    if (isDesktop) {
      return Row(
        children: tiles
            .map(
              (t) => Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: _buildAccessCard(t),
                ),
              ),
            )
            .toList(),
      );
    }

    return GridView.count(
      crossAxisCount: 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 10,
      crossAxisSpacing: 10,
      childAspectRatio: 2.35,
      children: tiles.map(_buildAccessCard).toList(),
    );
  }

  Widget _buildAccessCard(_AccessCardData data) {
    return InkWell(
      onTap: data.onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        decoration: BoxDecoration(
          color: _cardDark,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
        ),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: data.accent.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(11),
                border: Border.all(color: data.accent.withValues(alpha: 0.28)),
              ),
              child: Icon(data.icon, color: data.accent, size: 20),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    data.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Color(0xFFF4F4F5),
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    data.subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Color(0xFF9CA3AF),
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatsBar() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFF16161B),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white.withValues(alpha: 0.06)),
      ),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 14,
        runSpacing: 8,
        children: [
          Wrap(
            spacing: 14,
            children: [
              _statItem(
                '${widget.baseGamesCount}',
                'Jeux',
                const Color(0xFFF4F4F5),
              ),
              _statItem(
                '${widget.expansionsCount}',
                'Ext.',
                const Color(0xFFCBD5E1),
              ),
              _statItem('${widget.favoritesCount}', 'Favoris', _amber),
              _statItem(
                '${widget.totalPlaysCount}',
                'Parties',
                const Color(0xFF10B981),
              ),
              if (widget.loanedCount > 0)
                GestureDetector(
                  onTap: widget.onOpenLoans,
                  child: _statItem(
                    '${widget.loanedCount}',
                    'Prêtés',
                    const Color(0xFFFDE047),
                  ),
                ),
            ],
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (widget.onOpenSearch != null)
                TextButton.icon(
                  onPressed: widget.onOpenSearch,
                  style: TextButton.styleFrom(
                    foregroundColor: const Color(0xFFD4D4D8),
                    visualDensity: VisualDensity.compact,
                  ),
                  icon: const Icon(Icons.search, size: 16),
                  label: const Text('Chercher', style: TextStyle(fontSize: 12)),
                ),
              const SizedBox(width: 6),
              const Text(
                'Tirez 3× la lampe · Appui long dé = Doigt',
                style: TextStyle(color: Color(0xFF71717A), fontSize: 11),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _statItem(String val, String label, Color color) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          val,
          style: TextStyle(
            color: color,
            fontWeight: FontWeight.w800,
            fontSize: 13.5,
          ),
        ),
        const SizedBox(width: 4),
        Text(
          label,
          style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 12.5),
        ),
      ],
    );
  }
}

class _AccessCardData {
  const _AccessCardData({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.accent,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final Color accent;
  final VoidCallback onTap;
}

class _WoodPalette {
  const _WoodPalette({
    required this.label,
    required this.frameLight,
    required this.frameDark,
    required this.back,
  });

  final String label;
  final Color frameLight;
  final Color frameDark;
  final Color back;
}

/// Cordelette pendulaire avec douille + pompon lumineux.
class _LampCordPainter extends CustomPainter {
  const _LampCordPainter({
    required this.anchorX,
    required this.angle,
    required this.length,
    required this.lampOn,
    required this.candleMode,
  });

  final double anchorX;
  final double angle;
  final double length;
  final bool lampOn;
  final bool candleMode;

  @override
  void paint(Canvas canvas, Size size) {
    final anchor = Offset(anchorX, 0);
    final knob = Offset(
      anchorX + length * math.sin(angle),
      length * math.cos(angle),
    );

    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(anchorX, 4), width: 22, height: 8),
        const Radius.circular(4),
      ),
      Paint()..color = const Color(0xFF3F3F46),
    );

    canvas.drawLine(
      anchor,
      knob,
      Paint()
        ..color = const Color(0xFFD4D4D8).withValues(alpha: 0.75)
        ..strokeWidth = 2.0
        ..strokeCap = StrokeCap.round,
    );

    final accent =
        candleMode ? const Color(0xFFFF7A00) : const Color(0xFFF59E0B);

    if (lampOn) {
      canvas.drawCircle(
        knob,
        18,
        Paint()
          ..color = accent.withValues(alpha: 0.32)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10),
      );
    }

    canvas.save();
    canvas.translate(knob.dx, knob.dy);
    canvas.rotate(-angle);
    final knobRect = RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset.zero, width: 13, height: 24),
      const Radius.circular(7),
    );
    canvas.drawRRect(
      knobRect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: lampOn
              ? [const Color(0xFFFDE68A), accent]
              : [const Color(0xFF71717A), const Color(0xFF3F3F46)],
        ).createShader(knobRect.outerRect),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _LampCordPainter old) =>
      old.angle != angle ||
      old.length != length ||
      old.lampOn != lampOn ||
      old.candleMode != candleMode;
}


/// Vrai jeton de poker cranté avec rayures radiales casino.
class _PokerChipPainter extends CustomPainter {
  const _PokerChipPainter({
    required this.color,
    required this.symbol,
    required this.active,
  });

  final Color color;
  final String symbol;
  final bool active;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final r = size.width / 2 - 2;

    canvas.drawCircle(
      center.translate(0, 4),
      r,
      Paint()
        ..color = Colors.black.withValues(alpha: 0.55)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
    );

    canvas.drawCircle(center, r, Paint()..color = color);

    final stripePaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.9)
      ..strokeWidth = 4.6
      ..style = PaintingStyle.stroke;
    for (int i = 0; i < 6; i++) {
      final start = i * (math.pi / 3) - 0.16;
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: r - 2.3),
        start,
        0.32,
        false,
        stripePaint,
      );
    }

    canvas.drawCircle(center, r * 0.68, Paint()..color = const Color(0xFF18181F));
    canvas.drawCircle(
      center,
      r * 0.68,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4
        ..color = Colors.white.withValues(alpha: active ? 0.8 : 0.35),
    );

    final tp = TextPainter(
      text: TextSpan(
        text: symbol,
        style: TextStyle(
          color: active ? Colors.white : const Color(0xFFD4D4D8),
          fontSize: 16,
          fontWeight: FontWeight.w800,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, center - Offset(tp.width / 2, tp.height / 2));
  }

  @override
  bool shouldRepaint(covariant _PokerChipPainter old) =>
      old.color != color || old.symbol != symbol || old.active != active;
}

/// Miniature illustrée du Livre de règles (tranche + pages crème + dorures).
class _RulebookPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final rect = RRect.fromRectAndRadius(
      Rect.fromLTWH(4, 3, size.width - 8, size.height - 6),
      const Radius.circular(6),
    );

    canvas.drawRRect(
      rect.shift(const Offset(0, 5)),
      Paint()
        ..color = Colors.black.withValues(alpha: 0.55)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7),
    );

    canvas.drawRRect(
      rect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF6B2D2C), Color(0xFF3D1719)],
        ).createShader(rect.outerRect),
    );

    canvas.drawRRect(
      RRect.fromRectAndCorners(
        Rect.fromLTWH(4, 3, 9, size.height - 6),
        topLeft: const Radius.circular(6),
        bottomLeft: const Radius.circular(6),
      ),
      Paint()..color = const Color(0xFF2B0F11),
    );

    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(11, size.height - 9, size.width - 17, 4),
        const Radius.circular(2),
      ),
      Paint()..color = const Color(0xFFF3E8D2),
    );

    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(16, 10, size.width - 24, size.height - 24),
        const Radius.circular(3),
      ),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = const Color(0xFFF59E0B).withValues(alpha: 0.75),
    );

    final cx = size.width * 0.55;
    final cy = size.height * 0.45;
    final diamond = Path()
      ..moveTo(cx, cy - 7)
      ..lineTo(cx + 6, cy)
      ..lineTo(cx, cy + 7)
      ..lineTo(cx - 6, cy)
      ..close();
    canvas.drawPath(diamond, Paint()..color = const Color(0xFFF59E0B));
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}


