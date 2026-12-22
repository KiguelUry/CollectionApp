import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../models/collection_category.dart';
import '../../models/collection_item.dart';
import '../../services/collection_refresh.dart';
import '../../services/global_play_history_service.dart';
import '../../services/inventory_service.dart';
import '../../utils/collection_pick_dedupe.dart';
import '../../widgets/boardgame_room_hero.dart';
import '../../widgets/category_hub_header.dart';
import '../finger_team_pick_screen.dart';
import '../global_play_history_screen.dart';
import '../home_screen.dart';
import '../item_detail_screen.dart';
import '../loans_screen.dart';
import 'boardgame_discover_screen.dart';
import 'bgg_catalog_grid_screen.dart';

/// Même enveloppe largeur/marges que [BoardgameRoomHero] (alignement desktop).
double _roomContentMaxWidth(double avail) =>
    avail >= 900 ? math.min(1640.0, avail * 0.94) : double.infinity;

EdgeInsets _roomContentPadding(double avail) => EdgeInsets.fromLTRB(
      avail >= 900 ? 10 : (avail < 640 ? 10 : 16),
      8,
      avail >= 900 ? 10 : (avail < 640 ? 10 : 16),
      28,
    );

/// Hub jeux de société — Ludothèque Interactive Paloma.
class BoardgameCollectionScreen extends StatefulWidget {
  const BoardgameCollectionScreen({
    super.key,
    this.initialShelfView = false,
  });

  /// Ouvre directement la Vue Ludothèque (ex. bouton Personnaliser du profil).
  final bool initialShelfView;

  @override
  State<BoardgameCollectionScreen> createState() =>
      _BoardgameCollectionScreenState();
}

class _BoardgameCollectionScreenState extends State<BoardgameCollectionScreen> {
  static final _accent = Colors.deepOrange.shade700;

  List<CollectionItem> _owned = [];
  List<CollectionItem> _wishlist = [];
  List<GlobalPlayHistoryEntry> _recentPlays = [];
  bool _loading = true;
  bool _collectionFetchSucceeded = false;

  @override
  void initState() {
    super.initState();
    CollectionRefresh.instance.addListener(_reloadFromRefresh);
    _load();
  }

  @override
  void dispose() {
    CollectionRefresh.instance.removeListener(_reloadFromRefresh);
    super.dispose();
  }

  void _reloadFromRefresh() {
    _load(force: true);
  }

  Future<void> _load({bool force = false}) async {
    setState(() => _loading = true);
    try {
      final rows = await InventoryService().fetchRows(
        force: force,
        category: CollectionCategory.boardgame.dbValue,
      );
      final all = rows.map(CollectionItem.fromJson).toList();
      // Même périmètre que la collection : possédé, quantité > 0, perso ou groupe.
      final owned = boardgameLudothequeItems(all);
      final wish = all.where((i) => i.isWishlist && !i.isSold).toList();
      List<GlobalPlayHistoryEntry> recent = [];
      try {
        final entries = await GlobalPlayHistoryService().loadAllEntries();
        recent = entries.take(3).toList();
      } catch (_) {}
      if (!mounted) return;
      setState(() {
        _owned = owned;
        _wishlist = wish;
        _recentPlays = recent;
        _loading = false;
        _collectionFetchSucceeded = true;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _loading = false;
          _collectionFetchSucceeded = false;
        });
      }
    }
  }

  List<BoardgameTableItem> get _tableItems => [
        for (final i in _owned)
          BoardgameTableItem(
            id: i.id,
            title: i.title,
            imageUrl: i.imageUrl,
            bggId: int.tryParse(i.metadata?['bgg_id']?.toString() ?? ''),
            minPlayers: i.minPlayers,
            maxPlayers: i.maxPlayers,
            playingTime: i.playingTime,
            gamesPlayed: i.gamesPlayed ?? 0,
            rating: i.rating,
            isFavorite: i.isFavorite,
            isLoaned: i.isOnLoan,
            loanedTo: i.loanedToName,
            isExpansion: i.isExpansion,
          ),
      ];

  int get _baseCount => _owned.where((i) => !i.isExpansion).length;
  int get _expCount => _owned.where((i) => i.isExpansion).length;
  int get _favCount => _owned.where((i) => i.isFavorite).length;
  int get _playsSum =>
      _owned.fold<int>(0, (a, i) => a + (i.gamesPlayed ?? 0));
  int get _loanCount => _owned.where((i) => i.isOnLoan).length;

  void _openHome({String? screenTitle, bool openWishlist = false}) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (ctx) => HomeScreen(
          category: CollectionCategory.boardgame,
          screenTitle: screenTitle ??
              (openWishlist ? 'Wishlist jeux' : 'Tous les jeux'),
          initialWishlistTab: openWishlist,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF121214),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          CategoryHubHeader(
            title: 'Jeux de société',
            accentColor: _accent,
            alwaysShowNavigation: true,
          ),
          Expanded(
            child: _loading && _owned.isEmpty
                ? const Center(
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : RefreshIndicator(
                    onRefresh: () => _load(force: true),
                    child: ListView(
                      padding: EdgeInsets.zero,
                      children: [
                        BoardgameRoomHero(
                          items: _tableItems,
                          collectionFetchSucceeded: _collectionFetchSucceeded,
                          initialCamera: widget.initialShelfView
                              ? BoardgameRoomCamera.shelf
                              : BoardgameRoomCamera.shelf,
                          totalGamesCount: _owned.length,
                          baseGamesCount: _baseCount,
                          expansionsCount: _expCount,
                          wishlistCount: _wishlist.length,
                          favoritesCount: _favCount,
                          totalPlaysCount: _playsSum,
                          loanedCount: _loanCount,
                          onOpenGame: (item) {
                            CollectionItem? full;
                            for (final o in _owned) {
                              if (o.id == item.id) {
                                full = o;
                                break;
                              }
                            }
                            if (full == null) return;
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => ItemDetailScreen(item: full!),
                              ),
                            );
                          },
                          onOpenCollection: () =>
                              _openHome(screenTitle: 'Tous les jeux'),
                          onOpenWishlist: () => _openHome(
                            openWishlist: true,
                            screenTitle: 'Wishlist jeux',
                          ),
                          onOpenDiscover: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) =>
                                  BoardgameDiscoverScreen(owned: _owned),
                            ),
                          ),
                          onOpenPlays: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => const GlobalPlayHistoryScreen(),
                            ),
                          ),
                          onOpenSearch: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => const BggCatalogGridScreen(
                                source: BggCatalogSource.search,
                                title: 'Chercher un jeu',
                              ),
                            ),
                          ),
                          onOpenLoans: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => const LoansScreen(),
                            ),
                          ),
                          onOpenFingerPick: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => const FingerTeamPickScreen(),
                            ),
                          ),
                        ),
                        _buildBentoSection(context),
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  List<CollectionItem> get _unplayedSoon =>
      _owned.where((i) => (i.gamesPlayed ?? 0) == 0).take(3).toList();

  List<CollectionItem> get _favoritesPreview =>
      _owned.where((i) => i.isFavorite).take(3).toList();

  List<CollectionItem> get _loansPreview =>
      _owned.where((i) => i.isOnLoan).take(3).toList();

  String? _playersSubtitle(CollectionItem item) {
    final min = item.minPlayers;
    final max = item.maxPlayers;
    if (min == null && max == null) return null;
    if (min != null && max != null && min != max) return '$min–$max joueurs';
    return '${min ?? max} joueurs';
  }

  Widget _buildBentoSection(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final isDesktop = width >= 900;
    final isMobile = width < 640;
    final maxW = _roomContentMaxWidth(width);

    final thirdTitle = _loanCount > 0 ? 'Prêts' : 'Coups de cœur';
    final thirdItems =
        _loanCount > 0 ? _loansPreview : _favoritesPreview;
    final thirdEmpty = _loanCount > 0
        ? 'Aucun prêt en cours'
        : 'Aucun favori pour l’instant';

    final cards = [
      _BentoCard(
        title: 'Dernières parties',
        emptyLabel: 'Pas encore de parties',
        onSeeAll: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const GlobalPlayHistoryScreen()),
        ),
        children: [
          for (final e in _recentPlays)
            _BentoRow(
              title: e.title,
              subtitle: DateFormat('dd/MM/yyyy').format(e.session.date),
              onTap: e.itemId == null
                  ? null
                  : () {
                      CollectionItem? full;
                      for (final o in _owned) {
                        if (o.id == e.itemId) {
                          full = o;
                          break;
                        }
                      }
                      if (full == null) return;
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => ItemDetailScreen(item: full!),
                        ),
                      );
                    },
            ),
        ],
      ),
      _BentoCard(
        title: 'À sortir bientôt',
        emptyLabel: 'Tous vos jeux ont été sortis',
        onSeeAll: () => _openHome(screenTitle: 'Tous les jeux'),
        children: [
          for (final item in _unplayedSoon)
            _BentoRow(
              title: item.title,
              subtitle: _playersSubtitle(item) ?? 'Jamais joué',
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => ItemDetailScreen(item: item)),
              ),
            ),
        ],
      ),
      _BentoCard(
        title: thirdTitle,
        emptyLabel: thirdEmpty,
        onSeeAll: () => Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => _loanCount > 0
                ? const LoansScreen()
                : HomeScreen(
                    category: CollectionCategory.boardgame,
                    screenTitle: 'Favoris',
                  ),
          ),
        ),
        children: [
          for (final item in thirdItems)
            _BentoRow(
              title: item.title,
              subtitle: _loanCount > 0
                  ? (item.loanedToName ?? 'En prêt')
                  : (_playersSubtitle(item) ?? 'Favori'),
              onTap: () {
                if (_loanCount > 0) {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const LoansScreen()),
                  );
                  return;
                }
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => ItemDetailScreen(item: item),
                  ),
                );
              },
            ),
        ],
      ),
    ];

    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxW),
        child: Padding(
          padding: _roomContentPadding(width),
          child: isDesktop
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (var i = 0; i < cards.length; i++) ...[
                      if (i > 0) const SizedBox(width: 14),
                      Expanded(child: cards[i]),
                    ],
                  ],
                )
              : Column(
                  children: [
                    for (var i = 0; i < cards.length; i++) ...[
                      if (i > 0) SizedBox(height: isMobile ? 10 : 12),
                      cards[i],
                    ],
                  ],
                ),
        ),
      ),
    );
  }
}

class _BentoCard extends StatelessWidget {
  const _BentoCard({
    required this.title,
    required this.emptyLabel,
    required this.onSeeAll,
    required this.children,
  });

  final String title;
  final String emptyLabel;
  final VoidCallback onSeeAll;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0xFF1A1A1F),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 10, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(
                      color: Color(0xFFF4F4F5),
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: onSeeAll,
                  style: TextButton.styleFrom(
                    foregroundColor: const Color(0xFFF59E0B),
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: const Text(
                    'Tout voir',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            if (children.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Text(
                  emptyLabel,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.45),
                    fontSize: 12.5,
                  ),
                ),
              )
            else
              ...children,
          ],
        ),
      ),
    );
  }
}

class _BentoRow extends StatelessWidget {
  const _BentoRow({
    required this.title,
    required this.subtitle,
    this.onTap,
  });

  final String title;
  final String subtitle;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 2),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Color(0xFFF4F4F5),
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              subtitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.45),
                fontSize: 11.5,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
