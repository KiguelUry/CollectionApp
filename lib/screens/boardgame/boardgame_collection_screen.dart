import 'package:flutter/material.dart';

import '../../models/collection_category.dart';
import '../../models/collection_item.dart';
import '../../services/inventory_service.dart';
import '../../widgets/boardgame_room_hero.dart';
import '../../widgets/category_hub_header.dart';
import '../finger_team_pick_screen.dart';
import '../global_play_history_screen.dart';
import '../home_screen.dart';
import '../item_detail_screen.dart';
import '../loans_screen.dart';
import 'boardgame_discover_screen.dart';
import 'bgg_catalog_grid_screen.dart';

/// Hub jeux de société — Ludothèque Interactive Paloma.
class BoardgameCollectionScreen extends StatefulWidget {
  const BoardgameCollectionScreen({super.key});

  @override
  State<BoardgameCollectionScreen> createState() =>
      _BoardgameCollectionScreenState();
}

class _BoardgameCollectionScreenState extends State<BoardgameCollectionScreen> {
  static final _accent = Colors.deepOrange.shade700;

  List<CollectionItem> _owned = [];
  List<CollectionItem> _wishlist = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final rows = await InventoryService().fetchRows(
        category: CollectionCategory.boardgame.dbValue,
      );
      final all = rows.map(CollectionItem.fromJson).toList();
      final owned = all.where((i) => !i.isWishlist && !i.isSold).toList();
      final wish = all.where((i) => i.isWishlist && !i.isSold).toList();
      if (!mounted) return;
      setState(() {
        _owned = owned;
        _wishlist = wish;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  List<BoardgameTableItem> get _tableItems => [
        for (final i in _owned)
          BoardgameTableItem(
            id: i.id,
            title: i.title,
            imageUrl: i.imageUrl,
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
          ),
          Expanded(
            child: _loading && _owned.isEmpty
                ? const Center(
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : RefreshIndicator(
                    onRefresh: _load,
                    child: ListView(
                      padding: EdgeInsets.zero,
                      children: [
                        BoardgameRoomHero(
                          items: _tableItems,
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
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}
