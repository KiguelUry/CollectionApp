import 'package:flutter/material.dart';

import '../models/collection_category.dart';
import '../models/figure_line.dart';
import '../models/miniature_system.dart';
import '../models/perfume_concentration_bucket.dart';
import '../models/sneaker_brand_family.dart';
import '../models/spirit_kind.dart';
import '../widgets/category_type_hub.dart';
import '../widgets/discovery_hub_scaffold.dart';
import 'collection_change_history_screen.dart';
import 'home_screen.dart';
import 'miniature_army_lists_screen.dart';
import 'miniature_paint_queue_screen.dart';
import 'sneaker_rotation_queue_screen.dart';
import 'spirit_opened_queue_screen.dart';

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
    SneakerBrandFamily? sneakerFamily,
    PerfumeConcentrationBucket? perfumeBucket,
    SpiritKind? spiritKind,
    FigureLine? figureLine,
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
          fixedSneakerBrandFamily: sneakerFamily,
          fixedPerfumeBucket: perfumeBucket,
          fixedSpiritKind: spiritKind,
          fixedFigureLine: figureLine,
        ),
      ),
    );
  }

  void _openAdd(
    BuildContext context, {
    String? screenTitle,
    MiniatureSystem? miniatureSystem,
    SneakerBrandFamily? sneakerFamily,
    PerfumeConcentrationBucket? perfumeBucket,
    SpiritKind? spiritKind,
    FigureLine? figureLine,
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
          fixedSneakerBrandFamily: sneakerFamily,
          fixedPerfumeBucket: perfumeBucket,
          fixedSpiritKind: spiritKind,
          fixedFigureLine: figureLine,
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
          CategoryTypeHubItem(
            label: 'Listes d’armée',
            description: 'Composition & points',
            icon: Icons.military_tech_outlined,
            color: Colors.green.shade800,
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => const MiniatureArmyListsScreen(),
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
            label: 'Rotation',
            description: 'VNDS & portées',
            icon: Icons.directions_walk_outlined,
            color: Colors.orange.shade800,
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => const SneakerRotationQueueScreen(),
              ),
            ),
          ),
          for (final fam in SneakerBrandFamily.values)
            CategoryTypeHubItem(
              label: fam.label,
              description: 'Filtre marque réel',
              icon: switch (fam) {
                SneakerBrandFamily.nikeJordan =>
                  Icons.sports_basketball_outlined,
                SneakerBrandFamily.adidasYeezy => Icons.directions_run,
                SneakerBrandFamily.other => Icons.hiking,
              },
              color: switch (fam) {
                SneakerBrandFamily.nikeJordan => Colors.orange.shade800,
                SneakerBrandFamily.adidasYeezy => Colors.blueGrey.shade800,
                SneakerBrandFamily.other => Colors.teal.shade700,
              },
              onTap: () => _openHome(
                context,
                screenTitle: fam.label,
                sneakerFamily: fam,
              ),
            ),
        ],
      CollectionCategory.perfume => [
          for (final bucket in PerfumeConcentrationBucket.values)
            CategoryTypeHubItem(
              label: bucket.label,
              description: 'Filtre concentration',
              icon: switch (bucket) {
                PerfumeConcentrationBucket.extrait => Icons.auto_awesome,
                PerfumeConcentrationBucket.edpEdt => Icons.opacity,
                PerfumeConcentrationBucket.decant => Icons.science_outlined,
              },
              color: switch (bucket) {
                PerfumeConcentrationBucket.extrait => const Color(0xFF6A1B9A),
                PerfumeConcentrationBucket.edpEdt => const Color(0xFF8E24AA),
                PerfumeConcentrationBucket.decant =>
                  Colors.deepPurple.shade300,
              },
              onTap: () => _openHome(
                context,
                screenTitle: bucket.label,
                perfumeBucket: bucket,
              ),
            ),
        ],
      CollectionCategory.spirit => [
          CategoryTypeHubItem(
            label: 'Bouteilles ouvertes',
            description: 'Carnet de dégustation',
            icon: Icons.local_bar_outlined,
            color: Colors.brown.shade700,
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => const SpiritOpenedQueueScreen(),
              ),
            ),
          ),
          for (final kind in SpiritKind.values)
            CategoryTypeHubItem(
              label: kind.label,
              description: 'Collection ${kind.label.toLowerCase()}',
              icon: kind.icon,
              color: kind.color,
              onTap: () => _openHome(
                context,
                screenTitle: kind.label,
                spiritKind: kind,
              ),
            ),
        ],
      CollectionCategory.figure => [
          for (final line in FigureLine.values)
            CategoryTypeHubItem(
              label: line.label,
              description: 'Ligne ${line.label}',
              icon: line.icon,
              color: line.color,
              onTap: () => _openHome(
                context,
                screenTitle: line.label,
                figureLine: line,
              ),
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
