import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:url_launcher/url_launcher.dart';

import '../models/boardgame_shelf_config.dart';
import '../config/support_links.dart';
import '../services/boardgame_shelf_sync_service.dart';
import '../services/image_edge_color_cache.dart';
import '../utils/cover_image_url.dart';
import 'bgg_network_image.dart';
import 'boardgame_kallax_wood.dart';
import 'boardgame_ledge_plant.dart';
import 'boardgame_room_box_format.dart';
import 'boardgame_room_fx.dart';
import 'boardgame_room_kallax_layout.dart';
import 'boardgame_room_piece_art.dart';
import 'boardgame_room_sound.dart';
import 'boardgame_room_surface.dart';
import 'boardgame_room_table_box3d.dart';
import 'boardgame_room_true_dice.dart';
import 'boardgame_table_hourglass.dart';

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

  String get gamesPlayedLabel =>
      gamesPlayed == 1 ? '1 partie' : '$gamesPlayed parties';
}

enum BoardgameRoomCamera { table, shelf }

enum _GameSheetSource { shelf, table }

enum ShelfWoodTheme { rustic, lightOak, darkWalnut, anthracite }

enum ShelfDisplayMode { mixed, spines, covers }

enum TableCardStyle { realCovers, minimalist }

/// `neat` = Rangé (grille). `fan` = Éventail. (Table libre retirée.)
enum TableLayoutMode { fan, neat }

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
    this.initialCamera = BoardgameRoomCamera.shelf,
    this.collectionFetchSucceeded = false,
  });

  final List<BoardgameTableItem> items;
  /// True uniquement après un fetch collection réussi (pas loading / erreur).
  final bool collectionFetchSucceeded;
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
  final BoardgameRoomCamera initialCamera;

  @override
  State<BoardgameRoomHero> createState() => _BoardgameRoomHeroState();
}

class _BoardgameRoomHeroState extends State<BoardgameRoomHero>
    with TickerProviderStateMixin, WidgetsBindingObserver {
  static const Color _bgDark = Color(0xFF121214);
  static const Color _cardDark = Color(0xFF1A1A1F);
  static const Color _amber = Color(0xFFF59E0B);

  late BoardgameRoomCamera _camera = widget.initialCamera;
  ShelfWoodTheme _woodTheme = ShelfWoodTheme.rustic;
  final ShelfDisplayMode _shelfDisplayMode = ShelfDisplayMode.covers;
  final TableCardStyle _tableCardStyle =
      TableCardStyle.realCovers; // fixed: vraies jaquettes
  TableLayoutMode _tableMode = TableLayoutMode.neat; // Rangé par défaut
  TableSurfaceTheme _tableSurface = TableSurfaceTheme.greenFelt;
  RoomDecorSettings _decor = RoomDecorSettings();
  double _mugPuff = 0;
  bool _mugEmpty = false;
  late final AnimationController _mugSteamCtrl;
  late final AnimationController _mugLiftCtrl;
  String? _diceWinnerHaloId;
  static const _maxTableBoxes = 12;
  final BoardgameRoomSound _sound = BoardgameRoomSound.instance;
  bool _soundEnabled = true;

  final BoardgameRoomFx _fx = BoardgameRoomFx();
  final List<DateTime> _pullHistory = [];
  bool _triggeredOnCurrentDrag = false;
  late final Ticker _physicsTicker;
  Duration _lastTick = Duration.zero;
  int _shelfPage = 1; // Centre
  late final PageController _shelfPageCtrl =
      PageController(initialPage: 1);
  final GlobalKey _stageKey = GlobalKey();
  DateTime? _shelfEdgeFlipAt;
  int _shelfEdgeHint = 0; // -1 gauche, 1 droite, 0 aucun
  String? _relocateGameId;
  bool _relocatePickCubby = false;
  /// Mobile : armoire fermée par défaut (portes). PC : toujours ouverte.
  bool _shelfDoorsOpen = false;
  late final AnimationController _doorsCtrl;
  StreamSubscription<BoardgameShelfConfig>? _shelfRemoteSub;
  DateTime _appliedShelfAt = DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
  bool _shelfHydrated = false;

  late List<_ShelfCubby> _cubbies;
  late List<String> _tableGameIds;
  String? _draggingGameId;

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
  /// Mobile : 1 extraction à la fois ; desktop : 2.
  int get _maxColorWorkers {
    final w = WidgetsBinding.instance.platformDispatcher.views.isEmpty
        ? 800.0
        : WidgetsBinding.instance.platformDispatcher.views.first.physicalSize.width /
            WidgetsBinding.instance.platformDispatcher.views.first.devicePixelRatio;
    return w < 640 ? 1 : 2;
  }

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
  String? _toastActionLabel;
  VoidCallback? _toastAction;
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
    _mugSteamCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2800),
    )..repeat(); // Rebuild only — steamTime uses lastElapsedDuration (seamless).
    _mugLiftCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 320),
    );
    _doorsCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 320),
    );

    _physicsTicker = createTicker(_onPhysicsTick);
    // Idle by default — start only on cord interaction / tavern mode.
    WidgetsBinding.instance.addObserver(this);
    BoardgameShelfSyncService.instance.startRealtime();
    _shelfRemoteSub =
        BoardgameShelfSyncService.instance.remoteUpdates.listen(_onRemoteShelf);
    _bootstrapRoomPrefs();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.detached ||
        state == AppLifecycleState.hidden) {
      unawaited(BoardgameShelfSyncService.instance.flushPending());
    }
  }

  void _onRemoteShelf(BoardgameShelfConfig remote) {
    if (!mounted) return;
    if (!remote.updatedAt.isAfter(_appliedShelfAt)) return;
    _applyShelfConfig(remote, persistLocalDecor: true);
  }

  void _applyShelfConfig(
    BoardgameShelfConfig cfg, {
    bool persistLocalDecor = false,
  }) {
    _appliedShelfAt = cfg.updatedAt;
    // Remplir les niches seulement si l'armoire est encore totalement vide.
    final toApply = cfg.isCompletelyEmpty
        ? cfg.fillEmptySlots(widget.items.map((e) => e.id))
        : cfg;
    final remoteDecor = RoomDecorSettings.fromJson(toApply.decor);
    setState(() {
      _applyWoodThemeName(toApply.woodTheme);
      _decor = remoteDecor;
      _applySavedCubbyIds(toApply.cubbyItemIds);
      final known = widget.items.map((e) => e.id).toSet();
      final table = [
        for (final id in toApply.tableGameIds)
          if (known.contains(id)) id,
      ];
      if (table.isNotEmpty || toApply.tableGameIds.isEmpty) {
        _tableGameIds = table;
        _manualTableIds = List<String>.from(table);
      }
    });
    if (persistLocalDecor) unawaited(remoteDecor.save());
  }

  Future<void> _bootstrapRoomPrefs() async {
    await _loadColorCache();
    await ImageEdgeColorCache.instance.ensurePrefsLoaded();
    await BoxFormatStore.load();
    await _sound.load();
    await _loadTableMode();
    // Prefs locaux d'abord (affichage instantané), puis merge LWW cloud.
    var shelfCfg = await BoardgameShelfConfig.load();
    final surface = await TableSurfaceTheme.load();
    final decor = await RoomDecorSettings.load();
    if (!mounted) return;
    setState(() {
      _kallax = KallaxLayoutConfig.fixed32()..clamp();
      _applyWoodThemeName(shelfCfg.woodTheme);
      _tableSurface = surface;
      _decor = decor;
      _soundEnabled = _sound.enabled;
    });
    // Appliquer la config sauvée (y compris niches vides) — jamais de re-remplissage
    // sauf armoire totalement vide (1ʳᵉ visite).
    final toSeed = shelfCfg.isCompletelyEmpty
        ? shelfCfg.fillEmptySlots(widget.items.map((e) => e.id))
        : shelfCfg;
    if (toSeed.tableGameIds.isNotEmpty) {
      _tableGameIds = List<String>.from(toSeed.tableGameIds);
      _manualTableIds = List<String>.from(toSeed.tableGameIds);
    } else {
      _initLayout(preserveTable: false, fillEmptyCubbies: false);
    }
    _applyShelfConfig(toSeed);
    if (shelfCfg.isCompletelyEmpty && !toSeed.isCompletelyEmpty) {
      unawaited(_persistShelfConfig());
    }
    // Toujours recharger le cloud : LWW sur updatedAt uniquement.
    final merged = await BoardgameShelfSyncService.instance.loadMerged();
    if (!mounted) return;
    if (merged.isNewerThan(toSeed) ||
        !listEquals(merged.cubbyItemIds, toSeed.cubbyItemIds) ||
        !listEquals(merged.tableGameIds, toSeed.tableGameIds) ||
        merged.woodTheme != toSeed.woodTheme ||
        !mapEquals(merged.decor, toSeed.decor)) {
      _applyShelfConfig(merged, persistLocalDecor: true);
    }
    if (widget.collectionFetchSucceeded) {
      unawaited(_maybePurgeGhosts());
    }
    // Différer l'extraction couleurs après transitions / premier frame.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      Future<void>.delayed(const Duration(milliseconds: 450), () {
        if (!mounted) return;
        // Edge tint pour BoxFit.contain (table + armoire).
        for (final item in widget.items) {
          final url = item.imageUrl;
          if (url == null || url.isEmpty) continue;
          ImageEdgeColorCache.instance.resolve(url);
        }
      });
    });
  }

  BoxFormat _formatOf(BoardgameTableItem item) => BoxFormatStore.resolve(
        id: item.id,
        title: item.title,
        isExpansion: item.isExpansion,
        playingTime: item.playingTime,
      );

  Future<void> _toggleSound() async {
    await _sound.ensureStarted();
    setState(() {
      _soundEnabled = !_soundEnabled;
      _sound.enabled = _soundEnabled;
    });
    if (_soundEnabled) await _sound.playClick();
  }

  Future<void> _loadTableMode() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final mode = prefs.getString('bg_table_mode_v1');
      // Legacy `free` (Table libre) maps to neat (Rangé).
      if (mode == 'fan') {
        _tableMode = TableLayoutMode.fan;
      } else {
        _tableMode = TableLayoutMode.neat;
      }
    } catch (_) {}
  }

  Future<void> _saveTableMode() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        'bg_table_mode_v1',
        _tableMode == TableLayoutMode.neat ? 'neat' : 'fan',
      );
    } catch (_) {}
  }

  void _applyWoodThemeName(String name) {
    for (final t in ShelfWoodTheme.values) {
      if (t.name == name) {
        _woodTheme = t;
        return;
      }
    }
  }

  void _applySavedCubbyIds(List<String?> ids) {
    // Toujours appliquer les nulls (cases volontairement vides).
    final table = _tableGameIds.toSet();
    final len = _cubbies.length;
    for (var i = 0; i < len; i++) {
      final id = i < ids.length ? ids[i] : null;
      if (id == null || id.isEmpty || table.contains(id)) {
        _cubbies[i] = _ShelfCubby(itemIds: []);
        continue;
      }
      // Conserve l'id même si items pas encore chargés (purge plus tard).
      _cubbies[i] = _ShelfCubby(itemIds: [id], displayAsCover: true);
    }
    // Deduplicate: a game may only occupy one cubby.
    final seen = <String>{};
    for (var i = 0; i < _cubbies.length; i++) {
      final idsC = _cubbies[i].itemIds;
      if (idsC.isEmpty) continue;
      final id = idsC.first;
      if (!seen.add(id)) {
        _cubbies[i] = _ShelfCubby(itemIds: []);
      }
    }
    _shelfHydrated = true;
  }

  Future<void> _maybePurgeGhosts() async {
    if (!widget.collectionFetchSucceeded) return;
    final valid = widget.items.map((e) => e.id).toSet();
    final before = await BoardgameShelfConfig.load();
    final cleaned = await BoardgameShelfSyncService.instance.purgeGhostIds(
      validBoardgameIds: valid,
      collectionFetchSucceeded: true,
    );
    if (!mounted || cleaned == null) return;
    if (identical(cleaned, before)) return;
    _applyShelfConfig(cleaned);
  }

  @override
  void didUpdateWidget(covariant BoardgameRoomHero oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_shelfHydrated) return;
    final itemsChanged = oldWidget.items.length != widget.items.length ||
        !listEquals(
          oldWidget.items.map((e) => e.id).toList(),
          widget.items.map((e) => e.id).toList(),
        );
    if (itemsChanged ||
        (!oldWidget.collectionFetchSucceeded &&
            widget.collectionFetchSucceeded)) {
      // Ne jamais re-remplir les niches vides : juste sync table + purge.
      setState(() {
        final ids = widget.items.map((e) => e.id).toSet();
        _tableGameIds = _tableGameIds.where(ids.contains).toList();
        _manualTableIds = _manualTableIds.where(ids.contains).toList();
      });
      // 1ʳᵉ visite : config encore totalement vide + items maintenant dispo.
      if (widget.collectionFetchSucceeded &&
          widget.items.isNotEmpty &&
          _cubbies.every((c) => c.itemIds.isEmpty) &&
          _tableGameIds.isEmpty) {
        final seeded = BoardgameShelfConfig()
            .fillEmptySlots(widget.items.map((e) => e.id));
        if (!seeded.isCompletelyEmpty) {
          _tableGameIds =
              widget.items.take(_maxTableBoxes).map((e) => e.id).toList();
          _manualTableIds = List<String>.from(_tableGameIds);
          _applyShelfConfig(seeded);
          unawaited(_persistShelfConfig());
        }
      }
      unawaited(_maybePurgeGhosts());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_shelfRemoteSub?.cancel());
    _shelfRemoteSub = null;
    unawaited(BoardgameShelfSyncService.instance.dispose());
    _physicsTicker.dispose();
    _fx.dispose();
    _shelfPageCtrl.dispose();
    _shuffleCtrl.dispose();
    _diceCtrl.dispose();
    _diceHoldCtrl.dispose();
    _boxOpenCtrl.dispose();
    _suctionCtrl.dispose();
    _mugSteamCtrl.dispose();
    _mugLiftCtrl.dispose();
    _doorsCtrl.dispose();
    super.dispose();
  }

  void _openShelfDoors() {
    if (_shelfDoorsOpen && _doorsCtrl.value >= 1) return;
    HapticFeedback.selectionClick();
    _sound.playClick();
    setState(() => _shelfDoorsOpen = true);
    _doorsCtrl.forward(from: _doorsCtrl.value);
  }

  void _closeShelfDoors() {
    if (!_shelfDoorsOpen && _doorsCtrl.value <= 0) return;
    HapticFeedback.selectionClick();
    _sound.playClick();
    _doorsCtrl.reverse().whenComplete(() {
      if (!mounted) return;
      setState(() => _shelfDoorsOpen = false);
    });
  }

  KallaxWoodColors _kallaxWood() {
    final p = _woodColors(_woodTheme);
    return KallaxWoodColors.fromRgb(
      frameLight: p.frameLight,
      frameDark: p.frameDark,
      back: p.back,
    );
  }

  void _onMugTap() {
    if (!_decor.warmMug) return;
    HapticFeedback.selectionClick();
    if (_mugEmpty) {
      setState(() => _mugEmpty = false);
      _showToast('☕ Café servi');
      return;
    }
    setState(() => _mugPuff = 1.0);
    _mugLiftCtrl.forward(from: 0).then((_) {
      if (!mounted) return;
      _mugLiftCtrl.reverse();
    });
    Future.delayed(const Duration(milliseconds: 700), () {
      if (mounted) setState(() => _mugPuff = 0);
    });
    _showDeveloperCoffeeTip();
  }

  void _onMugLongPress() {
    if (!_decor.warmMug || _mugEmpty) return;
    HapticFeedback.mediumImpact();
    setState(() {
      _mugEmpty = true;
      _mugPuff = 0;
    });
    _mugLiftCtrl.forward(from: 0).then((_) {
      if (!mounted) return;
      _mugLiftCtrl.reverse();
    });
    _showToast('Tasse vide');
  }

  Future<void> _showDeveloperCoffeeTip() async {
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1A1A1F),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: _amber.withValues(alpha: 0.35)),
        ),
        title: const Text(
          'Offrir un café au créateur ☕',
          style: TextStyle(
            color: Color(0xFFF4F4F5),
            fontWeight: FontWeight.w700,
            fontSize: 18,
          ),
        ),
        content: const Text(
          'Paloma est développé en indépendant par passion. '
          'Si l’app te plaît, tu peux m’offrir un petit café pour soutenir '
          'les prochaines nouveautés !',
          style: TextStyle(color: Color(0xFFD4D4D8), height: 1.45),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Plus tard'),
          ),
          FilledButton(
            onPressed: () async {
              Navigator.pop(ctx);
              final uri = Uri.tryParse(kSupportCoffeeUrl);
              if (uri == null) return;
              try {
                await launchUrl(uri, mode: LaunchMode.externalApplication);
              } catch (_) {
                if (mounted) {
                  _showToast('Impossible d’ouvrir le lien pour le moment');
                }
              }
            },
            style: FilledButton.styleFrom(
              backgroundColor: _amber,
              foregroundColor: Colors.black,
            ),
            child: const Text(
              'Offrir un café',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }

  void _ensurePhysicsRunning() {
    if (!_physicsTicker.isActive) {
      _lastTick = Duration.zero;
      _physicsTicker.start();
    }
  }

  void _stopPhysicsIfIdle() {
    if (_physicsTicker.isActive && !_fx.needsTicker) {
      _physicsTicker.stop();
      _lastTick = Duration.zero;
    }
  }

  void _initLayout({bool preserveTable = false, bool fillEmptyCubbies = false}) {
    final all = widget.items;
    final prevTable = preserveTable ? List<String>.from(_tableGameIds) : null;
    final favs = all.where((e) => e.isFavorite).toList();
    final tableSource = favs.length >= 4 ? favs : all;
    if (!preserveTable || _tableGameIds.isEmpty) {
      // Table auto seulement avant hydratation shelf (sinon tableGameIds sauvés).
      if (!_shelfHydrated) {
        _tableGameIds =
            tableSource.take(_maxTableBoxes).map((e) => e.id).toList();
        _manualTableIds = List<String>.from(_tableGameIds);
      }
    } else if (prevTable != null) {
      final ids = all.map((e) => e.id).toSet();
      _tableGameIds = prevTable.where(ids.contains).toList();
      _manualTableIds = _manualTableIds.where(ids.contains).toList();
    }

    _kallax.clamp();
    // Si l'armoire est déjà hydratée depuis prefs/cloud : ne touche pas aux niches.
    if (_shelfHydrated && !fillEmptyCubbies) {
      return;
    }

    final placed = <String>{..._tableGameIds};
    final remaining = all.where((e) => !placed.contains(e.id)).toList();

    _cubbies = List.generate(
      _kallax.slotCount,
      (_) => _ShelfCubby(itemIds: []),
    );
    // Remplir uniquement 1ʳᵉ visite (armoire totalement vide) — cases vides OK après.
    if (!fillEmptyCubbies) return;
    var cursor = 0;
    for (var c = 0; c < _cubbies.length && cursor < remaining.length; c++) {
      _cubbies[c] = _ShelfCubby(
        itemIds: [remaining[cursor].id],
        displayAsCover: true,
      );
      cursor++;
    }
  }

  Future<void> _persistShelfConfig() async {
    final ids = <String?>[
      for (var i = 0; i < BoardgameShelfConfig.slotCount; i++)
        i < _cubbies.length && _cubbies[i].itemIds.isNotEmpty
            ? _cubbies[i].itemIds.first
            : null,
    ];
    final previews = <BoardgameShelfCubbyPreview?>[
      for (final id in ids)
        if (id == null)
          null
        else
          () {
            final item = _byId[id];
            if (item == null) return null;
            return BoardgameShelfCubbyPreview(
              id: item.id,
              title: item.title,
              imageUrl: item.imageUrl,
            );
          }(),
    ];
    final tableIds = <String>[
      for (final id in _manualTableIds.isNotEmpty ? _manualTableIds : _tableGameIds)
        if (_byId.containsKey(id)) id,
    ];
    final cfg = BoardgameShelfConfig(
      woodTheme: _woodTheme.name,
      tableTheme: _tableSurface.name,
      decor: _decor.toJson(),
      cubbyItemIds: ids,
      cubbyPreviews: previews,
      tableGameIds: tableIds,
    );
    _appliedShelfAt = DateTime.now().toUtc();
    await BoardgameShelfSyncService.instance.saveLocalAndScheduleRemote(cfg);
  }

  void _onPhysicsTick(Duration elapsed) {
    final dt = _lastTick == Duration.zero
        ? 0.016
        : ((elapsed - _lastTick).inMicroseconds / 1e6).clamp(0.001, 0.033);
    _lastTick = elapsed;

    // Pulse cubby highlight without rebuilding the whole room.
    if (_highlightedCubbyIndex != null) {
      _cubbyPulse = (_cubbyPulse + dt * 3.2) % (math.pi * 2);
    }

    _fx.tick(dt);
    _stopPhysicsIfIdle();
  }

  void _showToast(
    String msg, {
    String? actionLabel,
    VoidCallback? onAction,
  }) {
    final token = ++_toastToken;
    setState(() {
      _toastMessage = msg;
      _toastActionLabel = actionLabel;
      _toastAction = onAction;
    });
    Future.delayed(const Duration(milliseconds: 2200), () {
      if (mounted && _toastToken == token) {
        setState(() {
          _toastMessage = null;
          _toastActionLabel = null;
          _toastAction = null;
        });
      }
    });
  }

  int get _myTableChipIndex {
    final i = _chips.indexWhere((c) => c.filter == ChipFilterType.myTable);
    return i < 0 ? 0 : i;
  }

  void _showManualTable() {
    setState(() {
      _activeChipIndex = _myTableChipIndex;
      _tableGameIds = List<String>.from(_manualTableIds);
      _camera = BoardgameRoomCamera.table;
    });
  }

  void _triggerLampToggle() {
    HapticFeedback.selectionClick();
    _sound.ensureStarted();
    final now = DateTime.now();
    _pullHistory.removeWhere((t) => now.difference(t).inMilliseconds > 1500);
    _pullHistory.add(now);

    final triple = _pullHistory.length >= 3;
    if (triple) _pullHistory.clear();
    _sound.playClick(softCrackle: _fx.tavernCandleMode);
    _fx.toggleLamp(triplePull: triple);
    _ensurePhysicsRunning();
    if (triple) {
      _showToast(
        _fx.tavernCandleMode
            ? '🕯️ Mode Taverne · Bougie activé !'
            : '💡 Retour à l’éclairage standard',
      );
    }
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
    if (!mounted || _activeChipIndex != index) return;
    setState(() {
      _tableGameIds = pool.take(_maxTableBoxes).map((e) => e.id).toList();
      _camera = BoardgameRoomCamera.table;
    });
    await _shuffleCtrl.reverse();
    if (!mounted || _activeChipIndex != index) return;
    _showToast('Main distribuée · ${chip.label}');
  }

  List<(int, String)> get _shelfDicePool => [
        for (var ci = 0; ci < _cubbies.length; ci++)
          for (final id in _cubbies[ci].itemIds) (ci, id),
      ];

  bool _stageIsMobile = false;

  /// Boîtes réellement visibles sur la table (mobile ≤6 → d6).
  List<BoardgameTableItem> get _tableDicePool {
    final all = [
      for (final id in _tableGameIds)
        if (_byId[id] != null) _byId[id]!,
    ];
    final cap = _stageIsMobile ? 6 : _maxTableBoxes;
    return all.take(cap).toList();
  }

  /// Faces du dé = boîtes affichées (jamais un jeu hors écran).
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
        _showToast('Ludothèque vide');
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
    });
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
      _selectedGameId = item.id;
      _camera = BoardgameRoomCamera.table;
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
    if (targetCubbyIndex < 0 || targetCubbyIndex >= _cubbies.length) return;
    final item = _byId[gameId];
    final from = _cubbyIndexOf(gameId);
    if (from == targetCubbyIndex) return;

    final targetIds = _cubbies[targetCubbyIndex].itemIds;
    final displaced = targetIds.isEmpty ? null : targetIds.first;
    final willSwap =
        from != null && displaced != null && displaced != gameId;

    setState(() {
      _tableGameIds.remove(gameId);
      _manualTableIds.remove(gameId);

      for (final c in _cubbies) {
        c.itemIds.remove(gameId);
      }

      // Case pleine → échange ; case vide → simple déplacement.
      if (displaced != null && displaced != gameId) {
        if (from != null) {
          _cubbies[from] =
              _ShelfCubby(itemIds: [displaced], displayAsCover: true);
        } else {
          _placeInStackCubby(displaced, exclude: targetCubbyIndex);
        }
      }

      _cubbies[targetCubbyIndex] =
          _ShelfCubby(itemIds: [gameId], displayAsCover: true);
      _selectedGameId = gameId;
      _highlightedCubbyIndex = targetCubbyIndex;
    });
    HapticFeedback.selectionClick();
    _sound.playBoxPlace(pitch: item != null ? _formatOf(item).soundPitch : 1.0);
    _persistShelfConfig();
    _showToast(
      willSwap
          ? '🔄 Cases échangées'
          : '📦 Boîte rangée dans la case #${targetCubbyIndex + 1}',
    );
  }

  void _dropGameOnTable(String gameId) {
    final item = _byId[gameId];
    final fromFilter =
        _chips[_activeChipIndex].filter != ChipFilterType.myTable;
    setState(() {
      for (final c in _cubbies) {
        c.itemIds.remove(gameId);
      }
      // Seul le jeton « Ma table » est éditable : on n'écrit jamais
      // dans la liste d'un filtre (Favoris, 0 partie, Rapide…).
      _manualTableIds.remove(gameId);
      _manualTableIds.add(gameId);
      _manualTableIds = _manualTableIds.toSet().toList();
      if (_manualTableIds.length > _maxTableBoxes) {
        final overflow =
            _manualTableIds.sublist(0, _manualTableIds.length - _maxTableBoxes);
        _manualTableIds =
            _manualTableIds.sublist(_manualTableIds.length - _maxTableBoxes);
        for (final id in overflow) {
          _placeInStackCubby(id);
        }
      }
      if (_manualTableIds.length > 24) {
        _manualTableIds = _manualTableIds.take(24).toList();
      }
      _tableGameIds = List<String>.from(_manualTableIds);
      _activeChipIndex = _myTableChipIndex;
      _camera = BoardgameRoomCamera.table;
      _selectedGameId = gameId;
    });
    _persistShelfConfig();
    HapticFeedback.mediumImpact();
    final pitch = item != null ? _formatOf(item).soundPitch : 1.0;
    _sound.playBoxPlace(pitch: pitch);
    if (fromFilter && item != null) {
      _showToast(
        '${item.title} ajouté à Ma table',
        actionLabel: 'Voir',
        onAction: _showManualTable,
      );
    } else {
      _showToast('🃏 Posé sur la table !');
    }
  }

  void _returnGameToShelf(String gameId, {String? toast}) {
    var placed = false;
    setState(() {
      _tableGameIds.remove(gameId);
      _manualTableIds.remove(gameId);
      placed = _placeInStackCubby(gameId);
      if (_selectedGameId == gameId) _selectedGameId = null;
    });
    _persistShelfConfig();
    _sound.playFall();
    _showToast(
      placed
          ? (toast ?? 'Boîte rangée')
          : 'Ludothèque pleine — jeu retiré de la table',
    );
  }

  bool _placeInStackCubby(String gameId, {int? exclude}) {
    for (var i = 0; i < _cubbies.length; i++) {
      if (exclude != null && i == exclude) continue;
      if (_cubbies[i].itemIds.isEmpty) {
        _cubbies[i] = _ShelfCubby(itemIds: [gameId], displayAsCover: true);
        return true;
      }
    }
    return false;
  }

  // Conservé pour bascule tranche/couverture éventuelle (plus exposée dans l’UI).
  // ignore: unused_element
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
        _showToast('Ludothèque pleine — bascule annulée (aucun jeu perdu)');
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
                    'Bois de la ludothèque',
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
                          _persistShelfConfig();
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
                          await _persistShelfConfig();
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
                    ('Tasse chaude', _decor.warmMug, (v) {
                      _decor.warmMug = v;
                    }),
                    ('Plante carnivore', _decor.hangingPlant, (v) {
                      _decor.hangingPlant = v;
                    }),
                    ('Sablier', _decor.hourglass, (v) {
                      _decor.hourglass = v;
                    }),
                    ('Abat-jour', _decor.showLampshade, (v) {
                      _decor.showLampshade = v;
                    }),
                    ('Piste à dés', _decor.diceTray, (v) {
                      _decor.diceTray = v;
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
                        await _persistShelfConfig();
                        setModalState(() {});
                      },
                    );
                  }),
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

  _WoodPalette _woodColors(ShelfWoodTheme t) => switch (t) {
        ShelfWoodTheme.rustic => const _WoodPalette(
            label: 'Bois rustique',
            frameLight: Color(0xFF6A422C),
            frameDark: Color(0xFF2A1810),
            back: Color(0xFF140C08),
          ),
        ShelfWoodTheme.lightOak => const _WoodPalette(
            label: 'Chêne clair',
            frameLight: Color(0xFFC99D68),
            frameDark: Color(0xFF8C663B),
            back: Color(0xFF2A1E12),
          ),
        ShelfWoodTheme.darkWalnut => const _WoodPalette(
            label: 'Noyer sombre',
            frameLight: Color(0xFF5C3A26),
            frameDark: Color(0xFF24150E),
            back: Color(0xFF120B07),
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
                  avail >= 900 ? 10 : (avail < 640 ? 10 : 16),
                  8,
                  avail >= 900 ? 10 : (avail < 640 ? 10 : 16),
                  24,
                ),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final isDesktop = constraints.maxWidth >= 900;
                    final isMobile = constraints.maxWidth < 640;
                    final w = constraints.maxWidth;
                    ImageEdgeColorCache.setMobileThrottle(isMobile);
                    final shelfClosedCompact = isMobile &&
                        _camera == BoardgameRoomCamera.shelf &&
                        !_shelfDoorsOpen;
                    final stageHeight = isDesktop
                        ? windowH.clamp(620.0, 820.0)
                        : (isMobile
                            ? (shelfClosedCompact
                                ? 142.0
                                : (_camera == BoardgameRoomCamera.shelf
                                    ? 612.0
                                    : 460.0))
                            : (w >= 760 ? 560.0 : 520.0));

                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Toolbar au-dessus du stage (z-order) pour rester
                        // cliquable même si l’armoire déborde un peu.
                        Material(
                          color: _bgDark,
                          child: _buildSceneToolbar(
                            isDesktop,
                            isMobile: isMobile,
                          ),
                        ),
                        const SizedBox(height: 12),
                        ClipRect(
                          child: AnimatedSize(
                            duration: const Duration(milliseconds: 320),
                            curve: Curves.easeOutCubic,
                            alignment: Alignment.topCenter,
                            child: _buildStage(
                              constraints.maxWidth,
                              stageHeight,
                              isDesktop,
                            ),
                          ),
                        ),
                        const SizedBox(height: 18),
                        _buildQuickAccessGrid(isDesktop, isMobile: isMobile),
                        const SizedBox(height: 14),
                        _buildStatsBar(isMobile: isMobile),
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
              .toList()
            ..sort(
              (a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()),
            );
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
                                    ? 'Tous les jeux sont déjà sur la table ou dans la ludothèque.'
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
                                  leading: _pickerThumb(item),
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
                                        tooltip: 'Dans la ludothèque',
                                        onPressed: () {
                                          Navigator.pop(ctx);
                                          setState(() {
                                            _tableGameIds.remove(item.id);
                                            _manualTableIds.remove(item.id);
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
                                            '📦 ${item.title} rangé dans la ludothèque',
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

  void _clearCubby(int cubbyIndex) {
    if (cubbyIndex < 0 || cubbyIndex >= _cubbies.length) return;
    setState(() {
      _cubbies[cubbyIndex].itemIds.clear();
      _selectedGameId = null;
      _highlightedCubbyIndex = null;
    });
    _persistShelfConfig();
    _sound.playClick();
    _showToast('Case vidée');
  }

  void _assignGameToCubby(String gameId, int cubbyIndex) {
    setState(() {
      // Swap if already in another cubby
      final other = _cubbyIndexOf(gameId);
      final displaced = _cubbies[cubbyIndex].itemIds.isEmpty
          ? null
          : _cubbies[cubbyIndex].itemIds.first;
      for (final c in _cubbies) {
        c.itemIds.remove(gameId);
      }
      _tableGameIds.remove(gameId);
      _manualTableIds.remove(gameId);
      _cubbies[cubbyIndex] =
          _ShelfCubby(itemIds: [gameId], displayAsCover: true);
      if (displaced != null && displaced != gameId) {
        if (other != null && other != cubbyIndex) {
          _cubbies[other] =
              _ShelfCubby(itemIds: [displaced], displayAsCover: true);
        } else {
          _placeInStackCubby(displaced, exclude: cubbyIndex);
        }
      }
      _selectedGameId = gameId;
      _highlightedCubbyIndex = cubbyIndex;
      _camera = BoardgameRoomCamera.shelf;
    });
    _persistShelfConfig();
    _sound.playBoxPlace();
  }

  Set<String> _cubbyGameIds({String? allowId}) {
    final occupied = <String>{
      for (final c in _cubbies)
        if (c.itemIds.isNotEmpty) c.itemIds.first,
    };
    if (allowId != null) occupied.remove(allowId);
    return occupied;
  }

  /// Un jeu déjà dans une case. La table ne bloque pas le rangement :
  /// le poser dans une case le retire de la table.
  Set<String> _occupiedGameIds({String? allowId}) {
    final occupied = _cubbyGameIds(allowId: allowId)..addAll(_tableGameIds);
    if (allowId != null) occupied.remove(allowId);
    return occupied;
  }

  bool _samePick(BoardgameTableItem a, BoardgameTableItem b) {
    if (a.id == b.id) return true;
    if (a.bggId != null && a.bggId == b.bggId) return true;
    return a.title.trim().toLowerCase() == b.title.trim().toLowerCase();
  }

  bool _cubbyHoldsSameGame(BoardgameTableItem item, {String? allowId}) {
    for (final id in _cubbyGameIds(allowId: allowId)) {
      final placed = _byId[id];
      if (placed != null && _samePick(placed, item)) return true;
      if (placed == null && id == item.id) return true;
    }
    return false;
  }

  void _openTablePicker() {
    _openGamePickerDialog(
      title: 'Ajouter un jeu sur la table',
      hideTableGames: true,
      onPicked: (id) {
        _dropGameOnTable(id);
      },
    );
  }

  void _openCubbyPicker(int cubbyIndex, {String? replaceId}) {
    _openGamePickerDialog(
      title: replaceId != null
          ? 'Remplacer par…'
          : 'Choisir un jeu pour cette case',
      allowId: replaceId,
      onPicked: (id) => _assignGameToCubby(id, cubbyIndex),
    );
  }

  Widget _pickerThumb(BoardgameTableItem item) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(6),
      child: SizedBox(
        width: 40,
        height: 52,
        child: item.imageUrl != null && item.imageUrl!.isNotEmpty
            ? BggNetworkImage(
                url: item.imageUrl!,
                fit: BoxFit.cover,
                cacheWidth: 96,
              )
            : const ColoredBox(
                color: Color(0xFF27272A),
                child: Icon(
                  Icons.casino_outlined,
                  color: Color(0xFFA1A1AA),
                  size: 18,
                ),
              ),
      ),
    );
  }

  void _openGamePickerDialog({
    required String title,
    required ValueChanged<String> onPicked,
    String? allowId,
    bool hideTableGames = false,
  }) {
    _sound.ensureStarted();
    _sound.playClick();
    var query = '';
    showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) {
          final q = query.trim().toLowerCase();
          // Case : jeux pas encore rangés, y compris ceux posés sur la table.
          // Table : on masque aussi ce qui est déjà sur la table.
          final occupied = hideTableGames
              ? _occupiedGameIds(allowId: allowId)
              : _cubbyGameIds(allowId: allowId);
          final seen = <String>{};
          final candidates = widget.items.where((e) {
            if (occupied.contains(e.id)) return false;
            if (!hideTableGames && _cubbyHoldsSameGame(e, allowId: allowId)) {
              return false;
            }
            final titleKey = 't:${e.title.trim().toLowerCase()}';
            if (e.bggId != null && !seen.add('bgg:${e.bggId}')) return false;
            if (!seen.add(titleKey)) return false;
            if (q.isEmpty) return true;
            return e.title.toLowerCase().contains(q);
          }).toList()
            ..sort(
              (a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()),
            );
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
                    Text(
                      title,
                      style: const TextStyle(
                        color: Color(0xFFF4F4F5),
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      autofocus: true,
                      style: const TextStyle(color: Color(0xFFF4F4F5)),
                      decoration: InputDecoration(
                        hintText: 'Rechercher…',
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
                      child: candidates.isEmpty
                          ? const Center(
                              child: Text(
                                'Aucun jeu disponible',
                                style: TextStyle(color: Color(0xFFA1A1AA)),
                              ),
                            )
                          : ListView.separated(
                              itemCount: candidates.length,
                              separatorBuilder: (_, _) => Divider(
                                height: 1,
                                color: Colors.white.withValues(alpha: 0.06),
                              ),
                              itemBuilder: (_, i) {
                                final item = candidates[i];
                                return ListTile(
                                  dense: true,
                                  leading: _pickerThumb(item),
                                  title: Text(
                                    item.title,
                                    style: const TextStyle(
                                      color: Color(0xFFF4F4F5),
                                      fontWeight: FontWeight.w600,
                                      fontSize: 13.5,
                                    ),
                                  ),
                                  subtitle: Text(
                                    _tableGameIds.contains(item.id)
                                        ? '${item.playersLabel} · ${item.durationLabel} · Sur la table'
                                        : '${item.playersLabel} · ${item.durationLabel}',
                                    style: const TextStyle(
                                      color: Color(0xFFA1A1AA),
                                      fontSize: 11.5,
                                    ),
                                  ),
                                  onTap: () {
                                    Navigator.pop(ctx);
                                    onPicked(item.id);
                                  },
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

  Widget _buildSceneToolbar(bool isDesktop, {bool isMobile = false}) {
    final pills = <Widget>[
      _cameraPill(
        icon: Icons.table_restaurant_rounded,
        label: 'Table',
        active: _camera == BoardgameRoomCamera.table,
        compact: isMobile,
        onTap: () => setState(() {
          _camera = BoardgameRoomCamera.table;
          _highlightedCubbyIndex = null;
        }),
      ),
      SizedBox(width: isMobile ? 4 : 8),
      _cameraPill(
        icon: Icons.shelves,
        label: 'Ludothèque',
        active: _camera == BoardgameRoomCamera.shelf,
        compact: isMobile,
        onTap: () => setState(() {
          _isBoxOpen = false;
          _selectedGameId = null;
          _camera = BoardgameRoomCamera.shelf;
          // Mobile : rester fermée jusqu’au tap sur les portes.
          if (!isMobile) {
            _shelfDoorsOpen = true;
            _doorsCtrl.value = 1;
          }
        }),
      ),
      SizedBox(width: isMobile ? 4 : 8),
      _cameraPill(
        icon: Icons.add_rounded,
        label: isMobile ? '' : 'Sur la table',
        active: false,
        compact: isMobile,
        iconOnly: isMobile,
        onTap: _openPlaceGamePicker,
      ),
      if (!isMobile && _camera == BoardgameRoomCamera.table) ...[
          const SizedBox(width: 8),
          _buildTableModePill(),
        ],
        if (isMobile && _camera == BoardgameRoomCamera.table) ...[
          const SizedBox(width: 4),
          _buildTableModePill(compact: true),
        ],
        if (isMobile) const SizedBox(width: 4),
        if (isMobile)
          InkWell(
            onTap: _toggleSound,
          borderRadius: BorderRadius.circular(999),
          child: Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: _soundEnabled
                  ? _amber.withValues(alpha: 0.2)
                  : const Color(0xFF1A1A20).withValues(alpha: 0.85),
              shape: BoxShape.circle,
              border: Border.all(
                color: _soundEnabled
                    ? _amber
                    : Colors.white.withValues(alpha: 0.12),
              ),
            ),
            child: Icon(
              _soundEnabled
                  ? Icons.volume_up_rounded
                  : Icons.volume_off_rounded,
              size: 17,
              color: _soundEnabled ? _amber : const Color(0xFFD4D4D8),
            ),
          ),
        )
      else
        _cameraPill(
          icon: _soundEnabled
              ? Icons.volume_up_rounded
              : Icons.volume_off_rounded,
          label: _soundEnabled ? 'Son' : 'Muet',
          active: _soundEnabled,
          onTap: _toggleSound,
        ),
    ];

    if (isMobile) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Row(
          children: [
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Row(children: pills.sublist(0, pills.length - 1)),
              ),
            ),
            const SizedBox(width: 4),
            pills.last,
          ],
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Align(
        alignment: Alignment.centerLeft,
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(mainAxisSize: MainAxisSize.min, children: pills),
        ),
      ),
    );
  }

  Widget _buildTableModePill({bool compact = false}) {
    return Material(
      color: Colors.black.withValues(alpha: 0.45),
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: () {
          setState(() {
            _tableMode = _tableMode == TableLayoutMode.neat
                ? TableLayoutMode.fan
                : TableLayoutMode.neat;
          });
          _saveTableMode();
          _sound.playClick();
        },
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: compact ? 8 : 10,
            vertical: compact ? 5 : 6,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                _tableMode == TableLayoutMode.neat
                    ? Icons.grid_view_rounded
                    : Icons.style_rounded,
                size: compact ? 13 : 14,
                color: _amber,
              ),
              SizedBox(width: compact ? 4 : 6),
              Text(
                _tableMode == TableLayoutMode.neat ? 'Rangé' : 'Éventail',
                style: TextStyle(
                  color: const Color(0xFFF4F4F5),
                  fontSize: compact ? 12 : 11.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }



  Widget _buildStage(double width, double height, bool isDesktop) {
    final isMobile = width < 640;
    _stageIsMobile = isMobile;
    final selectedItem =
        _selectedGameId != null ? _byId[_selectedGameId] : null;
    final isShelf = _camera == BoardgameRoomCamera.shelf;

    return Container(
      key: _stageKey,
      height: height,
      // hardEdge : empêche l’armoire de recouvrir la toolbar au-dessus.
      clipBehavior: Clip.hardEdge,
      decoration: BoxDecoration(
        color: const Color(0xFF141418),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
      ),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          // Halo / ambiance — only this layer listens to cord/lamp FX.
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
              child: ListenableBuilder(
                listenable: _fx,
                builder: (context, _) {
                  final glow = _fx.glowColor;
                  final flicker = _fx.flicker;
                  return AnimatedContainer(
                    duration: const Duration(milliseconds: 450),
                    decoration: BoxDecoration(
                      gradient: RadialGradient(
                        center: const Alignment(0.0, -0.55),
                        radius: _fx.lampOn ? 1.05 : 0.7,
                        colors: [
                          _fx.lampOn
                              ? glow.withValues(alpha: 0.24 * flicker)
                              : const Color(0xFF1E1E26).withValues(alpha: 0.3),
                          const Color(0xFF141418),
                          const Color(0xFF0E0E11),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ),

          // --- SHELF VIEW ---
          if (isShelf) ...[
            if (isMobile && !_shelfDoorsOpen)
              Positioned(
                top: 10,
                left: 8,
                right: 8,
                bottom: 10,
                child: AnimatedBuilder(
                  animation: _doorsCtrl,
                  builder: (context, _) {
                    final filled = _cubbies
                        .where((c) => c.itemIds.isNotEmpty)
                        .length;
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                          child: KallaxClosedDoors(
                            key: const Key('shelf-closed-doors'),
                            wood: _kallaxWood(),
                            openProgress: _doorsCtrl.value,
                            onTap: _openShelfDoors,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          'Ma ludothèque · $filled boîtes · Toucher pour ouvrir',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.55),
                            fontSize: 11.5,
                            fontWeight: FontWeight.w500,
                            height: 1.3,
                          ),
                        ),
                      ],
                    );
                  },
                ),
              )
            else ...[
            AnimatedPositioned(
              duration: const Duration(milliseconds: 420),
              curve: Curves.easeOutCubic,
              top: isMobile ? 8 : 12,
              left: isDesktop ? width * 0.02 : 6,
              // Marge droite : gouttière cordelette bien dégagée.
              right: isDesktop ? 46 : (isMobile ? 48 : 42),
              bottom: isMobile
                  ? height * 0.20
                  : (isDesktop ? math.max(68.0, height * 0.09) : height * 0.16),
              child: RepaintBoundary(
                child: ListenableBuilder(
                  listenable: _fx,
                  builder: (context, child) => AnimatedOpacity(
                    duration: const Duration(milliseconds: 320),
                    opacity: _fx.lampOn ? 1.0 : 0.45,
                    child: child,
                  ),
                  child: Stack(
                    clipBehavior: Clip.none,
                    fit: StackFit.expand,
                    children: [
                      _wrapShelfWithLedgePlant(
                        isMobile: isMobile,
                        child: isMobile
                            ? _buildMobileShelfPager()
                            : _buildUShapedWoodenShelf(
                                isDesktop,
                                ledgePlant: true,
                              ),
                      ),
                      if (isMobile)
                        AnimatedBuilder(
                          animation: _doorsCtrl,
                          builder: (context, _) {
                            if (_doorsCtrl.value >= 0.99) {
                              return const SizedBox.shrink();
                            }
                            return KallaxClosedDoors(
                              wood: _kallaxWood(),
                              openProgress: _doorsCtrl.value,
                            );
                          },
                        ),
                    ],
                  ),
                ),
              ),
            ),
            Positioned(
              left: isDesktop ? width * 0.02 : 6,
              right: isDesktop ? 46 : (isMobile ? 48 : 42),
              bottom: 4,
              height: isMobile
                  ? height * 0.18
                  : (isDesktop ? math.max(68.0, height * 0.09) : height * 0.16),
              child: DragTarget<String>(
                onAcceptWithDetails: (d) => _dropGameOnTable(d.data),
                builder: (context, candidates, _) {
                  final hot = candidates.isNotEmpty;
                  final peekMax = isMobile ? 3 : 6;
                  final peek = [
                    for (final id in _tableGameIds.take(peekMax))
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
                      clipBehavior: Clip.hardEdge,
                      child: Stack(
                        clipBehavior: Clip.none,
                        fit: StackFit.expand,
                        children: [
                          ListenableBuilder(
                            listenable: _fx,
                            builder: (context, _) => CustomPaint(
                              painter: TableSurfacePainter(
                                lampOn: _fx.lampOn,
                                glowColor: _fx.glowColor,
                                flicker: _fx.flicker,
                                frameLight:
                                    _woodColors(_woodTheme).frameLight,
                                frameDark: _woodColors(_woodTheme).frameDark,
                                surface: _tableSurface,
                                highlightDrop: hot,
                                softShadows: !isMobile,
                              ),
                            ),
                          ),
                          LayoutBuilder(
                            builder: (context, box) {
                              // Zone réservée dé + règles, centrée hors bois.
                              final leftSafe = isMobile ? 128.0 : 176.0;
                              final mini = isMobile ? 40.0 : 48.0;
                              const gap = 8.0;
                              final usable = (box.maxWidth - leftSafe - 12)
                                  .clamp(0.0, box.maxWidth);
                              final totalW = peek.isEmpty
                                  ? 0.0
                                  : peek.length * mini +
                                      (peek.length - 1) * gap;
                              final start = leftSafe +
                                  ((usable - totalW) / 2).clamp(0.0, usable);
                              return Stack(
                                clipBehavior: Clip.hardEdge,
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
                                          cacheWidth: 220,
                                          lightShadow: isMobile,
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
            ], // else : armoire ouverte
          ],

          // --- TABLE VIEW ---
          // L'armoire floutée est peinte AVANT la table, et découpée
          // au-dessus du rebord, pour ne pas transparaître dans le bois ni le feutre.
          if (!isShelf) ...[
            Positioned(
              top: 0,
              left: isDesktop ? width * 0.06 : 16,
              right: isDesktop ? width * 0.06 : 16,
              height: height * 0.18,
              child: DragTarget<String>(
                key: const Key('table-shelf-drop'),
                onWillAcceptWithDetails: (details) =>
                    _tableGameIds.contains(details.data),
                onAcceptWithDetails: (details) => _returnGameToShelf(
                  details.data,
                  toast: 'Rangé dans la ludothèque',
                ),
                builder: (context, candidates, _) {
                  final hot = candidates.isNotEmpty;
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
                        return;
                      }
                      _sound.playClick();
                      setState(() => _camera = BoardgameRoomCamera.shelf);
                    },
                    child: ClipRect(
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 140),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: hot
                                ? _amber.withValues(alpha: 0.9)
                                : Colors.transparent,
                            width: 1.6,
                          ),
                        ),
                        child: isMobile
                            ? Opacity(
                                opacity: 0.22,
                                child: IgnorePointer(
                                  child: ColoredBox(
                                    color: Colors.black.withValues(alpha: 0.35),
                                    child: DecoratedBox(
                                      decoration: BoxDecoration(
                                        gradient: LinearGradient(
                                          begin: Alignment.topCenter,
                                          end: Alignment.bottomCenter,
                                          colors: [
                                            _woodColors(_woodTheme)
                                                .frameDark
                                                .withValues(alpha: 0.55),
                                            Colors.transparent,
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              )
                            : ImageFiltered(
                                imageFilter: ui.ImageFilter.blur(
                                  sigmaX: 3.5,
                                  sigmaY: 3.5,
                                ),
                                child: Opacity(
                                  opacity: 0.26,
                                  child: _buildUShapedWoodenShelf(isDesktop),
                                ),
                              ),
                      ),
                    ),
                  );
                },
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
                        return;
                      }
                      // Tap table vide → proposer d'ajouter un jeu.
                      if (_tableGameIds.length < _maxTableBoxes) {
                        _openTablePicker();
                      }
                    },
                    child: Stack(
                      children: [
                        Positioned.fill(
                          child: RepaintBoundary(
                            child: ListenableBuilder(
                              listenable: _fx,
                              builder: (context, _) => CustomPaint(
                                painter: TableSurfacePainter(
                                  lampOn: _fx.lampOn,
                                  glowColor: _fx.glowColor,
                                  flicker: _fx.flicker,
                                  frameLight:
                                      _woodColors(_woodTheme).frameLight,
                                  frameDark:
                                      _woodColors(_woodTheme).frameDark,
                                  surface: _tableSurface,
                                  highlightDrop: isHot,
                                  softShadows: !isMobile,
                                ),
                              ),
                            ),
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
                alignment: Alignment.center,
                child: RepaintBoundary(
                  child: Padding(
                    padding: EdgeInsets.only(
                      top: isMobile ? 54 : 0,
                      bottom: isMobile ? 76 : 0,
                    ),
                    child: _buildInteractiveFan(width, isDesktop),
                  ),
                ),
              ),
            ),
            // Déco table AU-DESSUS de l’éventail (z-order) : tasse, sablier.
            // Pas de plein écran opaque : seules les hitboxes locales capturent les taps.
            Positioned(
              left: isDesktop ? width * 0.02 : 6,
              right: isDesktop ? width * 0.02 : 6,
              top: height * 0.18,
              bottom: 8,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  if (_decor.warmMug)
                    Positioned.fill(
                      child: IgnorePointer(
                        child: AnimatedBuilder(
                          animation: Listenable.merge([
                            _mugSteamCtrl,
                            _mugLiftCtrl,
                          ]),
                          builder: (context, _) => CustomPaint(
                            painter: TableCornerDecorPainter(
                              showMug: true,
                              steamTime:
                                  (_mugSteamCtrl.lastElapsedDuration
                                              ?.inMilliseconds ??
                                          0) /
                                      1000.0,
                              mugPuff: _mugPuff,
                              mugLift: _mugLiftCtrl.value,
                              mugEmpty: _mugEmpty,
                              compact: isMobile,
                            ),
                          ),
                        ),
                      ),
                    ),
                  if (_decor.warmMug)
                    Positioned(
                      right: isMobile ? 6 : 14,
                      top: isMobile ? 4 : 10,
                      width: isMobile ? 36 : 72,
                      height: isMobile ? 40 : 80,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: _onMugTap,
                        onLongPress: _onMugLongPress,
                        child: Tooltip(
                          message: _mugEmpty
                              ? 'Tap : resservir'
                              : 'Tap : offrir un café · Appui long : vider',
                          child: const SizedBox.expand(),
                        ),
                      ),
                    ),
                  // Sablier à gauche, café à droite. PC : plante entre les deux.
                  Positioned.fill(
                    child: LayoutBuilder(
                      builder: (context, c) {
                        final feltLeft = c.maxWidth * 0.13;
                        final plantBandLeft = feltLeft + (isMobile ? 70 : 110);
                        final plantBandRight = isMobile ? 56.0 : 108.0;
                        final plantBandW = math.max(
                          80.0,
                          c.maxWidth - plantBandLeft - plantBandRight,
                        );
                        return Stack(
                          clipBehavior: Clip.none,
                          children: [
                            if (_decor.hourglass)
                              Positioned(
                                left: feltLeft + (isMobile ? 8 : 14),
                                top: isMobile ? 26 : 32,
                                child: BoardgameTableHourglass(
                                  size: isMobile ? 38 : 52,
                                  soundEnabled: _soundEnabled,
                                  enableBreak: true,
                                  onDing: () => _sound.playChip(),
                                ),
                              ),
                            if (_decor.hangingPlant && !isMobile)
                              Positioned(
                                left: plantBandLeft,
                                top: 2,
                                width: plantBandW,
                                height: 74,
                                child: BoardgameLedgePlant(
                                  ledgeWidth: plantBandW,
                                  height: 74,
                                  plantWidth: 56,
                                  usePositioned: false,
                                  prefsKey: BoardgameLedgePlant.prefsKeyTable,
                                  soundEnabled: _soundEnabled,
                                  onChomp: () {
                                    _sound.playClick(softCrackle: true);
                                    _showToast('🌱 Miam !');
                                  },
                                ),
                              ),
                          ],
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
            if (!_isBoxOpen && !isMobile)
              Positioned(
                right: isDesktop ? 34 : 14,
                bottom: isDesktop ? 26 : 16,
                child: _buildPokerChipsStack(compact: false),
              ),
          ],

          // Bottom dock — masqué seulement si portes fermées (compact mobile).
          // Ne plus masquer sur sélection : la bottom sheet remplace la barre d’actions.
          if (!_isBoxOpen && !(isMobile && isShelf && !_shelfDoorsOpen))
            Positioned(
              // Décalé vers le centre du tapis pour ne plus chevaucher le bois.
              left: isDesktop ? (isShelf ? 40 : 28) : (isShelf ? 22 : 10),
              right: isDesktop ? 28 : 10,
              bottom: isDesktop ? 22 : (isShelf && isMobile ? 8 : 10),
              child: isMobile
                  ? Padding(
                      padding: EdgeInsets.only(
                        top: isShelf ? 6 : 0,
                        bottom: 2,
                      ),
                      child: _buildMobileTableDock(showChips: !isShelf),
                    )
                  : Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        SizedBox(
                          width: isShelf ? 92 : 84,
                          child: Align(
                            alignment: Alignment.bottomCenter,
                            child: Stack(
                              alignment: Alignment.bottomCenter,
                              clipBehavior: Clip.none,
                              children: [
                                if (_decor.diceTray)
                                  IgnorePointer(
                                    child: CustomPaint(
                                      size: Size(
                                        isShelf ? 70 : 78,
                                        isShelf ? 78 : 86,
                                      ),
                                      painter: DiceTrayPainter(),
                                    ),
                                  ),
                                Padding(
                                  padding: EdgeInsets.only(
                                    bottom: _decor.diceTray ? 10 : 0,
                                  ),
                                  child: _buildDice3D(
                                    size: isShelf ? 48 : 56,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        _buildRulebookButton(size: const Size(52, 58)),
                      ],
                    ),
            ),

          if (_isBoxOpen && selectedItem != null)
            Positioned.fill(
              child: _buildOpenBoxOverlay(selectedItem, width, height),
            ),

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
                    child: ListenableBuilder(
                      listenable: _fx,
                      builder: (context, _) => CustomPaint(
                        painter: SuspendedLampshadePainter(
                          lampOn: _fx.lampOn,
                          sway: _fx.lampshadeSway,
                          flicker: _fx.flicker,
                          glowColor: _fx.glowColor,
                          drawShade: _decor.showLampshade,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),

          // Gouttière droite : corde hors des jaquettes (pas sur portes fermées).
          if (!(isMobile && isShelf && !_shelfDoorsOpen))
            Positioned(
              top: isMobile ? 2 : 0,
              right: 0,
              width: isMobile ? 48 : 52,
              child: RepaintBoundary(child: _buildLampCord()),
            ),

          if (_shelfEdgeHint != 0)
            Positioned(
              top: 0,
              bottom: 0,
              left: _shelfEdgeHint < 0 ? 0 : null,
              right: _shelfEdgeHint > 0 ? 0 : null,
              width: 44,
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: _shelfEdgeHint < 0
                          ? Alignment.centerLeft
                          : Alignment.centerRight,
                      end: _shelfEdgeHint < 0
                          ? Alignment.centerRight
                          : Alignment.centerLeft,
                      colors: [
                        _amber.withValues(alpha: 0.38),
                        _amber.withValues(alpha: 0.0),
                      ],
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
              child: Center(
                child: Material(
                  color: Colors.transparent,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFF1F1F26).withValues(alpha: 0.94),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: _amber.withValues(alpha: 0.45),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          _toastMessage!,
                          style: const TextStyle(
                            color: Color(0xFFF4F4F5),
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        if (_toastActionLabel != null &&
                            _toastAction != null) ...[
                          const SizedBox(width: 8),
                          TextButton(
                            onPressed: () {
                              final action = _toastAction;
                              setState(() {
                                _toastMessage = null;
                                _toastActionLabel = null;
                                _toastAction = null;
                              });
                              action?.call();
                            },
                            child: Text(_toastActionLabel!),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _wrapShelfWithLedgePlant({
    required bool isMobile,
    required Widget child,
  }) {
    final showPlant = _decor.hangingPlant && (!isMobile || _shelfDoorsOpen);
    if (!showPlant) return child;
    // Mobile : corniche au-dessus de l’aile affichée.
    // PC : pot posé sur le coin haut de l’armoire du milieu.
    // PC : la plante est posée dans le repère du Kallax central.
    if (!isMobile) return child;
    final ledge = 50.0;
    return LayoutBuilder(
      builder: (context, box) {
        return Stack(
          clipBehavior: Clip.none,
          children: [
            Padding(
              padding: EdgeInsets.only(top: ledge),
              child: child,
            ),
            Positioned(
              top: 0,
              left: 8,
              right: 8,
              height: ledge + 10,
              child: BoardgameLedgePlant(
                ledgeWidth: math.max(80, box.maxWidth - 16),
                height: ledge + 10,
                plantWidth: 46,
                usePositioned: false,
                prefsKey: BoardgameLedgePlant.prefsKeyDefault,
                soundEnabled: _soundEnabled,
                onChomp: () {
                  _sound.playClick(softCrackle: true);
                  _showToast('🌱 Miam !');
                },
              ),
            ),
          ],
        );
      },
    );
  }

  /// L’aile est peinte en perspective. [RenderBox.globalToLocal] déprojette
  /// mal cette matrice : le point local sort de la boîte, et l’aperçu du
  /// glisser saute à gauche du pointeur. L’inverse de la matrice de peinture
  /// replace le pointeur dans la boîte.
  static Offset _perspectiveSafeDragAnchor(
    Draggable<Object> draggable,
    BuildContext context,
    Offset position,
  ) {
    final renderObject = context.findRenderObject();
    if (renderObject is! RenderBox || !renderObject.hasSize) {
      return Offset.zero;
    }
    final inverse = Matrix4.tryInvert(renderObject.getTransformTo(null));
    if (inverse == null) {
      return renderObject.size.center(Offset.zero);
    }
    final local = MatrixUtils.transformPoint(inverse, position);
    if (!local.dx.isFinite || !local.dy.isFinite) {
      return renderObject.size.center(Offset.zero);
    }
    return local;
  }

  /// PC / souris : glisser tout de suite. Mobile : appui long, pour laisser
  /// le swipe du PageView changer d’aile.
  Widget _shelfItemDraggable({
    required String gameId,
    required Widget feedback,
    required Widget childWhenDragging,
    required Widget child,
    void Function(DragUpdateDetails details)? onDragUpdate,
    VoidCallback? onDragFinished,
  }) {
    void started() => setState(() => _draggingGameId = gameId);
    void finished() {
      if (onDragFinished != null) {
        onDragFinished();
      } else if (mounted) {
        setState(() => _draggingGameId = null);
      }
    }

    if (!_stageIsMobile) {
      return Draggable<String>(
        data: gameId,
        dragAnchorStrategy: _perspectiveSafeDragAnchor,
        onDragStarted: started,
        onDragUpdate: onDragUpdate,
        onDragEnd: (_) => finished(),
        onDraggableCanceled: (_, _) => finished(),
        feedback: feedback,
        childWhenDragging: childWhenDragging,
        child: child,
      );
    }

    return LongPressDraggable<String>(
      data: gameId,
      delay: const Duration(milliseconds: 220),
      hapticFeedbackOnStart: true,
      dragAnchorStrategy: _perspectiveSafeDragAnchor,
      onDragStarted: started,
      onDragUpdate: onDragUpdate,
      onDragEnd: (_) => finished(),
      onDraggableCanceled: (_, _) => finished(),
      feedback: feedback,
      childWhenDragging: childWhenDragging,
      child: child,
    );
  }

  void _onShelfDragUpdate(DragUpdateDetails details) {
    if (!_stageIsMobile || !_shelfPageCtrl.hasClients) return;
    final ctx = _stageKey.currentContext;
    final box = ctx?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return;
    final local = box.globalToLocal(details.globalPosition);
    const edge = 44.0;
    final hint = local.dx <= edge
        ? -1
        : (local.dx >= box.size.width - edge ? 1 : 0);
    if (hint != _shelfEdgeHint && mounted) {
      setState(() => _shelfEdgeHint = hint);
    }
    if (hint == 0) return;
    final now = DateTime.now();
    final last = _shelfEdgeFlipAt;
    if (last != null &&
        now.difference(last) < const Duration(milliseconds: 500)) {
      return;
    }
    final next = (_shelfPage + hint).clamp(0, 2);
    if (next == _shelfPage) return;
    _shelfEdgeFlipAt = now;
    _shelfPageCtrl.animateToPage(
      next,
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
    );
  }

  void _clearShelfDragChrome() {
    if (_shelfEdgeHint == 0 && _draggingGameId == null) return;
    if (!mounted) return;
    setState(() {
      _shelfEdgeHint = 0;
      _draggingGameId = null;
    });
  }

  Future<void> _openRelocateSheet(BoardgameTableItem item) async {
    final onTable = _tableGameIds.contains(item.id);
    const tableChoice = 3;
    final choice = await showModalBottomSheet<int>(
      context: context,
      backgroundColor: const Color(0xFF1A1A1F),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (ctx) {
        Widget row(int page, String label) {
          return ListTile(
            title: Text(
              label,
              style: const TextStyle(
                color: Color(0xFFF4F4F5),
                fontWeight: FontWeight.w600,
              ),
            ),
            trailing: const Icon(
              Icons.chevron_right_rounded,
              color: Color(0xFFA1A1AA),
            ),
            onTap: () => Navigator.pop(ctx, page),
          );
        }

        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(20, 16, 20, 8),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Déplacer vers…',
                    style: TextStyle(
                      color: Color(0xFFF4F4F5),
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
              if (!onTable) row(tableChoice, 'Table'),
              row(0, 'Gauche'),
              row(1, 'Centre'),
              row(2, 'Droite'),
              const SizedBox(height: 8),
            ],
          ),
        );
      },
    );
    if (choice == null || !mounted) return;
    if (choice == tableChoice) {
      _dropGameOnTable(item.id);
      return;
    }
    setState(() {
      _relocateGameId = item.id;
      _relocatePickCubby = true;
      _camera = BoardgameRoomCamera.shelf;
      _shelfDoorsOpen = true;
      _doorsCtrl.value = 1;
      _shelfPage = choice;
    });
    if (_shelfPageCtrl.hasClients) {
      await _shelfPageCtrl.animateToPage(
        choice,
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
      );
    }
    _showToast('Touche la case cible');
  }

  bool _handleRelocateTap(int cubbyIndex) {
    final gameId = _relocateGameId;
    if (!_relocatePickCubby || gameId == null) return false;
    _moveGameToCubby(gameId, cubbyIndex);
    setState(() {
      _relocateGameId = null;
      _relocatePickCubby = false;
    });
    return true;
  }

  Widget _buildMobileShelfPager() {
    final wood = _kallaxWood();
    final pages = <({String label, List<int> indices, int cols, int rows})>[
      (
        label: 'Gauche',
        indices: BoardgameShelfConfig.leftIndices,
        cols: 2,
        rows: 4,
      ),
      (
        label: 'Centre',
        indices: BoardgameShelfConfig.centerIndices,
        cols: 4,
        rows: 4,
      ),
      (
        label: 'Droite',
        indices: BoardgameShelfConfig.rightIndices,
        cols: 2,
        rows: 4,
      ),
    ];

    return Column(
      children: [
        Expanded(
          child: PageView.builder(
            controller: _shelfPageCtrl,
            itemCount: pages.length,
            onPageChanged: (i) => setState(() => _shelfPage = i),
            itemBuilder: (context, page) {
              final spec = pages[page];
              return Padding(
                padding: const EdgeInsets.fromLTRB(2, 0, 2, 0),
                child: KallaxSquareGrid(
                  cols: spec.cols,
                  rows: spec.rows,
                  wood: wood,
                  lockToReferenceGrid: true,
                  plank: 5,
                  outerPad: 6,
                  outerRadius: 4,
                  cellBuilder: (context, r, c) {
                    final idx = spec.indices[r * spec.cols + c];
                    return _buildMobileCubbyCell(idx);
                  },
                ),
              );
            },
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(top: 8, bottom: 4),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (var i = 0; i < pages.length; i++) ...[
                    if (i > 0) const SizedBox(width: 4),
                    Material(
                      color: Colors.transparent,
                      child: InkWell(
                        key: Key('shelf-page-${pages[i].label}'),
                        borderRadius: BorderRadius.circular(999),
                        onTap: () {
                          _shelfPageCtrl.animateToPage(
                            i,
                            duration: const Duration(milliseconds: 280),
                            curve: Curves.easeOutCubic,
                          );
                        },
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(minHeight: 36),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 4,
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Container(
                                  width: i == _shelfPage ? 16 : 6,
                                  height: 6,
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(99),
                                    color: i == _shelfPage
                                        ? _amber
                                        : Colors.white.withValues(alpha: 0.25),
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  pages[i].label,
                                  style: TextStyle(
                                    color: i == _shelfPage
                                        ? _amber
                                        : Colors.white.withValues(alpha: 0.55),
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              if (_shelfDoorsOpen) ...[
                const SizedBox(height: 6),
                Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: _closeShelfDoors,
                    borderRadius: BorderRadius.circular(999),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: _amber.withValues(alpha: 0.18),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: _amber.withValues(alpha: 0.7)),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.keyboard_arrow_up_rounded,
                            size: 16,
                            color: Color(0xFFFBBF24),
                          ),
                          SizedBox(width: 4),
                          Text(
                            'Refermer',
                            style: TextStyle(
                              color: Color(0xFFFBBF24),
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 4),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildMobileCubbyCell(int cubbyIndex) {
    if (cubbyIndex < 0 || cubbyIndex >= _cubbies.length) {
      return const SizedBox.shrink();
    }
    final cubby = _cubbies[cubbyIndex];
    final wood = _kallaxWood();
    final item = cubby.itemIds.isEmpty ? null : _byId[cubby.itemIds.first];
    final highlighted = _highlightedCubbyIndex == cubbyIndex;
    return DragTarget<String>(
      key: Key('shelf-cubby-$cubbyIndex'),
      onAcceptWithDetails: (d) => _moveGameToCubby(d.data, cubbyIndex),
      builder: (context, candidate, _) {
        final hot = candidate.isNotEmpty;
        Widget boxArt({bool ghost = false}) {
          if (item == null) {
            return Center(
              child: Icon(
                Icons.add_rounded,
                color: Colors.white.withValues(alpha: 0.28),
                size: 20,
              ),
            );
          }
          final art = Align(
            alignment: Alignment.bottomCenter,
            child: Padding(
              padding: const EdgeInsets.only(bottom: 1),
              child: AspectRatio(
                aspectRatio: 1,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(3),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.45),
                        blurRadius: 3,
                        offset: const Offset(0, 1),
                      ),
                    ],
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(3),
                    child: item.imageUrl != null && item.imageUrl!.isNotEmpty
                        ? BggNetworkImage(
                            url: item.imageUrl!,
                            fit: BoxFit.contain,
                            boxedCover: true,
                            compact: true,
                            cacheWidth: 220,
                          )
                        : ColoredBox(
                            color: _spineColor(item),
                            child: Center(
                              child: Text(
                                item.title,
                                textAlign: TextAlign.center,
                                maxLines: 3,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 9,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                  ),
                ),
              ),
            ),
          );
          return Opacity(opacity: ghost ? 0.25 : 1, child: art);
        }

        return KallaxNiche(
          wood: wood,
          highlighted: highlighted,
          hot: hot,
          highlightColor: _amber,
          child: item == null
              ? GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    if (_handleRelocateTap(cubbyIndex)) return;
                    _openCubbyPicker(cubbyIndex);
                  },
                  child: boxArt(),
                )
              : _shelfItemDraggable(
                  gameId: item.id,
                  onDragUpdate: _onShelfDragUpdate,
                  onDragFinished: _clearShelfDragChrome,
                  feedback: Material(
                    color: Colors.transparent,
                    elevation: 6,
                    child: SizedBox(
                      width: 64,
                      height: 64,
                      child: boxArt(),
                    ),
                  ),
                  childWhenDragging: boxArt(ghost: true),
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      if (_handleRelocateTap(cubbyIndex)) return;
                      HapticFeedback.selectionClick();
                      _openGameActionsSheet(
                        item,
                        source: _GameSheetSource.shelf,
                        cubbyIndex: cubbyIndex,
                      );
                    },
                    child: boxArt(),
                  ),
                ),
        );
      },
    );
  }

  Widget _buildMobileTableDock({required bool showChips}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            SizedBox(
              width: 56,
              child: Align(
                alignment: Alignment.bottomCenter,
                child: _buildDice3D(size: 40),
              ),
            ),
            const SizedBox(width: 8),
            _buildRulebookButton(size: const Size(34, 38), fontSize: 10),
          ],
        ),
        if (showChips) _buildPokerChipsStack(compact: true),
      ],
    );
  }


  void _openGameActionsSheet(
    BoardgameTableItem item, {
    required _GameSheetSource source,
    int? cubbyIndex,
  }) {
    final onTable = _tableGameIds.contains(item.id);
    final idx = cubbyIndex ?? _cubbyIndexOf(item.id);
    final isDesktop = MediaQuery.sizeOf(context).width >= 900;
    final meta =
        '${item.playersLabel} · ${item.durationLabel} · ${item.gamesPlayedLabel}';

    var openBoxAfterClose = false;

    Widget sheetBody(BuildContext sheetCtx) {
      Widget actionBtn({
        required String label,
        required IconData icon,
        required VoidCallback onPressed,
        bool primary = false,
        bool danger = false,
      }) {
        if (primary) {
          return FilledButton.icon(
            onPressed: onPressed,
            style: FilledButton.styleFrom(
              backgroundColor: _amber,
              foregroundColor: Colors.black,
              minimumSize: const Size.fromHeight(46),
            ),
            icon: Icon(icon, size: 18),
            label: Text(
              label,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          );
        }
        return OutlinedButton.icon(
          onPressed: onPressed,
          style: OutlinedButton.styleFrom(
            foregroundColor:
                danger ? const Color(0xFFF87171) : const Color(0xFFF4F4F5),
            side: BorderSide(
              color: danger
                  ? const Color(0xFFF87171).withValues(alpha: 0.45)
                  : Colors.white.withValues(alpha: 0.18),
            ),
            minimumSize: const Size.fromHeight(44),
          ),
          icon: Icon(icon, size: 17),
          label: Text(label),
        );
      }

      return Padding(
        padding: EdgeInsets.fromLTRB(20, 12, 20, 16 + MediaQuery.paddingOf(sheetCtx).bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                margin: const EdgeInsets.only(bottom: 14),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
            ),
            Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: SizedBox(
                    width: 64,
                    height: 64,
                    child: item.imageUrl != null && item.imageUrl!.isNotEmpty
                        ? BggNetworkImage(
                            url: item.imageUrl!,
                            fit: BoxFit.contain,
                            boxedCover: true,
                          )
                        : Container(
                            color: const Color(0xFF27272A),
                            alignment: Alignment.center,
                            child: const Icon(
                              Icons.casino_outlined,
                              color: Color(0xFFA1A1AA),
                            ),
                          ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Color(0xFFF4F4F5),
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        meta,
                        style: const TextStyle(
                          color: Color(0xFFA1A1AA),
                          fontSize: 12.5,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            if (source == _GameSheetSource.shelf) ...[
              actionBtn(
                label: onTable ? 'Retirer de la table' : 'Poser sur la table',
                icon: onTable
                    ? Icons.remove_circle_outline
                    : Icons.table_restaurant_rounded,
                primary: true,
                onPressed: () {
                  Navigator.pop(sheetCtx);
                  if (onTable) {
                    _returnGameToShelf(item.id, toast: 'Retiré de la table');
                  } else {
                    _dropGameOnTable(item.id);
                  }
                },
              ),
              const SizedBox(height: 8),
              actionBtn(
                label: 'Voir la fiche',
                icon: Icons.open_in_new_rounded,
                onPressed: () {
                  Navigator.pop(sheetCtx);
                  widget.onOpenGame(item);
                },
              ),
              const SizedBox(height: 8),
              actionBtn(
                label: 'Remplacer par…',
                icon: Icons.swap_horiz_rounded,
                onPressed: () {
                  Navigator.pop(sheetCtx);
                  if (idx != null && idx >= 0) {
                    _openCubbyPicker(idx, replaceId: item.id);
                  }
                },
              ),
              const SizedBox(height: 8),
              actionBtn(
                label: 'Déplacer vers…',
                icon: Icons.open_with_rounded,
                onPressed: () {
                  Navigator.pop(sheetCtx);
                  unawaited(_openRelocateSheet(item));
                },
              ),
              const SizedBox(height: 8),
              actionBtn(
                label: 'Retirer de la ludothèque',
                icon: Icons.delete_outline_rounded,
                danger: true,
                onPressed: () {
                  Navigator.pop(sheetCtx);
                  if (idx != null) {
                    _clearCubby(idx);
                    _showToast('Retiré de la ludothèque');
                  }
                },
              ),
            ] else ...[
              actionBtn(
                label: 'Ouvrir la boîte',
                icon: Icons.unarchive_outlined,
                primary: true,
                onPressed: () {
                  openBoxAfterClose = true;
                  Navigator.pop(sheetCtx);
                },
              ),
              const SizedBox(height: 8),
              actionBtn(
                label: 'Voir la fiche',
                icon: Icons.open_in_new_rounded,
                onPressed: () {
                  Navigator.pop(sheetCtx);
                  widget.onOpenGame(item);
                },
              ),
              const SizedBox(height: 8),
              actionBtn(
                label: 'Déplacer vers…',
                icon: Icons.open_with_rounded,
                onPressed: () {
                  Navigator.pop(sheetCtx);
                  unawaited(_openRelocateSheet(item));
                },
              ),
              const SizedBox(height: 8),
              actionBtn(
                label: 'Retirer de la table',
                icon: Icons.remove_circle_outline,
                danger: true,
                onPressed: () {
                  Navigator.pop(sheetCtx);
                  _returnGameToShelf(item.id, toast: 'Retiré de la table');
                },
              ),
            ],
          ],
        ),
      );
    }

    setState(() {
      _selectedGameId = item.id;
      _highlightedCubbyIndex =
          source == _GameSheetSource.shelf ? idx : null;
      if (source == _GameSheetSource.table) {
        _camera = BoardgameRoomCamera.table;
      }
    });

    if (isDesktop) {
      showDialog<void>(
        context: context,
        builder: (ctx) => Dialog(
          backgroundColor: const Color(0xFF1A1A1F),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: BorderSide(color: Colors.white.withValues(alpha: 0.12)),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 380),
            child: sheetBody(ctx),
          ),
        ),
      ).whenComplete(() {
        if (!mounted) return;
        if (openBoxAfterClose) {
          _openSelectedBox(item);
          return;
        }
        if (_isBoxOpen) return;
        setState(() {
          _selectedGameId = null;
          _highlightedCubbyIndex = null;
        });
      });
      return;
    }

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF1A1A1F),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: sheetBody,
    ).whenComplete(() {
      if (!mounted) return;
      if (openBoxAfterClose) {
        _openSelectedBox(item);
        return;
      }
      if (_isBoxOpen) return;
      setState(() {
        _selectedGameId = null;
        _highlightedCubbyIndex = null;
      });
    });
  }

  Widget _cameraPill({
    required IconData icon,
    required String label,
    required bool active,
    required VoidCallback onTap,
    bool compact = false,
    bool iconOnly = false,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: iconOnly ? 8 : (compact ? 8 : 11),
          vertical: compact ? 5 : 6,
        ),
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
            Icon(
              icon,
              size: compact ? 13 : 14,
              color: active ? _amber : const Color(0xFFD4D4D8),
            ),
            if (!iconOnly) ...[
              SizedBox(width: compact ? 4 : 6),
              Text(
                label,
                style: TextStyle(
                  color: active ? _amber : const Color(0xFFE4E4E7),
                  fontSize: compact ? 12 : 11.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildUShapedWoodenShelf(
    bool isDesktop, {
    bool ledgePlant = false,
  }) {
    final wood = _woodColors(_woodTheme);
    const isZoomed = true;
    const gap = 5.5;

    Widget wing({
      required List<int> indices,
      required int cols,
      required Alignment hinge,
      required double rotY,
      required bool hingeOnRight,
      required Size panelSize,
      required Key panelKey,
    }) {
      // La rotation 3D décale le dessin hors de la boîte de layout : sans
      // cette enveloppe, le bord visible de l’aile ne reçoit plus le pointeur.
      return _PerspectiveHitWing(
        hinge: hinge,
        rotY: rotY,
        panelSize: panelSize,
        child: Stack(
          fit: StackFit.expand,
          children: [
            KeyedSubtree(
              key: panelKey,
              child: _kallaxShelfPanel(
                indices: indices,
                cols: cols,
                wood: wood,
                isZoomed: isZoomed,
                gap: gap,
              ),
            ),
            // Ombre de charnière (bord intérieur → centre).
            Positioned(
              top: 0,
              bottom: 0,
              width: 18,
              left: hingeOnRight ? null : 0,
              right: hingeOnRight ? 0 : null,
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: hingeOnRight
                          ? Alignment.centerLeft
                          : Alignment.centerRight,
                      end: hingeOnRight
                          ? Alignment.centerRight
                          : Alignment.centerLeft,
                      colors: [
                        Colors.black.withValues(alpha: 0.0),
                        Colors.black.withValues(alpha: 0.28),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        // Cases carrées, ailes proches du centre, ensemble ~87 % de la largeur.
        const plank = 5.5;
        const outerPad = 7.0;
        final rows = _kallax.rows;
        final gap = (constraints.maxWidth * 0.02).clamp(18.0, 32.0);
        const fill = 0.87;
        final leftCols = _kallax.leftWingCols;
        final rightCols = _kallax.rightWingCols;
        final centerCols = _kallax.centerCols;

        double panelWidth(int cols, double cell) =>
            outerPad * 2 + cols * cell + plank * (cols - 1);
        double panelHeight(double cell) =>
            outerPad * 2 + rows * cell + plank * (rows - 1);

        Rect wingVisual(int cols, Alignment hinge, double rotY, double size) {
          return _PerspectiveHitWing.visualRect(
            Size(panelWidth(cols, size), panelHeight(size)),
            hinge,
            rotY,
          );
        }

        final showPlant = ledgePlant && _decor.hangingPlant;
        final maxAssemblyW = constraints.maxWidth * fill;

        bool fits(double size) {
          final leftVisual = leftCols > 0
              ? wingVisual(leftCols, Alignment.centerRight, -0.30, size)
              : Rect.zero;
          final rightVisual = rightCols > 0
              ? wingVisual(rightCols, Alignment.centerLeft, 0.30, size)
              : Rect.zero;
          final assemblyW = (leftCols > 0 ? leftVisual.width + gap : 0) +
              panelWidth(centerCols, size) +
              (rightCols > 0 ? gap + rightVisual.width : 0);
          if (assemblyW > maxAssemblyW) return false;
          final plantH = showPlant
              ? ((size * 0.62).clamp(48.0, 70.0)) * 1.25
              : 0.0;
          final topNeed = math.max(
            plantH,
            math.max(
              leftCols > 0 ? math.max(0.0, -leftVisual.top) : 0.0,
              rightCols > 0 ? math.max(0.0, -rightVisual.top) : 0.0,
            ),
          );
          final bottomNeed = math.max(
            panelHeight(size),
            math.max(
              leftCols > 0 ? leftVisual.bottom : 0.0,
              rightCols > 0 ? rightVisual.bottom : 0.0,
            ),
          );
          return topNeed + bottomNeed <= constraints.maxHeight;
        }

        var lo = 16.0;
        var hi = 240.0;
        for (var i = 0; i < 18; i++) {
          final mid = (lo + hi) / 2;
          if (fits(mid)) {
            lo = mid;
          } else {
            hi = mid;
          }
        }
        var cell = lo;

        var leftW = panelWidth(leftCols, cell);
        var rightW = panelWidth(rightCols, cell);
        var centerW = panelWidth(centerCols, cell);
        var height = panelHeight(cell);
        var leftVisual = leftCols > 0
            ? wingVisual(leftCols, Alignment.centerRight, -0.30, cell)
            : Rect.zero;
        var rightVisual = rightCols > 0
            ? wingVisual(rightCols, Alignment.centerLeft, 0.30, cell)
            : Rect.zero;
        var assemblyW = (leftCols > 0 ? leftVisual.width + gap : 0) +
            centerW +
            (rightCols > 0 ? gap + rightVisual.width : 0);
        if (assemblyW > constraints.maxWidth && assemblyW > 0) {
          cell *= constraints.maxWidth / assemblyW;
          leftW = panelWidth(leftCols, cell);
          rightW = panelWidth(rightCols, cell);
          centerW = panelWidth(centerCols, cell);
          height = panelHeight(cell);
          leftVisual = leftCols > 0
              ? wingVisual(leftCols, Alignment.centerRight, -0.30, cell)
              : Rect.zero;
          rightVisual = rightCols > 0
              ? wingVisual(rightCols, Alignment.centerLeft, 0.30, cell)
              : Rect.zero;
          assemblyW = (leftCols > 0 ? leftVisual.width + gap : 0) +
              centerW +
              (rightCols > 0 ? gap + rightVisual.width : 0);
        }
        final plantW = (cell * 0.62).clamp(48.0, 70.0);
        final plantH = plantW * 1.25;
        final assemblyLeft =
            ((constraints.maxWidth - assemblyW) / 2).clamp(0.0, constraints.maxWidth);
        final topOverflow = math.max(
          0.0,
          math.max(-leftVisual.top, -rightVisual.top),
        );
        final headroom = math.max(topOverflow, showPlant ? plantH : 0.0);
        final visualBottom = math.max(
          height,
          math.max(
            leftCols > 0 ? leftVisual.bottom : 0.0,
            rightCols > 0 ? rightVisual.bottom : 0.0,
          ),
        );
        final maxTop = math.max(headroom, constraints.maxHeight - visualBottom);
        final centeredTop = showPlant
            ? (constraints.maxHeight - height + plantH) / 2
            : (constraints.maxHeight - height) / 2;
        final panelTop = centeredTop.clamp(headroom, maxTop);

        final leftSlot = assemblyLeft;
        final centerSlot =
            assemblyLeft + (leftCols > 0 ? leftVisual.width + gap : 0);
        final rightSlot = centerSlot + centerW + (rightCols > 0 ? gap : 0);

        Widget placedWing({
          required double slotLeft,
          required double panelW,
          required List<int> indices,
          required int cols,
          required Alignment hinge,
          required double rotY,
          required bool hingeOnRight,
          required Key panelKey,
        }) {
          final panelSize = Size(panelW, height);
          final visual = _PerspectiveHitWing.visualRect(panelSize, hinge, rotY);
          return Positioned(
            left: slotLeft,
            top: panelTop + visual.top,
            width: visual.width,
            height: visual.height,
            child: wing(
              indices: indices,
              cols: cols,
              hinge: hinge,
              rotY: rotY,
              hingeOnRight: hingeOnRight,
              panelSize: panelSize,
              panelKey: panelKey,
            ),
          );
        }

        return Stack(
          key: ledgePlant ? const Key('shelf-u-layout') : null,
          clipBehavior: Clip.none,
          children: [
            if (leftCols > 0)
              placedWing(
                slotLeft: leftSlot,
                panelW: leftW,
                indices: _kallax.leftIndices,
                cols: leftCols,
                hinge: Alignment.centerRight,
                rotY: -0.30,
                hingeOnRight: true,
                panelKey: const Key('shelf-panel-left'),
              ),
            Positioned(
              left: centerSlot,
              top: panelTop,
              width: centerW,
              height: height,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned.fill(
                    child: KeyedSubtree(
                      key: const Key('shelf-panel-center'),
                      child: _kallaxShelfPanel(
                        indices: _kallax.centerIndices,
                        cols: centerCols,
                        wood: wood,
                        isZoomed: isZoomed,
                        gap: plank,
                      ),
                    ),
                  ),
                  if (showPlant)
                    Positioned(
                      left: 0,
                      right: 0,
                      top: -plantH + 1,
                      height: plantH,
                      child: BoardgameLedgePlant(
                        key: const Key('shelf-ledge-plant'),
                        ledgeWidth: centerW,
                        height: plantH,
                        plantWidth: plantW,
                        usePositioned: false,
                        slideMin: 0.06,
                        slideMax: 0.94,
                        contactShadow: true,
                        prefsKey: BoardgameLedgePlant.prefsKeyDefault,
                        soundEnabled: _soundEnabled,
                        onChomp: () {
                          _sound.playClick(softCrackle: true);
                          _showToast('🌱 Miam !');
                        },
                      ),
                    ),
                ],
              ),
            ),
            if (rightCols > 0)
              placedWing(
                slotLeft: rightSlot,
                panelW: rightW,
                indices: _kallax.rightIndices,
                cols: rightCols,
                hinge: Alignment.centerLeft,
                rotY: 0.30,
                hingeOnRight: false,
                panelKey: const Key('shelf-panel-right'),
              ),
          ],
        );
      },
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
    final kWood = KallaxWoodColors.fromRgb(
      frameLight: wood.frameLight,
      frameDark: wood.frameDark,
      back: wood.back,
    );
    return KallaxSquareGrid(
      cols: cols,
      rows: _kallax.rows,
      wood: kWood,
      plank: gap.clamp(4.0, 7.0),
      outerPad: isZoomed ? 7 : 5,
      outerRadius: 4,
      cellBuilder: (context, r, c) {
        final idx = r * cols + c;
        if (idx >= indices.length) return const SizedBox.shrink();
        return _buildShelfCubby(indices[idx], wood, isZoomed);
      },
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
    final kWood = KallaxWoodColors.fromRgb(
      frameLight: wood.frameLight,
      frameDark: wood.frameDark,
      back: wood.back,
    );

    return DragTarget<String>(
      key: Key('shelf-cubby-$cubbyIndex'),
      onAcceptWithDetails: (d) => _moveGameToCubby(d.data, cubbyIndex),
      builder: (context, candidates, _) {
        final isHot = candidates.isNotEmpty;
        final highlighted = _highlightedCubbyIndex == cubbyIndex;
        return KallaxNiche(
          wood: kWood,
          highlighted: highlighted,
          hot: isHot,
          highlightColor: highlighted
              ? _amber.withValues(
                  alpha: 0.55 + 0.35 * math.sin(_cubbyPulse),
                )
              : _amber,
          child: items.isEmpty
              ? GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    if (_handleRelocateTap(cubbyIndex)) return;
                    _openCubbyPicker(cubbyIndex);
                  },
                  child: Center(
                    child: Icon(
                      Icons.add_rounded,
                      size: 22,
                      color: Colors.white.withValues(alpha: 0.22),
                    ),
                  ),
                )
              : Align(
                  alignment: Alignment.bottomCenter,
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
      cursor: SystemMouseCursors.grab,
      child: Tooltip(
        message: _stageIsMobile
            ? '${item.title}\nAppui long : glisser vers une autre case'
            : '${item.title}\nGlisser vers une autre case',
        waitDuration: const Duration(milliseconds: 420),
        child: _shelfItemDraggable(
            gameId: item.id,
            feedback: Material(
              color: Colors.transparent,
              elevation: 8,
              child: SizedBox(
                width: 78,
                height: 78,
                child: Opacity(
                  opacity: 0.92,
                  child: _shelfFaceArt(item, edgeBg),
                ),
              ),
            ),
            childWhenDragging: Opacity(
              opacity: 0.22,
              child: _shelfFaceArt(item, edgeBg),
            ),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {
                if (_handleRelocateTap(cubbyIndex)) return;
                HapticFeedback.selectionClick();
                _openGameActionsSheet(
                  item,
                  source: _GameSheetSource.shelf,
                  cubbyIndex: cubbyIndex,
                );
              },
              child: AnimatedScale(
              duration: const Duration(milliseconds: 140),
              scale: _selectedGameId == item.id ? 1.03 : 1.0,
              child: Align(
                alignment: Alignment.bottomCenter,
                child: FractionallySizedBox(
                  widthFactor: 0.92,
                  heightFactor: 0.92,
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
                            borderRadius: BorderRadius.circular(3),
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
                            borderRadius: BorderRadius.circular(3),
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
                            borderRadius: BorderRadius.circular(3),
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
      ),
    );
  }

  Widget _shelfFaceArt(BoardgameTableItem item, Color edgeBg) {
    final url = item.imageUrl;
    if (url == null || url.isEmpty) {
      return ColoredBox(color: edgeBg);
    }
    // Cases carrées : cover bien cadré, léger fond bois via edgeBg.
    return ColoredBox(
      color: edgeBg,
      child: BggNetworkImage(
        url: url,
        fit: BoxFit.contain,
        boxedCover: true,
        compact: true,
        cacheWidth: 220,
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
      child: _shelfItemDraggable(
        gameId: item.id,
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
          onTap: () {
            if (_handleRelocateTap(cubbyIndex)) return;
            HapticFeedback.selectionClick();
            _openGameActionsSheet(
              item,
              source: _GameSheetSource.shelf,
              cubbyIndex: cubbyIndex,
            );
          },
          child: visual,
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
      final hasCollection = widget.items.isNotEmpty;
      return Text(
        hasCollection
            ? 'Glisse un jeu depuis la ludothèque ou clique sur « + Sur la table »'
            : 'Ajoute des jeux à ta collection pour les voir sur la table',
        textAlign: TextAlign.center,
        style: const TextStyle(color: Color(0xFFA1A1AA)),
      );
    }

    if (_tableMode == TableLayoutMode.neat) {
      return _buildNeatTable(stageWidth, isDesktop, tableItems);
    }

    final isMobile = stageWidth < 640;
    final fanItems = isMobile ? _tableDicePool : tableItems;
    final cardW = isDesktop ? 132.0 : (isMobile ? 86.0 : 100.0);
    final cardH = cardW * 1.06;
    final spread = isDesktop ? 74.0 : (isMobile ? 38.0 : 50.0);

    return AnimatedBuilder(
      animation: _shuffleCtrl,
      builder: (context, _) {
        final shuffleT = Curves.easeInOutCubic.transform(_shuffleCtrl.value);
        final count = fanItems.length;
        final mid = (count - 1) / 2.0;

        final order = List.generate(count, (i) => i);
        if (_hoveredCardIndex != null && _hoveredCardIndex! < count) {
          order.remove(_hoveredCardIndex);
          order.add(_hoveredCardIndex!);
        }
        final selIdx = fanItems.indexWhere((e) => e.id == _selectedGameId);
        if (selIdx != -1) {
          order.remove(selIdx);
          order.add(selIdx);
        }

        return SizedBox(
          width: stageWidth,
          height: cardH + (isMobile ? 72 : 110),
          child: Stack(
            alignment: Alignment.center,
            clipBehavior: Clip.none,
            children: order.map((i) {
              final item = fanItems[i];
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
                // Décalage haut : coins tasse / bougie libres.
                top: (isMobile ? 56 : 64) + targetY,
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
                      key: Key('table-game-${item.id}'),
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
                          _openGameActionsSheet(
                            item,
                            source: _GameSheetSource.table,
                          );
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
    int cacheWidth = 340,
    bool lightShadow = false,
  }) {
    // Cover-fit jackets don't need edge-tint extraction.
    if (_tableCardStyle != TableCardStyle.realCovers) {
      _ensureDominantColor(item);
    }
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
      cacheWidth: cacheWidth,
      lightShadow: lightShadow,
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

  Widget _buildNeatTable(
    double stageWidth,
    bool isDesktop,
    List<BoardgameTableItem> tableItems,
  ) {
    // Mode Rangé : grille propre centrée (plus de pan / chute libre).
    final isMobile = stageWidth < 640;
    // Aligner la grille sur le pool du dé (mobile ≤6).
    final items = isMobile
        ? _tableDicePool
        : tableItems.take(_maxTableBoxes).toList();
    final baseW = isDesktop ? 112.0 : (isMobile ? 78.0 : 90.0);
    final n = items.length;
    // Mobile: grille 3×2 ; sinon 1 rangée (≤5) / 2 rangées.
    final rows = isMobile ? (n <= 3 ? 1 : 2) : (n <= 5 ? 1 : 2);
    final topCount = isMobile
        ? (rows == 1 ? n : math.min(3, n))
        : (rows == 1 ? n : (n + 1) ~/ 2);
    final bottomCount = n - topCount;
    final gap = isDesktop ? 18.0 : (isMobile ? 10.0 : 12.0);

    Widget box(BoardgameTableItem item) {
      final face = _buildTableBox3D(
        item,
        width: baseW,
        isHovered: _selectedGameId == item.id,
        lightShadow: isMobile,
        cacheWidth: isMobile ? 280 : 340,
      );
      return _shelfItemDraggable(
        gameId: item.id,
        feedback: Material(
          color: Colors.transparent,
          child: SizedBox(
            width: baseW * 0.9,
            height: baseW * 0.95,
            child: _buildTableBox3D(
              item,
              width: baseW * 0.9,
              isHovered: true,
            ),
          ),
        ),
        childWhenDragging: Opacity(opacity: 0.25, child: face),
        child: GestureDetector(
          key: Key('table-game-${item.id}'),
          onTap: () {
            HapticFeedback.selectionClick();
            _sound.playCardRustle();
            _openGameActionsSheet(
              item,
              source: _GameSheetSource.table,
            );
          },
          child: MouseRegion(
            cursor: SystemMouseCursors.grab,
            child: face,
          ),
        ),
      );
    }

    Widget buildRow(List<BoardgameTableItem> items) {
      return Row(
        mainAxisAlignment: MainAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0) SizedBox(width: gap),
            box(items[i]),
          ],
        ],
      );
    }

    // Padding haut : laisse libres les coins tasse / bougie.
    return Padding(
      padding: EdgeInsets.only(top: isMobile ? 36 : 48),
      child: SizedBox(
        width: stageWidth,
        height: baseW * 1.05 * rows + (rows > 1 ? 28 : 0) + 48,
        child: AnimatedBuilder(
          animation: _shuffleCtrl,
          builder: (context, _) {
            final t = Curves.easeOutCubic.transform(_shuffleCtrl.value);
            return Opacity(
              opacity: 1 - t * 0.35,
              child: Transform.translate(
                offset: Offset(0, t * -12),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    buildRow(items.take(topCount).toList()),
                    if (bottomCount > 0) ...[
                      SizedBox(height: isMobile ? 14 : 22),
                      buildRow(items.skip(topCount).toList()),
                    ],
                  ],
                ),
              ),
            );
          },
        ),
      ),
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
                      '${item.gamesPlayedLabel}${item.rating != null ? ' · ★ ${item.rating!.toStringAsFixed(1)}' : ''}',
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
    const anchorX = 26.0;
    return ListenableBuilder(
      listenable: _fx,
      builder: (context, _) {
        final pomY = _fx.cordLength.clamp(58.0, 165.0);
        return SizedBox(
          width: 52,
          height: (pomY + 28).clamp(90.0, 200.0),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned.fill(
                child: IgnorePointer(
                  child: CustomPaint(
                    painter: _LampCordPainter(
                      anchorX: anchorX,
                      angle: _fx.cordAngle,
                      length: _fx.cordLength,
                      lampOn: _fx.lampOn,
                      candleMode: _fx.tavernCandleMode,
                    ),
                  ),
                ),
              ),
              Positioned(
                left: 0,
                right: 0,
                top: (pomY - 32).clamp(0.0, 160.0),
                height: 64,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    _fx.impulseOnTap();
                    _ensurePhysicsRunning();
                    _triggerLampToggle();
                  },
                  // Un seul recognizer pan : gauche/droite (angle) + haut/bas (longueur).
                  // (onVerticalDrag volait l’arène et bloquait le balancement L/R.)
                  onPanStart: (_) {
                    _fx.setDragging(true);
                    _triggeredOnCurrentDrag = false;
                    _ensurePhysicsRunning();
                  },
                  onPanUpdate: (details) {
                    final localDy = details.localPosition.dy +
                        (pomY - 28).clamp(0.0, 160.0);
                    final dx = details.localPosition.dx - anchorX;
                    final dy = localDy.clamp(30.0, 175.0);
                    final angle = math.atan2(dx, dy).clamp(-0.95, 0.95);
                    final length =
                        math.sqrt(dx * dx + dy * dy).clamp(58.0, 165.0);
                    _fx.applyDrag(angle: angle, length: length);
                    if (length > BoardgameRoomFx.restLength + 28 &&
                        !_triggeredOnCurrentDrag) {
                      _triggeredOnCurrentDrag = true;
                      _triggerLampToggle();
                    }
                  },
                  onPanEnd: (details) {
                    _fx.setDragging(false);
                    _fx.applyPanEndVelocity(
                      details.velocity.pixelsPerSecond.dx,
                    );
                    _ensurePhysicsRunning();
                  },
                  child: const MouseRegion(
                    cursor: SystemMouseCursors.grab,
                    child: SizedBox.expand(),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildDice3D({double size = 56}) {
    return AnimatedBuilder(
      animation: Listenable.merge([_diceHoldCtrl, _diceCtrl]),
      builder: (context, _) {
        return BoardgameTrueDice3D(
          animation: _diceCtrl,
          holdProgress: _diceHoldCtrl.value,
          sides: _diceSides,
          face: _diceDisplayFace,
          rollingFace: _diceRollingFace?.clamp(1, _diceSides).toInt(),
          dieSize: size,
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

  Widget _buildRulebookButton({
    Size size = const Size(52, 58),
    double fontSize = 11,
  }) {
    return GestureDetector(
      onTap: _openRulebookDialog,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CustomPaint(
              size: size,
              painter: _RulebookPainter(),
            ),
            const SizedBox(height: 4),
            Text(
              'Règles',
              style: TextStyle(
                color: const Color(0xFFA1A1AA),
                fontSize: fontSize,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPokerChipsStack({bool compact = false}) {
    final activeChip = _chips[_activeChipIndex];
    final chipSize = compact ? 34.0 : 54.0;
    final step = compact ? 24.0 : 42.0;
    final stackW = compact ? 108.0 : 196.0;
    final stackH = compact ? 44.0 : 74.0;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: stackW,
          height: stackH,
          child: Stack(
            alignment: Alignment.center,
            children: List.generate(_chips.length, (i) {
              final chip = _chips[i];
              final isActive = i == _activeChipIndex;
              return Positioned(
                left: i * step,
                top: isActive ? 0 : (compact ? 6.0 : 10.0),
                child: GestureDetector(
                  key: Key('poker-chip-${chip.filter.name}'),
                  onTap: () => _onTapPokerChip(i),
                  child: MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: AnimatedScale(
                      duration: const Duration(milliseconds: 180),
                      scale: isActive ? 1.08 : 0.96,
                      child: CustomPaint(
                        size: Size(chipSize, chipSize),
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
        if (!compact) ...[
          const SizedBox(height: 4),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(
              color: activeChip.color.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(999),
              border:
                  Border.all(color: activeChip.color.withValues(alpha: 0.45)),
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
      ],
    );
  }

  Widget _buildQuickAccessGrid(bool isDesktop, {bool isMobile = false}) {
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
      mainAxisSpacing: isMobile ? 8 : 10,
      crossAxisSpacing: isMobile ? 8 : 10,
      childAspectRatio: isMobile ? 2.55 : 2.35,
      children: tiles
          .map((t) => _buildAccessCard(t, compact: isMobile))
          .toList(),
    );
  }

  Widget _buildAccessCard(_AccessCardData data, {bool compact = false}) {
    return InkWell(
      onTap: data.onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 10 : 14,
          vertical: compact ? 10 : 14,
        ),
        decoration: BoxDecoration(
          color: _cardDark,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
        ),
        child: Row(
          children: [
            Container(
              width: compact ? 34 : 40,
              height: compact ? 34 : 40,
              decoration: BoxDecoration(
                color: data.accent.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(11),
                border: Border.all(color: data.accent.withValues(alpha: 0.28)),
              ),
              child: Icon(
                data.icon,
                color: data.accent,
                size: compact ? 17 : 20,
              ),
            ),
            SizedBox(width: compact ? 8 : 12),
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      data.title,
                      maxLines: 1,
                      softWrap: false,
                      style: TextStyle(
                        color: const Color(0xFFF4F4F5),
                        fontSize: compact ? 13 : 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      data.subtitle,
                      maxLines: 1,
                      softWrap: false,
                      style: TextStyle(
                        color: const Color(0xFF9CA3AF),
                        fontSize: compact ? 11 : 12,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatsBar({bool isMobile = false}) {
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: isMobile ? 10 : 14,
        vertical: 10,
      ),
      decoration: BoxDecoration(
        color: const Color(0xFF16161B),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white.withValues(alpha: 0.06)),
      ),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: isMobile ? 10 : 14,
        runSpacing: 8,
        children: [
          Wrap(
            spacing: isMobile ? 10 : 14,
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
              if (!isMobile) ...[
                const SizedBox(width: 6),
                const Text(
                  'Appui long dé = Doigt',
                  style: TextStyle(color: Color(0xFF71717A), fontSize: 11),
                ),
              ],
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
        Rect.fromCenter(center: Offset(anchorX, 4), width: 24, height: 9),
        const Radius.circular(4),
      ),
      Paint()..color = const Color(0xFF52525B),
    );

    // Halo sombre derrière le fil pour le lire sur le bois.
    canvas.drawLine(
      anchor,
      knob,
      Paint()
        ..color = const Color(0xFF09090B).withValues(alpha: 0.55)
        ..strokeWidth = 4.2
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawLine(
      anchor,
      knob,
      Paint()
        ..color = const Color(0xFFF4F4F5).withValues(alpha: 0.92)
        ..strokeWidth = 2.4
        ..strokeCap = StrokeCap.round,
    );

    final accent =
        candleMode ? const Color(0xFFFF7A00) : const Color(0xFFF59E0B);

    if (lampOn) {
      final glowR = 22.0;
      final glowRect = Rect.fromCircle(center: knob, radius: glowR);
      canvas.drawCircle(
        knob,
        glowR,
        Paint()
          ..shader = RadialGradient(
            colors: [
              accent.withValues(alpha: 0.42),
              accent.withValues(alpha: 0.0),
            ],
          ).createShader(glowRect),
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

    final shadowRect = Rect.fromCircle(
      center: center.translate(0, 5),
      radius: r * 1.05,
    );
    canvas.drawOval(
      shadowRect,
      Paint()
        ..shader = RadialGradient(
          colors: [
            Colors.black.withValues(alpha: 0.45),
            Colors.transparent,
          ],
        ).createShader(shadowRect),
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

    final shadowRect = Rect.fromLTWH(
      2,
      size.height * 0.55,
      size.width - 4,
      size.height * 0.4,
    );
    canvas.drawOval(
      shadowRect,
      Paint()
        ..shader = RadialGradient(
          colors: [
            Colors.black.withValues(alpha: 0.4),
            Colors.transparent,
          ],
        ).createShader(shadowRect),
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

/// Aile Kallax en perspective dont la zone cliquable couvre le dessin tourné.
class _PerspectiveHitWing extends SingleChildRenderObjectWidget {
  const _PerspectiveHitWing({
    required this.hinge,
    required this.rotY,
    required this.panelSize,
    required super.child,
  });

  final Alignment hinge;
  final double rotY;
  final Size panelSize;

  static Matrix4 transformFor(Size size, Alignment hinge, double rotY) {
    final matrix = Matrix4.identity()
      ..setEntry(3, 2, 0.0018)
      ..rotateY(rotY);
    final origin = hinge.alongSize(size);
    return Matrix4.identity()
      ..translateByDouble(origin.dx, origin.dy, 0, 1)
      ..multiply(matrix)
      ..translateByDouble(-origin.dx, -origin.dy, 0, 1);
  }

  static Rect visualRect(Size size, Alignment hinge, double rotY) {
    final matrix = transformFor(size, hinge, rotY);
    final corners = <Offset>[
      MatrixUtils.transformPoint(matrix, Offset.zero),
      MatrixUtils.transformPoint(matrix, Offset(size.width, 0)),
      MatrixUtils.transformPoint(matrix, Offset(0, size.height)),
      MatrixUtils.transformPoint(matrix, Offset(size.width, size.height)),
    ];
    var left = corners.first.dx;
    var right = corners.first.dx;
    var top = corners.first.dy;
    var bottom = corners.first.dy;
    for (final corner in corners.skip(1)) {
      left = math.min(left, corner.dx);
      right = math.max(right, corner.dx);
      top = math.min(top, corner.dy);
      bottom = math.max(bottom, corner.dy);
    }
    return Rect.fromLTRB(left, top, right, bottom);
  }

  @override
  RenderObject createRenderObject(BuildContext context) {
    return _RenderPerspectiveHitWing(
      hinge: hinge,
      rotY: rotY,
      panelSize: panelSize,
    );
  }

  @override
  void updateRenderObject(
    BuildContext context,
    covariant _RenderPerspectiveHitWing renderObject,
  ) {
    renderObject
      ..hinge = hinge
      ..rotY = rotY
      ..panelSize = panelSize;
  }
}

class _RenderPerspectiveHitWing extends RenderBox
    with RenderObjectWithChildMixin<RenderBox> {
  _RenderPerspectiveHitWing({
    required Alignment hinge,
    required double rotY,
    required Size panelSize,
  })  : _hinge = hinge,
        _rotY = rotY,
        _panelSize = panelSize;

  Alignment _hinge;
  Alignment get hinge => _hinge;
  set hinge(Alignment value) {
    if (_hinge == value) return;
    _hinge = value;
    markNeedsLayout();
  }

  double _rotY;
  double get rotY => _rotY;
  set rotY(double value) {
    if (_rotY == value) return;
    _rotY = value;
    markNeedsLayout();
  }

  Size _panelSize;
  Size get panelSize => _panelSize;
  set panelSize(Size value) {
    if (_panelSize == value) return;
    _panelSize = value;
    markNeedsLayout();
  }

  Rect _visual = Rect.zero;

  Matrix4 get _matrix {
    final childSize = child?.size ?? Size.zero;
    return _PerspectiveHitWing.transformFor(childSize, hinge, rotY);
  }

  Offset get _childOffset => Offset(-_visual.left, -_visual.top);

  @override
  void performLayout() {
    child!.layout(
      BoxConstraints.tight(panelSize),
      parentUsesSize: true,
    );
    _visual = _PerspectiveHitWing.visualRect(child!.size, hinge, rotY);
    size = constraints.constrain(Size(_visual.width, _visual.height));
  }

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) {
    if (!size.contains(position)) return false;
    if (hitTestChildren(result, position: position)) {
      result.add(BoxHitTestEntry(this, position));
      return true;
    }
    return false;
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    final child = this.child;
    if (child == null) return false;
    final local = position - _childOffset;
    return result.addWithPaintTransform(
      transform: _matrix,
      position: local,
      hitTest: (result, position) => child.hitTest(result, position: position),
    );
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final child = this.child;
    if (child == null) return;
    context.pushTransform(
      needsCompositing,
      offset + _childOffset,
      _matrix,
      (context, offset) => context.paintChild(child, offset),
    );
  }

  @override
  void applyPaintTransform(RenderBox child, Matrix4 transform) {
    final shift = _childOffset;
    transform.translateByDouble(shift.dx, shift.dy, 0, 1);
    transform.multiply(_matrix);
  }

  @override
  double? computeDistanceToActualBaseline(TextBaseline baseline) {
    return child?.getDistanceToActualBaseline(baseline);
  }
}


