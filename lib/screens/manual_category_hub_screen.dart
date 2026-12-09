import 'package:flutter/material.dart';

import '../models/collection_category.dart';
import '../models/figure_line.dart';
import '../models/miniature_system.dart';
import '../models/spirit_kind.dart';
import '../widgets/category_type_hub.dart';
import '../widgets/discovery_hub_scaffold.dart';
import 'collection_change_history_screen.dart';
import 'home_screen.dart';
import 'miniature_paint_queue_screen.dart';

/// Hub générique pour les cats saisie / metadata (Warhammer, sneakers…).
class ManualCategoryHubScreen extends StatelessWidget {
  final CollectionCategory category;

  const ManualCategoryHubScreen({super.key, required this.category});

  Color get _accent => category.color;

  void _openHome(
    BuildContext context, {
    String? screenTitle,
    bool openWishlist = false,
    MiniatureSystem? miniatureSystem,
  }) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (ctx) => HomeScreen(
          category: category,
          screenTitle: screenTitle ??
              (openWishlist ? 'Wishlist ${category.label}' : category.label),
          initialWishlistTab: openWishlist,
          accentOverride: _accent,
          fixedMiniatureSystem: miniatureSystem,
        ),
      ),
    );
  }

  void _openAdd(
    BuildContext context, {
    String? screenTitle,
    MiniatureSystem? miniatureSystem,
  }) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (ctx) => HomeScreen(
          category: category,
          screenTitle: screenTitle ?? category.label,
          accentOverride: _accent,
          openAddOnLaunch: true,
          fixedMiniatureSystem: miniatureSystem,
        ),
      ),
    );
  }

  List<CategoryTypeHubItem> _specialtyItems(BuildContext context) {
    return switch (category) {
      CollectionCategory.miniature => [
          CategoryTypeHubItem(
            label: 'À peindre',
            description: 'File montage & peinture',
            icon: Icons.brush_outlined,
            color: Colors.amber.shade800,
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => const MiniaturePaintQueueScreen(),
              ),
            ),
          ),
          for (final sys in MiniatureSystem.hubOrder)
            CategoryTypeHubItem(
              label: sys.shortLabel,
              description: sys.label,
              icon: sys.icon,
              color: sys.color,
              onTap: () => _openHome(
                context,
                screenTitle: sys.label,
                miniatureSystem: sys,
              ),
            ),
        ],
      CollectionCategory.sneaker => [
          CategoryTypeHubItem(
            label: 'Nike / Jordan',
            description: 'Swoosh & jumps',
            icon: Icons.sports_basketball_outlined,
            color: Colors.orange.shade800,
            onTap: () => _openHome(context, screenTitle: 'Nike / Jordan'),
          ),
          CategoryTypeHubItem(
            label: 'Adidas / Yeezy',
            description: '3 stripes & boost',
            icon: Icons.directions_run,
            color: Colors.blueGrey.shade800,
            onTap: () => _openHome(context, screenTitle: 'Adidas / Yeezy'),
          ),
          CategoryTypeHubItem(
            label: 'New Balance & co',
            description: 'Autres marques',
            icon: Icons.hiking,
            color: Colors.teal.shade700,
            onTap: () => _openHome(context, screenTitle: 'Autres marques'),
          ),
        ],
      CollectionCategory.perfume => [
          CategoryTypeHubItem(
            label: 'Parfum / Extrait',
            description: 'Concentrations fortes',
            icon: Icons.auto_awesome,
            color: const Color(0xFF6A1B9A),
            onTap: () => _openHome(context, screenTitle: 'Parfum'),
          ),
          CategoryTypeHubItem(
            label: 'EDP / EDT',
            description: 'Quotidien',
            icon: Icons.opacity,
            color: const Color(0xFF8E24AA),
            onTap: () => _openHome(context, screenTitle: 'EDP / EDT'),
          ),
          CategoryTypeHubItem(
            label: 'Décants & samples',
            description: 'Petits formats',
            icon: Icons.science_outlined,
            color: Colors.deepPurple.shade300,
            onTap: () => _openHome(context, screenTitle: 'Décants'),
          ),
        ],
      CollectionCategory.spirit => [
          for (final kind in SpiritKind.values)
            CategoryTypeHubItem(
              label: kind.label,
              description: 'Collection ${kind.label.toLowerCase()}',
              icon: kind.icon,
              color: kind.color,
              onTap: () => _openHome(context, screenTitle: kind.label),
            ),
        ],
      CollectionCategory.figure => [
          for (final line in FigureLine.values)
            CategoryTypeHubItem(
              label: line.label,
              description: 'Ligne ${line.label}',
              icon: line.icon,
              color: line.color,
              onTap: () => _openHome(context, screenTitle: line.label),
            ),
        ],
      _ => const [],
    };
  }

  String get _subtitle => switch (category) {
        CollectionCategory.miniature =>
          'Factions, kits, statut peinture — ta vitrine d’armée.',
        CollectionCategory.sneaker =>
          'Marque, colorway, pointure EU — garde ta rotation au clair.',
        CollectionCategory.perfume =>
          'Flacons, concentrations, notes — ce que tu portes vraiment.',
        CollectionCategory.spirit =>
          'Whisky, rhum, gin… distillerie, âge, bouteille ouverte.',
        CollectionCategory.figure =>
          'Hot Toys, Nendoroid, statues — échelle et personnage.',
        _ => category.description,
      };

  String get _searchHint => switch (category) {
        CollectionCategory.miniature => 'Ajouter une unité / un kit',
        CollectionCategory.sneaker => 'Ajouter une paire',
        CollectionCategory.perfume => 'Ajouter un flacon',
        CollectionCategory.spirit => 'Ajouter une bouteille',
        CollectionCategory.figure => 'Ajouter une figurine',
        _ => 'Ajouter',
      };

  @override
  Widget build(BuildContext context) {
    return DiscoveryHubScaffold(
      title: category.label,
      accent: _accent,
      watermark: category.icon,
      subtitle: _subtitle,
      searchBar: DiscoveryHubSearchTap(
        hint: _searchHint,
        subtitle: 'Saisie guidée · metadata métier',
        accent: _accent,
        icon: category.icon,
        onTap: () => _openAdd(context),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openAdd(context),
        backgroundColor: _accent,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: const Text('Ajouter'),
      ),
      onClassicList: () => _openHome(context),
      featuredItem: CategoryTypeHubItem(
        label: 'Ma collection',
        description: 'Collection et wishlist',
        icon: Icons.view_module_rounded,
        color: _accent,
        onTap: () => _openHome(context),
      ),
      items: [
        CategoryTypeHubItem(
          label: 'Wishlist',
          description: 'À choper',
          icon: Icons.favorite_outline_rounded,
          color: Colors.pink.shade400,
          onTap: () => _openHome(
            context,
            openWishlist: true,
            screenTitle: 'Wishlist ${category.label}',
          ),
        ),
        ..._specialtyItems(context),
        CategoryTypeHubItem(
          label: 'Modifs',
          description: 'Historiques ajouts / lieux',
          icon: Icons.restore_rounded,
          color: Colors.blueGrey.shade700,
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => CollectionChangeHistoryScreen(category: category),
            ),
          ),
        ),
      ],
    );
  }
}
