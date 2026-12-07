import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../models/collection_category.dart';
import '../../models/collection_item.dart';
import '../../services/collection_refresh.dart';
import '../../widgets/category_type_hub.dart';
import '../../widgets/collection_item_tile.dart';
import '../../widgets/discovery_hub_scaffold.dart';
import '../item_detail_screen.dart';
import 'restaurant_map_screen.dart';
import 'restaurant_search_screen.dart';

/// Hub restaurants — landing découverte (DA JdS), listes en destinations.
class RestaurantCollectionScreen extends StatelessWidget {
  const RestaurantCollectionScreen({super.key});

  static final _accent = CollectionCategory.restaurant.color;

  void _openList(BuildContext context, {required bool wishlist}) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => _RestaurantListScreen(wishlist: wishlist),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return DiscoveryHubScaffold(
      title: 'Restaurants',
      accent: _accent,
      watermark: Icons.restaurant_rounded,
      subtitle:
          'Journal culinaire — lieux visités, wishlist et carte de tes restos.',
      searchBar: DiscoveryHubSearchTap(
        hint: 'Chercher un resto',
        subtitle: 'Nom, ville, cuisine…',
        accent: _accent,
        icon: Icons.search_rounded,
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const RestaurantSearchScreen()),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const RestaurantSearchScreen()),
        ),
        backgroundColor: _accent,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: const Text('Ajouter'),
      ),
      trailingActions: [
        IconButton(
          icon: const Icon(Icons.map_outlined, color: Colors.white),
          tooltip: 'Carte',
          onPressed: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const RestaurantMapScreen()),
          ),
        ),
      ],
      featuredItem: CategoryTypeHubItem(
        label: 'Déjà faits',
        description: 'Tes restos visités',
        icon: Icons.restaurant_menu_rounded,
        color: _accent,
        onTap: () => _openList(context, wishlist: false),
      ),
      items: [
        CategoryTypeHubItem(
          label: 'À tester',
          description: 'Wishlist restos',
          icon: Icons.favorite_outline_rounded,
          color: Colors.pink.shade400,
          onTap: () => _openList(context, wishlist: true),
        ),
        CategoryTypeHubItem(
          label: 'Carte',
          description: 'Voir sur la carte',
          icon: Icons.map_outlined,
          color: Colors.teal.shade700,
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const RestaurantMapScreen()),
          ),
        ),
        CategoryTypeHubItem(
          label: 'Rechercher',
          description: 'Ajouter un nouveau lieu',
          icon: Icons.travel_explore,
          color: Colors.blueGrey,
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const RestaurantSearchScreen()),
          ),
        ),
      ],
    );
  }
}

class _RestaurantListScreen extends StatefulWidget {
  final bool wishlist;

  const _RestaurantListScreen({required this.wishlist});

  @override
  State<_RestaurantListScreen> createState() => _RestaurantListScreenState();
}

class _RestaurantListScreenState extends State<_RestaurantListScreen> {
  static final _accent = CollectionCategory.restaurant.color;
  List<CollectionItem>? _items;
  Object? _error;

  @override
  void initState() {
    super.initState();
    CollectionRefresh.instance.addListener(_reload);
    _reload();
  }

  @override
  void dispose() {
    CollectionRefresh.instance.removeListener(_reload);
    super.dispose();
  }

  Future<void> _reload() async {
    final userId = Supabase.instance.client.auth.currentUser?.id;
    if (userId == null) return;
    try {
      final rows = await Supabase.instance.client
          .from('collection_items')
          .select()
          .eq('category', CollectionCategory.restaurant.dbValue);
      final items = (rows as List)
          .map((r) => CollectionItem.fromJson(Map<String, dynamic>.from(r)))
          .where((i) {
            final mine = i.addedBy == userId || i.locationUserId == userId;
            return mine && i.isWishlist == widget.wishlist && !i.isSold;
          })
          .toList();
      if (!mounted) return;
      setState(() {
        _items = items;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final title = widget.wishlist ? 'À tester' : 'Déjà faits';
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const RestaurantSearchScreen()),
        ),
        backgroundColor: _accent,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.search),
        label: const Text('Chercher'),
      ),
      body: RefreshIndicator(
        onRefresh: _reload,
        child: _buildBody(),
      ),
    );
  }

  Widget _buildBody() {
    if (_error != null) {
      return ListView(
        children: [
          SizedBox(height: MediaQuery.sizeOf(context).height * 0.3),
          Center(child: Text('Erreur : $_error')),
        ],
      );
    }
    final items = _items;
    if (items == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (items.isEmpty) {
      return ListView(
        children: [
          SizedBox(height: MediaQuery.sizeOf(context).height * 0.25),
          Center(
            child: Text(
              widget.wishlist
                  ? 'Aucun resto en wishlist.'
                  : 'Aucun resto visité pour l\'instant.',
              textAlign: TextAlign.center,
            ),
          ),
        ],
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 88),
      itemCount: items.length,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (context, i) {
        final item = items[i];
        return CollectionItemTile(
          item: item,
          category: CollectionCategory.restaurant,
          totalQuantity: item.quantity,
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => ItemDetailScreen(item: item),
            ),
          ),
        );
      },
    );
  }
}
