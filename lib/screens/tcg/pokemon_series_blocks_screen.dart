import 'package:flutter/material.dart';

import '../../models/card_subcategory.dart';
import '../../models/collection_category.dart';
import '../../models/pokemon_card_lang.dart';
import '../../models/tcg_set_info.dart';
import '../../services/pokemon_tcg_service.dart';
import '../../services/user_card_collection_service.dart';
import '../../utils/app_haptics.dart';
import '../../utils/collection_grid_layout.dart';
import '../../utils/pokemon_series_labels_fr.dart';
import '../../utils/tcg_set_image_url.dart';
import '../home_screen.dart';
import '../../widgets/app_app_bar.dart';
import '../../widgets/tcg/tcg_set_logo.dart';
import '../../widgets/ui/loading_placeholder.dart';
import 'tcg_sets_block_screen.dart';

/// Blocs Pokémon du catalogue TCGdex, langue choisie dans l’AppBar.
class PokemonSeriesBlocksScreen extends StatefulWidget {
  const PokemonSeriesBlocksScreen({super.key});

  @override
  State<PokemonSeriesBlocksScreen> createState() =>
      _PokemonSeriesBlocksScreenState();
}

class _PokemonSeriesBlocksScreenState extends State<PokemonSeriesBlocksScreen> {
  static const _sub = CardSubcategory.pokemon;

  String _lang = PokemonCardLang.fr;
  final Map<String, List<TcgSeriesBlock>> _blocksByLang = {};
  final Map<String, bool> _loadingLang = {};
  Set<String> _ownedSetIds = {};
  String _query = '';
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadLang(PokemonCardLang.fr);
    _refreshOwned();
  }

  Future<void> _refreshOwned() async {
    final owned = await UserCardCollectionService().ownedSetCodes(_sub);
    if (mounted) setState(() => _ownedSetIds = owned);
  }

  Future<void> _loadLang(String lang) async {
    if (_blocksByLang.containsKey(lang) || _loadingLang[lang] == true) return;
    setState(() {
      _loadingLang[lang] = true;
      _error = null;
    });
    try {
      final blocks = await PokemonTcgService.fetchBlocks(lang: lang);
      sortPokemonBlocks(blocks);
      if (!mounted) return;
      setState(() {
        _blocksByLang[lang] = blocks;
        _loadingLang[lang] = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingLang[lang] = false;
        _error = '$e';
      });
    }
  }

  List<TcgSeriesBlock> _visibleBlocks() {
    final list = List<TcgSeriesBlock>.from(_blocksByLang[_lang] ?? const []);
    sortPokemonBlocks(list);
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return list;
    return list
        .where((b) => b.displayName.toLowerCase().contains(q))
        .toList();
  }

  int _ownedInBlock(TcgSeriesBlock block) {
    return block.sets.where((s) {
      return _ownedSetIds.contains(s.id) ||
          (s.code != null && _ownedSetIds.contains(s.code));
    }).length;
  }

  void _openBlock(TcgSeriesBlock block) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (ctx) => TcgSetsBlockScreen(
          subcategory: _sub,
          block: block,
          tcgLang: _lang,
        ),
      ),
    ).then((_) => _refreshOwned());
  }

  @override
  Widget build(BuildContext context) {
    final blocks = _visibleBlocks();
    final loading = _loadingLang[_lang] == true && blocks.isEmpty;
    final main = [
      for (final b in blocks)
        if (!PokemonBlockOrder.isMisc(b.id, b.displayName)) b,
    ];
    final misc = [
      for (final b in blocks)
        if (PokemonBlockOrder.isMisc(b.id, b.displayName)) b,
    ];

    return Scaffold(
      appBar: AppAppBar(
        title: _sub.label,
        actions: [
          PopupMenuButton<String>(
            tooltip: 'Langue du catalogue',
            initialValue: _lang,
            onSelected: (lang) {
              setState(() => _lang = lang);
              _loadLang(lang);
            },
            itemBuilder: (ctx) => [
              for (final lang in PokemonCardLang.all)
                PopupMenuItem(
                  value: lang,
                  child: Text(
                    '${PokemonCardLang.shortLabel(lang)} · ${PokemonCardLang.label(lang)}',
                  ),
                ),
            ],
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Row(
                children: [
                  Text(
                    PokemonCardLang.shortLabel(_lang),
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                  const Icon(Icons.arrow_drop_down),
                ],
              ),
            ),
          ),
          TextButton.icon(
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (ctx) => const HomeScreen(
                    category: CollectionCategory.card,
                    screenTitle: 'Pokémon',
                    fixedCardSubcategory: _sub,
                  ),
                ),
              );
            },
            icon: const Icon(Icons.collections_bookmark_outlined),
            label: const Text('Ma collection'),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          _blocksByLang.remove(_lang);
          await _loadLang(_lang);
          await _refreshOwned();
        },
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                child: TextField(
                  decoration: const InputDecoration(
                    hintText: 'Rechercher un bloc…',
                    isDense: true,
                    prefixIcon: Icon(Icons.search, size: 20),
                  ),
                  onChanged: (v) => setState(() => _query = v),
                ),
              ),
            ),
            if (_error != null)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    _error!,
                    style: TextStyle(color: Colors.red.shade700, fontSize: 12),
                  ),
                ),
              ),
            if (loading)
              const SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.all(24),
                  child: LoadingPlaceholder(grid: false, count: 2),
                ),
              )
            else if (blocks.isEmpty)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    'Catalogue vide pour cette langue.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.grey.shade600, fontSize: 12),
                  ),
                ),
              )
            else ...[
              _blockGrid(main),
              if (misc.isNotEmpty) ...[
                const SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(16, 16, 16, 4),
                    child: Text(
                      'Hors-séries',
                      style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
                    ),
                  ),
                ),
                _blockGrid(misc),
              ],
            ],
            const SliverToBoxAdapter(child: SizedBox(height: 24)),
          ],
        ),
      ),
    );
  }

  Widget _blockGrid(List<TcgSeriesBlock> blocks) {
    return SliverPadding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      sliver: SliverGrid(
        gridDelegate: CollectionGridLayout.gridDelegate(
          context,
          mobileColumns: 2,
          childAspectRatio: 0.92,
          spacing: 10,
        ),
        delegate: SliverChildBuilderDelegate(
          (context, i) {
            final block = blocks[i];
            return _BlockCard(
              block: block,
              ownedCount: _ownedInBlock(block),
              onTap: () {
                AppHaptics.selection();
                _openBlock(block);
              },
            );
          },
          childCount: blocks.length,
        ),
      ),
    );
  }
}

class _BlockCard extends StatelessWidget {
  final TcgSeriesBlock block;
  final int ownedCount;
  final VoidCallback onTap;

  const _BlockCard({
    required this.block,
    required this.ownedCount,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final color = CardSubcategory.pokemon.color;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Column(
            children: [
              Expanded(
                child: TcgSetLogo.forBlock(
                  subcategory: CardSubcategory.pokemon,
                  block: block,
                  fallbackColor: color,
                  fallbackLabel: block.displayName,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                block.displayName,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
              ),
              Text(
                '${block.sets.length} séries'
                '${ownedCount > 0 ? ' · $ownedCount possédées' : ''}',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 10, color: Colors.grey.shade600),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
