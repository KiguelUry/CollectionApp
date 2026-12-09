import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/card_subcategory.dart';
import '../models/pokemon_card_lang.dart';
import '../models/collection_category.dart';
import '../services/card_catalog_service.dart';
import '../services/card_hub_preferences.dart';
import '../services/lorcast_service.dart';
import '../services/onepiece_tcg_service.dart';
import '../services/riftscribe_service.dart';
import '../services/scryfall_service.dart';
import '../services/ygoprodeck_service.dart';
import '../utils/card_quick_add.dart';
import '../widgets/card_search_dialog.dart';
import '../widgets/category_type_hub.dart';
import '../widgets/discovery_hub_scaffold.dart';
import '../widgets/tcg_csv_import_sheet.dart';
import 'collection_change_history_screen.dart';
import 'home_screen.dart';
import 'tcg/pokemon_series_blocks_screen.dart';
import 'tcg/tcg_completion_screen.dart';
import 'tcg/tcg_global_search_screen.dart';
import 'tcg/tcg_series_blocks_screen.dart';
import 'tcg/tcg_trade_desk_screen.dart';

/// Hub Cartes — même DA que Jeux de société.
class CardsCollectionScreen extends StatefulWidget {
  const CardsCollectionScreen({super.key});

  @override
  State<CardsCollectionScreen> createState() => _CardsCollectionScreenState();
}

class _CardsCollectionScreenState extends State<CardsCollectionScreen> {
  static const _accent = Color(0xFFE65100);
  static const _tipKey = 'ux_tip_cards_hub';

  CardSubcategory _searchSub = CardSubcategory.pokemon;
  String _searchLang = PokemonCardLang.fr;
  final _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _loadHubPrefs();
    _maybeShowTip();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadHubPrefs() async {
    final sub = await CardHubPreferences.loadSubcategory();
    final lang = await CardHubPreferences.loadPokemonLang();
    if (!mounted) return;
    setState(() {
      _searchSub = sub;
      _searchLang = lang;
    });
  }

  Future<void> _persistHubPrefs() {
    return CardHubPreferences.save(
      subcategory: _searchSub,
      pokemonLang: _searchLang,
    );
  }

  void _openGlobalSearch(BuildContext context) {
    final q = _searchController.text.trim();
    if (q.length < 2) {
      _openQuickSearch(context);
      return;
    }
    _persistHubPrefs();
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (ctx) => TcgGlobalSearchScreen(
          subcategory: _searchSub,
          query: q,
          pokemonLang:
              _searchSub == CardSubcategory.pokemon ? _searchLang : null,
        ),
      ),
    );
  }

  Future<void> _openQuickSearch(BuildContext context) async {
    final card = await showCardSearch(
      context,
      subcategory: _searchSub,
      pokemonLang: _searchLang,
      lockUniverse: false,
    );
    if (!mounted) return;
    final sub = await CardHubPreferences.loadSubcategory();
    final lang = await CardHubPreferences.loadPokemonLang();
    if (!mounted) return;
    setState(() {
      _searchSub = sub;
      _searchLang = lang;
    });
    if (card == null) return;
    final rawSub = card['subcategory'] ?? _searchSub.dbValue;
    final used = CardSubcategory.values.firstWhere(
      (s) => s.dbValue == rawSub,
      orElse: () => _searchSub,
    );
    if (!context.mounted) return;
    await quickAddCardFromCatalog(
      context,
      subcategory: used,
      title: card['title'] ?? '',
      imageUrl: card['image_url'],
      metadata: CardCatalogService.metadataFromResult(card, used),
    );
  }

  Future<void> _maybeShowTip() async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(_tipKey) == true) return;
    await prefs.setBool(_tipKey, true);
    if (!mounted) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          content: const Text(
            'Astuce : tu arrives déjà dans ta collection. « Découvrir » pour le hub et les séries par univers.',
          ),
          duration: const Duration(seconds: 5),
        ),
      );
    });
  }

  void _openSubcategory(BuildContext context, CardSubcategory sub) {
    if (sub.hasSetBrowser) {
      _openCatalogBrowser(context, sub);
    } else {
      _openMyCollection(context, sub);
    }
  }

  void _openMyCollection(BuildContext context, CardSubcategory sub) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (ctx) => HomeScreen(
          category: CollectionCategory.card,
          screenTitle: sub.label,
          fixedCardSubcategory: sub,
          accentOverride: _accent,
        ),
      ),
    );
  }

  void _openCatalogBrowser(BuildContext context, CardSubcategory sub) {
    if (sub == CardSubcategory.pokemon) {
      Navigator.push(
        context,
        MaterialPageRoute(builder: (ctx) => const PokemonSeriesBlocksScreen()),
      );
      return;
    }

    final loadBlocks = switch (sub) {
      CardSubcategory.magic => ScryfallService.fetchBlocks,
      CardSubcategory.yugioh => YgoprodeckService.fetchBlocks,
      CardSubcategory.onepiece => OnepieceTcgService.fetchBlocks,
      CardSubcategory.lorcana => LorcastService.fetchBlocks,
      CardSubcategory.riftbound => RiftscribeService.fetchBlocks,
      _ => null,
    };
    if (loadBlocks == null) {
      _openMyCollection(context, sub);
      return;
    }

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (ctx) => TcgSeriesBlocksScreen(
          subcategory: sub,
          loadBlocks: loadBlocks,
        ),
      ),
    );
  }

  Widget _buildSearchBar(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: 40,
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: [
              for (final sub in CardSubcategory.hubOrder.where(
                (s) => s.supportsCatalogSearch,
              ))
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: FilterChip(
                    label: Text(
                      sub.label,
                      style: const TextStyle(fontSize: 12),
                    ),
                    selected: _searchSub == sub,
                    onSelected: (_) {
                      setState(() => _searchSub = sub);
                      _persistHubPrefs();
                    },
                    avatar: Icon(sub.icon, size: 16, color: sub.color),
                    showCheckmark: false,
                  ),
                ),
            ],
          ),
        ),
        if (_searchSub == CardSubcategory.pokemon) ...[
          const SizedBox(height: 6),
          SizedBox(
            height: 32,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                for (final lang in PokemonCardLang.all)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: FilterChip(
                      label: Text(
                        PokemonCardLang.shortLabel(lang),
                        style: const TextStyle(fontSize: 11),
                      ),
                      selected: _searchLang == lang,
                      onSelected: (_) {
                        setState(() => _searchLang = lang);
                        _persistHubPrefs();
                      },
                      showCheckmark: false,
                    ),
                  ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 8),
        DiscoveryHubSearchField(
          controller: _searchController,
          hint: _searchSub == CardSubcategory.pokemon
              ? 'Rechercher « dracaufeu » dans Pokémon…'
              : 'Rechercher une carte dans ${_searchSub.label}…',
          onSubmit: () => _openGlobalSearch(context),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return DiscoveryHubScaffold(
      title: 'Cartes',
      accent: _accent,
      watermark: Icons.style_rounded,
      subtitle:
          'Parcours les séries, cherche une carte et ajoute-la en un tap.',
      searchBar: _buildSearchBar(context),
      onClassicList: () {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (ctx) => const HomeScreen(
              category: CollectionCategory.card,
              screenTitle: 'Toutes les cartes',
              accentOverride: _accent,
            ),
          ),
        );
      },
      featuredItem: CategoryTypeHubItem(
        label: 'Toutes mes cartes',
        description: 'Ta collection et ta wishlist',
        icon: Icons.view_module_rounded,
        color: _accent,
        onTap: () {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (ctx) => const HomeScreen(
                category: CollectionCategory.card,
                screenTitle: 'Toutes les cartes',
                accentOverride: _accent,
              ),
            ),
          );
        },
      ),
      items: [
        CategoryTypeHubItem(
          label: 'Rechercher',
          description: 'Catalogue multi-univers',
          icon: Icons.search_rounded,
          color: _accent,
          onTap: () => _openQuickSearch(context),
        ),
        CategoryTypeHubItem(
          label: 'Wishlist',
          description: 'Cartes à choper',
          icon: Icons.favorite_outline_rounded,
          color: Colors.pink.shade400,
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (ctx) => const HomeScreen(
                  category: CollectionCategory.card,
                  screenTitle: 'Wishlist cartes',
                  accentOverride: _accent,
                  initialWishlistTab: true,
                ),
              ),
            );
          },
        ),
        CategoryTypeHubItem(
          label: 'Complétion',
          description: 'Progression par séries',
          icon: Icons.pie_chart_outline_rounded,
          color: Colors.deepOrange.shade700,
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const TcgCompletionScreen()),
          ),
        ),
        CategoryTypeHubItem(
          label: 'Desiderata',
          description: 'Chase & prêts entre amis',
          icon: Icons.swap_horiz_rounded,
          color: Colors.teal.shade700,
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const TcgTradeDeskScreen()),
          ),
        ),
        CategoryTypeHubItem(
          label: 'Import CSV',
          description: 'Dragon Shield / TCGPlayer…',
          icon: Icons.upload_file_rounded,
          color: Colors.indigo.shade600,
          onTap: () => showTcgCsvImportSheet(context),
        ),
        for (final sub in CardSubcategory.hubOrder)
          CategoryTypeHubItem(
            label: sub.label,
            description: sub.description,
            icon: sub.icon,
            color: sub.color,
            onTap: () => _openSubcategory(context, sub),
          ),
        CategoryTypeHubItem(
          label: 'Modifs',
          description: 'Historiques ajouts / lieux',
          icon: Icons.restore_rounded,
          color: Colors.blueGrey.shade700,
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => const CollectionChangeHistoryScreen(
                category: CollectionCategory.card,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
