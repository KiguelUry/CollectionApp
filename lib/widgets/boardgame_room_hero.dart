import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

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

  String get playersLabel {
    if (minPlayers == null && maxPlayers == null) return '—';
    if (minPlayers == maxPlayers || maxPlayers == null) {
      return '${minPlayers ?? maxPlayers} j';
    }
    return '$minPlayers–$maxPlayers j';
  }

  String get durationLabel => playingTime != null ? '$playingTime min' : '—';
}

enum BoardgameRoomCamera { room, tableZoom, shelfZoom }

enum ShelfWoodTheme { rustic, lightOak, darkWalnut, anthracite }

enum ShelfDisplayMode { mixed, spines, covers }

enum TableCardStyle { realCovers, minimalist }

enum ChipFilterType { favorites, unplayed, express, twoPlayers, topRated }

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
    required this.label,
    required this.kind,
    required this.color,
    required this.targetOffset,
    required this.rotation,
  }) : currentOffset = targetOffset;

  final String label;
  final _PieceKind kind;
  final Color color;
  final Offset targetOffset;
  Offset currentOffset;
  final double rotation;
}

enum _PieceKind { card, coin, shield, hex, meeple, gem }

class _ShelfCubby {
  _ShelfCubby({required this.itemIds, this.displayAsCover = false});
  final List<String> itemIds;
  bool displayAsCover;
}

/// Scène interactive complète "Ludothèque Paloma" (100 % Flutter natif).
class BoardgameRoomHero extends StatefulWidget {
  const BoardgameRoomHero({
    super.key,
    required this.items,
    required this.totalGamesCount,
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

  BoardgameRoomCamera _camera = BoardgameRoomCamera.room;
  ShelfWoodTheme _woodTheme = ShelfWoodTheme.rustic;
  ShelfDisplayMode _shelfDisplayMode = ShelfDisplayMode.mixed;
  TableCardStyle _tableCardStyle = TableCardStyle.realCovers;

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

  int? _hoveredCardIndex;
  Offset _hoverLocalNorm = Offset.zero;
  String? _selectedGameId;
  bool _isBoxOpen = false;
  List<_BoxPiece> _activePieces = [];
  bool _isSuctioning = false;

  int _diceFace = 5;
  bool _isRollingDice = false;
  int _activeChipIndex = 0;
  List<PokerChipSlot> _chips = const [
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

    _physicsTicker = createTicker(_onPhysicsTick)..start();
  }

  @override
  void didUpdateWidget(covariant BoardgameRoomHero oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.items.length != widget.items.length) {
      _initLayout();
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
    super.dispose();
  }

  void _initLayout() {
    final all = widget.items;
    final favs = all.where((e) => e.isFavorite).toList();
    final tableSource = favs.length >= 4 ? favs : all;
    _tableGameIds = tableSource.take(6).map((e) => e.id).toList();

    _cubbies = List.generate(21, (_) => _ShelfCubby(itemIds: []));
    final remaining = all.toList();
    int cursor = 0;

    for (int c = 3; c <= 7 && cursor < remaining.length; c++) {
      _cubbies[c] = _ShelfCubby(
        itemIds: [remaining[cursor].id],
        displayAsCover: true,
      );
      cursor++;
    }
    for (int c = 0; c < _cubbies.length && cursor < remaining.length; c++) {
      if (_cubbies[c].itemIds.isNotEmpty) continue;
      final group = <String>[];
      while (group.length < 4 && cursor < remaining.length) {
        group.add(remaining[cursor].id);
        cursor++;
      }
      _cubbies[c] = _ShelfCubby(itemIds: group, displayAsCover: false);
    }
  }

  void _onPhysicsTick(Duration elapsed) {
    final dt = _lastTick == Duration.zero
        ? 0.016
        : ((elapsed - _lastTick).inMicroseconds / 1e6).clamp(0.001, 0.033);
    _lastTick = elapsed;

    bool needsRepaint = false;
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

    if (needsRepaint && mounted) {
      setState(() {});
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
    if (list.isEmpty) list = all;
    return list;
  }

  Future<void> _onTapPokerChip(int index) async {
    if (_isBoxOpen) await _closeBoxWithSuction();
    HapticFeedback.lightImpact();
    setState(() {
      _activeChipIndex = index;
      _selectedGameId = null;
    });

    final chip = _chips[index];
    final pool = _filteredGamesForChip(chip.filter).toList()..shuffle();
    await _shuffleCtrl.forward(from: 0.0);
    if (!mounted) return;
    setState(() {
      _tableGameIds = pool.take(6).map((e) => e.id).toList();
    });
    await _shuffleCtrl.reverse();
    _showToast('Main distribuée · ${chip.label}');
  }

  Future<void> _rollDice3D() async {
    if (_isRollingDice || widget.items.isEmpty) return;
    if (_isBoxOpen) await _closeBoxWithSuction();
    HapticFeedback.mediumImpact();
    setState(() => _isRollingDice = true);

    final rng = math.Random();
    _diceCtrl.forward(from: 0.0);
    for (int i = 0; i < 6; i++) {
      await Future.delayed(const Duration(milliseconds: 95));
      if (!mounted) return;
      setState(() => _diceFace = rng.nextInt(6) + 1);
    }

    final pool = _tableGameIds
        .map((id) => _byId[id])
        .whereType<BoardgameTableItem>()
        .toList();
    final pickSource = pool.isNotEmpty ? pool : widget.items;
    final winner = pickSource[rng.nextInt(pickSource.length)];

    if (!mounted) return;
    setState(() {
      _isRollingDice = false;
      _camera = BoardgameRoomCamera.tableZoom;
      if (!_tableGameIds.contains(winner.id)) {
        _tableGameIds = [winner.id, ..._tableGameIds.take(5)];
      }
      _selectedGameId = winner.id;
    });
    _showToast('🎲 Tirage au sort : ${winner.title}');
  }

  void _openSelectedBox(BoardgameTableItem item) {
    HapticFeedback.mediumImpact();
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
    final lower = item.title.toLowerCase();
    final baseOffsets = const [
      Offset(-195, -88),
      Offset(195, -92),
      Offset(-215, 22),
      Offset(215, 16),
      Offset(-135, 108),
      Offset(145, 102),
    ];

    List<({String l, _PieceKind k, Color c})> specs;
    if (lower.contains('7 wonders')) {
      specs = const [
        (l: 'I', k: _PieceKind.card, c: Color(0xFF92400E)),
        (l: 'II', k: _PieceKind.card, c: Color(0xFF2563EB)),
        (l: 'III', k: _PieceKind.card, c: Color(0xFF7C3AED)),
        (l: '+3', k: _PieceKind.shield, c: Color(0xFFDC2626)),
        (l: '3', k: _PieceKind.coin, c: Color(0xFFF59E0B)),
        (l: '1', k: _PieceKind.coin, c: Color(0xFFD97706)),
      ];
    } else if (lower.contains('everdell')) {
      specs = const [
        (l: 'Baie', k: _PieceKind.gem, c: Color(0xFFEC4899)),
        (l: 'Bois', k: _PieceKind.hex, c: Color(0xFF92400E)),
        (l: 'Résine', k: _PieceKind.gem, c: Color(0xFFF59E0B)),
        (l: 'Pierre', k: _PieceKind.hex, c: Color(0xFF64748B)),
        (l: 'Ouvrier', k: _PieceKind.meeple, c: Color(0xFF10B981)),
        (l: '3 VP', k: _PieceKind.coin, c: Color(0xFFEAB308)),
      ];
    } else if (lower.contains('sea salt')) {
      specs = const [
        (l: '⛵', k: _PieceKind.card, c: Color(0xFF0284C7)),
        (l: '🦀', k: _PieceKind.card, c: Color(0xFFEA580C)),
        (l: '🦈', k: _PieceKind.card, c: Color(0xFF1E3A8A)),
        (l: '🧜', k: _PieceKind.card, c: Color(0xFF7C3AED)),
        (l: '🐚', k: _PieceKind.card, c: Color(0xFF0D9488)),
        (l: '+7', k: _PieceKind.coin, c: Color(0xFFF59E0B)),
      ];
    } else if (lower.contains('dune')) {
      specs = const [
        (l: 'Épice', k: _PieceKind.hex, c: Color(0xFFEA580C)),
        (l: 'Solari', k: _PieceKind.coin, c: Color(0xFFEAB308)),
        (l: 'Eau', k: _PieceKind.gem, c: Color(0xFF06B6D4)),
        (l: 'Agent', k: _PieceKind.meeple, c: Color(0xFFDC2626)),
        (l: 'Intrigue', k: _PieceKind.card, c: Color(0xFF6D28D9)),
        (l: '⚔', k: _PieceKind.shield, c: Color(0xFFB91C1C)),
      ];
    } else {
      final accent = _colorForId(item.id);
      final cats = item.categories.join(' ').toLowerCase();
      final isCard = cats.contains('card') || lower.contains('flip');
      specs = [
        (l: isCard ? '7' : '★', k: _PieceKind.card, c: accent),
        (l: 'I', k: _PieceKind.card, c: const Color(0xFF3B82F6)),
        (l: 'Pion', k: _PieceKind.meeple, c: const Color(0xFF10B981)),
        (l: '+3', k: _PieceKind.coin, c: const Color(0xFFF59E0B)),
        (l: 'Tuile', k: _PieceKind.hex, c: const Color(0xFF8B5CF6)),
        (l: '+1', k: _PieceKind.shield, c: const Color(0xFFEF4444)),
      ];
    }

    return List.generate(specs.length, (i) {
      final s = specs[i];
      return _BoxPiece(
        label: s.l,
        kind: s.k,
        color: s.c,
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
    ];
    final hash = id.codeUnits.fold<int>(0, (acc, c) => acc * 31 + c);
    return palette[hash.abs() % palette.length];
  }

  void _moveGameToCubby(String gameId, int targetCubbyIndex) {
    setState(() {
      for (final c in _cubbies) {
        c.itemIds.remove(gameId);
      }
      final target = _cubbies[targetCubbyIndex];
      if (target.displayAsCover && target.itemIds.isNotEmpty) {
        final displaced = target.itemIds.removeAt(0);
        target.itemIds.add(gameId);
        final free = _cubbies.firstWhere(
          (c) => !c.displayAsCover && c.itemIds.length < 4,
          orElse: () => _cubbies.last,
        );
        free.itemIds.add(displaced);
      } else {
        target.itemIds.add(gameId);
        if (target.itemIds.length > 1) target.displayAsCover = false;
      }
    });
    HapticFeedback.selectionClick();
    _showToast('📦 Boîte rangée dans la case #${targetCubbyIndex + 1}');
  }

  void _dropGameOnTable(String gameId) {
    setState(() {
      _tableGameIds.remove(gameId);
      _tableGameIds.insert(0, gameId);
      if (_tableGameIds.length > 6) {
        _tableGameIds = _tableGameIds.take(6).toList();
      }
      _camera = BoardgameRoomCamera.tableZoom;
      _selectedGameId = gameId;
    });
    HapticFeedback.mediumImpact();
    _showToast('🃏 Posé sur la table !');
  }

  void _toggleCubbyDisplay(int cubbyIndex) {
    setState(() {
      final cubby = _cubbies[cubbyIndex];
      if (cubby.displayAsCover) {
        cubby.displayAsCover = false;
      } else if (cubby.itemIds.length == 1) {
        cubby.displayAsCover = true;
      } else {
        final extras = cubby.itemIds.sublist(1);
        cubby.itemIds.removeRange(1, cubby.itemIds.length);
        cubby.displayAsCover = true;
        for (final id in extras) {
          final free = _cubbies.firstWhere(
            (c) => !c.displayAsCover && c.itemIds.length < 4,
            orElse: () => _cubbies.last,
          );
          free.itemIds.add(id);
        }
      }
    });
  }

  void _openRulebookDialog() {
    HapticFeedback.lightImpact();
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
                        'Couvertures',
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
    return Container(
      color: _bgDark,
      width: double.infinity,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1120),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final isDesktop = constraints.maxWidth >= 760;
                // Un peu plus grand pour remplir la scène
                final stageHeight = isDesktop ? 620.0 : 520.0;

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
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
        ),
      ),
    );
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
                } else if (_selectedGameId != null) {
                  setState(() => _selectedGameId = null);
                } else if (_camera != BoardgameRoomCamera.room) {
                  setState(() => _camera = BoardgameRoomCamera.room);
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
          AnimatedPositioned(
            duration: const Duration(milliseconds: 420),
            curve: Curves.easeOutCubic,
            top: _camera == BoardgameRoomCamera.shelfZoom
                ? 24
                : (_camera == BoardgameRoomCamera.tableZoom ? -14 : 26),
            left: isDesktop ? width * 0.04 : 8,
            right: isDesktop ? width * 0.04 : 8,
            height: _camera == BoardgameRoomCamera.shelfZoom
                ? height - 108
                : (isDesktop ? 280 : 220),
            child: AnimatedOpacity(
              duration: const Duration(milliseconds: 350),
              opacity: _camera == BoardgameRoomCamera.tableZoom
                  ? 0.22
                  : (_lampOn ? 0.96 : 0.42),
              child: GestureDetector(
                onTap: () {
                  if (_camera != BoardgameRoomCamera.shelfZoom) {
                    setState(() {
                      _camera = BoardgameRoomCamera.shelfZoom;
                      _selectedGameId = null;
                    });
                  }
                },
                child: _buildUShapedWoodenShelf(isDesktop),
              ),
            ),
          ),
          AnimatedPositioned(
            duration: const Duration(milliseconds: 420),
            curve: Curves.easeOutCubic,
            left: isDesktop ? width * 0.03 : 6,
            right: isDesktop ? width * 0.03 : 6,
            bottom: _camera == BoardgameRoomCamera.shelfZoom ? -260 : 8,
            height: _camera == BoardgameRoomCamera.tableZoom
                ? height * 0.72
                : height * 0.54,
            child: DragTarget<String>(
              onAcceptWithDetails: (details) => _dropGameOnTable(details.data),
              builder: (context, candidates, _) {
                final isHot = candidates.isNotEmpty;
                return GestureDetector(
                  onTap: () {
                    if (_isBoxOpen) {
                      _closeBoxWithSuction();
                    } else if (_selectedGameId != null) {
                      setState(() => _selectedGameId = null);
                    } else if (_camera == BoardgameRoomCamera.room) {
                      setState(() => _camera = BoardgameRoomCamera.tableZoom);
                    }
                  },
                  child: CustomPaint(
                    painter: _PerspectiveTablePainter(
                      lampOn: _lampOn,
                      glowColor: glowColor,
                      flicker: flicker,
                      wood: _woodColors(_woodTheme),
                      highlightDrop: isHot,
                    ),
                    child: const SizedBox.expand(),
                  ),
                );
              },
            ),
          ),
          if (_camera != BoardgameRoomCamera.shelfZoom)
            Positioned.fill(
              child: Align(
                alignment: _camera == BoardgameRoomCamera.tableZoom
                    ? const Alignment(0, 0.12)
                    : const Alignment(0, 0.42),
                child: _buildInteractiveFan(width, isDesktop),
              ),
            ),
          if (_camera == BoardgameRoomCamera.shelfZoom)
            Positioned(
              left: 24,
              right: 24,
              bottom: 16,
              child: Row(
                children: [
                  Expanded(
                    child: DragTarget<String>(
                      onAcceptWithDetails: (d) => _dropGameOnTable(d.data),
                      builder: (context, cand, _) {
                        final active = cand.isNotEmpty;
                        return AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          height: 54,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: active
                                ? _amber.withValues(alpha: 0.25)
                                : const Color(0xFF1D1D24)
                                    .withValues(alpha: 0.92),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: active
                                  ? _amber
                                  : Colors.white.withValues(alpha: 0.14),
                              width: active ? 2 : 1,
                            ),
                          ),
                          child: Text(
                            active
                                ? 'Lâcher pour poser sur la table !'
                                : 'Glisse une boîte ici pour la poser sur la table · Clic court = options',
                            style: TextStyle(
                              color:
                                  active ? _amber : const Color(0xFFD4D4D8),
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  FilledButton.icon(
                    onPressed: () =>
                        setState(() => _camera = BoardgameRoomCamera.room),
                    style: FilledButton.styleFrom(
                      backgroundColor: _amber,
                      foregroundColor: Colors.black,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 16,
                      ),
                    ),
                    icon: const Icon(Icons.zoom_out_map, size: 18),
                    label: const Text(
                      'Vue salle',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
            ),
          if (_isBoxOpen && selectedItem != null)
            Positioned.fill(
              child: _buildOpenBoxOverlay(selectedItem, width, height),
            ),
          if (_camera != BoardgameRoomCamera.shelfZoom && !_isBoxOpen) ...[
            Positioned(
              left: isDesktop ? 34 : 14,
              bottom: isDesktop ? 26 : 16,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  _buildDice3D(),
                  const SizedBox(width: 14),
                  _buildRulebookButton(),
                ],
              ),
            ),
            Positioned(
              right: isDesktop ? 34 : 14,
              bottom: isDesktop ? 26 : 16,
              child: _buildPokerChipsStack(),
            ),
          ],
          if (selectedItem != null && !_isBoxOpen)
            Positioned(
              bottom: 18,
              left: 0,
              right: 0,
              child: Center(
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  decoration: BoxDecoration(
                    color: const Color(0xFF18181E).withValues(alpha: 0.94),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.14),
                    ),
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
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 12.5,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      OutlinedButton(
                        onPressed: () => widget.onOpenGame(selectedItem),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: const Color(0xFFF4F4F5),
                          side: BorderSide(
                            color: Colors.white.withValues(alpha: 0.2),
                          ),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                        ),
                        child: const Text(
                          'Voir la fiche',
                          style: TextStyle(fontSize: 12.5),
                        ),
                      ),
                      const SizedBox(width: 4),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        onPressed: () => setState(() => _selectedGameId = null),
                        icon: const Icon(
                          Icons.close,
                          color: Color(0xFFA1A1AA),
                          size: 18,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          Positioned(
            top: 14,
            left: 16,
            child: Row(
              children: [
                _cameraPill(
                  icon: Icons.shelves,
                  label: _camera == BoardgameRoomCamera.shelfZoom
                      ? 'Armoires'
                      : 'Explorer les armoires',
                  active: _camera == BoardgameRoomCamera.shelfZoom,
                  onTap: () => setState(() {
                    _isBoxOpen = false;
                    _selectedGameId = null;
                    _camera = _camera == BoardgameRoomCamera.shelfZoom
                        ? BoardgameRoomCamera.room
                        : BoardgameRoomCamera.shelfZoom;
                  }),
                ),
                const SizedBox(width: 8),
                _cameraPill(
                  icon: Icons.table_restaurant_rounded,
                  label: 'Table',
                  active: _camera == BoardgameRoomCamera.tableZoom,
                  onTap: () => setState(() {
                    _camera = _camera == BoardgameRoomCamera.tableZoom
                        ? BoardgameRoomCamera.room
                        : BoardgameRoomCamera.tableZoom;
                  }),
                ),
              ],
            ),
          ),
          Positioned(
            top: 0,
            right: isDesktop ? 26 : 10,
            width: 110,
            height: 210,
            child: _buildLampCord(),
          ),
          if (_toastMessage != null)
            Positioned(
              top: 16,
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
    final isZoomed = _camera == BoardgameRoomCamera.shelfZoom;

    Widget buildSection(List<int> indices, int cols, double skewY) {
      return Transform(
        alignment: Alignment.center,
        transform: Matrix4.identity()
          ..setEntry(3, 2, 0.0012)
          ..rotateY(skewY),
        child: Container(
          padding: EdgeInsets.all(isZoomed ? 7 : 5),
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
          child: GridView.builder(
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: cols,
              crossAxisSpacing: isZoomed ? 6 : 4,
              mainAxisSpacing: isZoomed ? 6 : 4,
              childAspectRatio: isZoomed ? 1.15 : 1.05,
            ),
            itemCount: indices.length,
            itemBuilder: (ctx, idx) =>
                _buildShelfCubby(indices[idx], wood, isZoomed),
          ),
        ),
      );
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(flex: 2, child: buildSection([0, 1, 2], 1, 0.24)),
        SizedBox(width: isZoomed ? 10 : 6),
        Expanded(
          flex: 9,
          child: buildSection(List.generate(15, (i) => i + 3), 5, 0.0),
        ),
        SizedBox(width: isZoomed ? 10 : 6),
        Expanded(flex: 2, child: buildSection([18, 19, 20], 1, -0.24)),
      ],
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
              color: isHot ? _amber : Colors.black.withValues(alpha: 0.55),
              width: isHot ? 1.8 : 1,
            ),
          ),
          child: items.isEmpty
              ? const SizedBox.expand()
              : showAsCover
                  ? _buildShelfBoxWidget(
                      items.first,
                      cubbyIndex,
                      asCover: true,
                      isZoomed: isZoomed,
                    )
                  : Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: items
                          .take(4)
                          .map(
                            (it) => Expanded(
                              child: Padding(
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 1),
                                child: _buildShelfBoxWidget(
                                  it,
                                  cubbyIndex,
                                  asCover: false,
                                  isZoomed: isZoomed,
                                ),
                              ),
                            ),
                          )
                          .toList(),
                    ),
        );
      },
    );
  }

  Widget _buildShelfBoxWidget(
    BoardgameTableItem item,
    int cubbyIndex, {
    required bool asCover,
    required bool isZoomed,
  }) {
    final color = _colorForId(item.id);

    Widget visual = asCover
        ? ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (item.imageUrl != null && item.imageUrl!.isNotEmpty)
                  Image.network(
                    item.imageUrl!,
                    fit: BoxFit.cover,
                    errorBuilder: (context, error, stackTrace) => Container(color: color),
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
        : Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(3),
              gradient: LinearGradient(
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
                colors: [
                  color.withValues(alpha: 0.82),
                  color,
                  color.withValues(alpha: 0.65),
                ],
              ),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.16),
                width: 0.5,
              ),
            ),
            alignment: Alignment.center,
            child: isZoomed
                ? RotatedBox(
                    quarterTurns: 1,
                    child: Text(
                      item.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 8.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.3,
                      ),
                    ),
                  )
                : null,
          );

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
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: () {
                    Navigator.pop(ctx);
                    _toggleCubbyDisplay(cubbyIndex);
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

    final isZoomed = _camera == BoardgameRoomCamera.tableZoom;
    final cardW =
        isDesktop ? (isZoomed ? 148.0 : 128.0) : (isZoomed ? 110.0 : 94.0);
    final cardH = cardW * 1.38;
    final spread =
        isDesktop ? (isZoomed ? 74.0 : 60.0) : (isZoomed ? 50.0 : 40.0);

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
                          child: _buildTableCardFace(item, isHovered: true),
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
                              _camera = BoardgameRoomCamera.tableZoom;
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
                          child: SizedBox(
                            width: cardW,
                            height: cardH,
                            child: _buildTableCardFace(
                              item,
                              isHovered: isHovered || isSelected,
                              glintOffset:
                                  isHovered ? _hoverLocalNorm : Offset.zero,
                            ),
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

  Widget _buildTableCardFace(
    BoardgameTableItem item, {
    bool isHovered = false,
    Offset glintOffset = Offset.zero,
  }) {
    final baseColor = _colorForId(item.id);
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
              Image.network(
                item.imageUrl!,
                fit: BoxFit.cover,
                errorBuilder: (context, error, stackTrace) =>
                    _minimalistCoverArt(item, baseColor),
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
    final isCard = p.kind == _PieceKind.card;
    final isCoin = p.kind == _PieceKind.coin || p.kind == _PieceKind.gem;
    return Container(
      width: isCard ? 54 : 52,
      height: isCard ? 74 : 52,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: p.color,
        shape: isCoin ? BoxShape.circle : BoxShape.rectangle,
        borderRadius: isCoin ? null : BorderRadius.circular(isCard ? 8 : 12),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.72),
          width: 1.8,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.55),
            blurRadius: 12,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Text(
        p.label,
        textAlign: TextAlign.center,
        style: const TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w800,
          fontSize: 12,
        ),
      ),
    );
  }

  Widget _buildLampCord() {
    const anchorX = 55.0;
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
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
        final dx = details.localPosition.dx - anchorX;
        final dy = details.localPosition.dy.clamp(30.0, 175.0);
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
        child: CustomPaint(
          painter: _LampCordPainter(
            anchorX: anchorX,
            angle: _cordAngle,
            length: _cordLength,
            lampOn: _lampOn,
            candleMode: _tavernCandleMode,
          ),
          child: const SizedBox.expand(),
        ),
      ),
    );
  }

  Widget _buildDice3D() {
    return GestureDetector(
      onTap: _rollDice3D,
      onLongPressStart: (_) => _diceHoldCtrl.forward(from: 0.0),
      onLongPressEnd: (_) {
        if (_diceHoldCtrl.status != AnimationStatus.completed) {
          _diceHoldCtrl.reset();
        }
      },
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AnimatedBuilder(
              animation: Listenable.merge([_diceCtrl, _diceHoldCtrl]),
              builder: (context, _) {
                final t = _diceCtrl.value;
                final angle = t * math.pi * 4;
                final bounce = math.sin(t * math.pi) * -22;
                return Stack(
                  alignment: Alignment.center,
                  children: [
                    if (_diceHoldCtrl.value > 0)
                      SizedBox(
                        width: 72,
                        height: 72,
                        child: CircularProgressIndicator(
                          value: _diceHoldCtrl.value,
                          strokeWidth: 3.5,
                          color: _amber,
                          backgroundColor: Colors.white.withValues(alpha: 0.12),
                        ),
                      ),
                    Transform.translate(
                      offset: Offset(0, bounce),
                      child: Transform(
                        alignment: Alignment.center,
                        transform: Matrix4.identity()
                          ..setEntry(3, 2, 0.002)
                          ..rotateX(angle * 0.7)
                          ..rotateY(angle),
                        child: CustomPaint(
                          size: const Size(60, 60),
                          painter: _Dice3DPainter(face: _diceFace),
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
            const SizedBox(height: 6),
            const Text(
              'Tirage 3D',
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
          width: 112,
          height: 68,
          child: Stack(
            alignment: Alignment.center,
            children: List.generate(_chips.length, (i) {
              final chip = _chips[i];
              final isActive = i == _activeChipIndex;
              return Positioned(
                left: i * 24.0,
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
        subtitle: '${widget.totalGamesCount} boîtes',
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
                '${widget.totalGamesCount}',
                'Jeux',
                const Color(0xFFF4F4F5),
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

/// Table de jeu 3D en vraie perspective trapézoïdale (rebord bois + tapis feutrine).
class _PerspectiveTablePainter extends CustomPainter {
  const _PerspectiveTablePainter({
    required this.lampOn,
    required this.glowColor,
    required this.flicker,
    required this.wood,
    required this.highlightDrop,
  });

  final bool lampOn;
  final Color glowColor;
  final double flicker;
  final _WoodPalette wood;
  final bool highlightDrop;

  @override
  void paint(Canvas canvas, Size size) {
    final topInset = size.width * 0.11;
    final outer = Path()
      ..moveTo(topInset, 14)
      ..lineTo(size.width - topInset, 14)
      ..lineTo(size.width - 6, size.height - 14)
      ..lineTo(6, size.height - 14)
      ..close();

    canvas.drawPath(
      outer.shift(const Offset(0, 12)),
      Paint()
        ..color = Colors.black.withValues(alpha: 0.65)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 18),
    );

    final frontEdge = Path()
      ..moveTo(6, size.height - 14)
      ..lineTo(size.width - 6, size.height - 14)
      ..lineTo(size.width - 14, size.height)
      ..lineTo(14, size.height)
      ..close();
    canvas.drawPath(frontEdge, Paint()..color = wood.frameDark);

    canvas.drawPath(
      outer,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [wood.frameLight, wood.frameDark],
        ).createShader(Offset.zero & size),
    );

    final felt = Path()
      ..moveTo(topInset + 18, 28)
      ..lineTo(size.width - topInset - 18, 28)
      ..lineTo(size.width - 26, size.height - 28)
      ..lineTo(26, size.height - 28)
      ..close();

    canvas.drawPath(
      felt,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(0, -0.2),
          radius: 0.9,
          colors: [
            lampOn ? const Color(0xFF1C2D27) : const Color(0xFF141C19),
            const Color(0xFF101715),
          ],
        ).createShader(Offset.zero & size),
    );

    if (lampOn) {
      canvas.drawPath(
        felt,
        Paint()
          ..shader = RadialGradient(
            center: const Alignment(0, -0.15),
            radius: 0.72,
            colors: [
              glowColor.withValues(alpha: 0.14 * flicker),
              Colors.transparent,
            ],
          ).createShader(Offset.zero & size),
      );
    }

    canvas.drawPath(
      felt,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = highlightDrop ? 2.5 : 1.1
        ..color = highlightDrop
            ? const Color(0xFFF59E0B)
            : Colors.white.withValues(alpha: 0.10),
    );
  }

  @override
  bool shouldRepaint(covariant _PerspectiveTablePainter old) =>
      old.lampOn != lampOn ||
      old.flicker != flicker ||
      old.wood != wood ||
      old.highlightDrop != highlightDrop;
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

/// Dé noir & or avec vrais points lumineux.
class _Dice3DPainter extends CustomPainter {
  const _Dice3DPainter({required this.face});
  final int face;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = RRect.fromRectAndRadius(
      Rect.fromLTWH(2, 2, size.width - 4, size.height - 4),
      const Radius.circular(13),
    );

    canvas.drawRRect(
      rect.shift(const Offset(0, 5)),
      Paint()
        ..color = Colors.black.withValues(alpha: 0.55)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
    );

    canvas.drawRRect(
      rect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF272730), Color(0xFF141419)],
        ).createShader(rect.outerRect),
    );

    canvas.drawRRect(
      rect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..color = const Color(0xFFF59E0B).withValues(alpha: 0.55),
    );

    const pipPositions = <int, List<Offset>>{
      1: [Offset(0.5, 0.5)],
      2: [Offset(0.28, 0.28), Offset(0.72, 0.72)],
      3: [Offset(0.28, 0.28), Offset(0.5, 0.5), Offset(0.72, 0.72)],
      4: [
        Offset(0.28, 0.28),
        Offset(0.72, 0.28),
        Offset(0.28, 0.72),
        Offset(0.72, 0.72),
      ],
      5: [
        Offset(0.28, 0.28),
        Offset(0.72, 0.28),
        Offset(0.5, 0.5),
        Offset(0.28, 0.72),
        Offset(0.72, 0.72),
      ],
      6: [
        Offset(0.28, 0.25),
        Offset(0.72, 0.25),
        Offset(0.28, 0.5),
        Offset(0.72, 0.5),
        Offset(0.28, 0.75),
        Offset(0.72, 0.75),
      ],
    };

    for (final p in pipPositions[face] ?? pipPositions[5]!) {
      final c = Offset(p.dx * size.width, p.dy * size.height);
      canvas.drawCircle(
        c,
        6,
        Paint()
          ..color = const Color(0xFFF59E0B).withValues(alpha: 0.35)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
      );
      canvas.drawCircle(c, 4.2, Paint()..color = const Color(0xFFFBBF24));
    }
  }

  @override
  bool shouldRepaint(covariant _Dice3DPainter old) => old.face != face;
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


