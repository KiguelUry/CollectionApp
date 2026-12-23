import '../models/card_subcategory.dart';
import '../models/pokemon_card_lang.dart';
import '../models/tcg_completion_summary.dart';
import '../models/tcg_set_info.dart';
import '../utils/tcg_catalog_nav.dart';
import 'onepiece_tcg_service.dart';
import 'pokemon_tcg_service.dart';
import 'tcg_completion_service.dart';

/// Noms et totaux catalogue pour la progression (Complétion et accueil Cartes).
abstract final class TcgCompletionCatalog {
  /// Catalogue gardé pour la session : évite de le retélécharger au retour.
  static final _blocks = <CardSubcategory, Future<List<TcgSeriesBlock>>>{};

  static Future<List<TcgSubcategoryStats>> enrich(
    List<TcgSubcategoryStats> stats,
  ) async {
    final catalog = <CardSubcategory, List<TcgSetInfo>>{};
    for (final stat in stats.where((s) => s.hasCards)) {
      try {
        final blocks = await _loadBlocks(stat.subcategory);
        var sets = [
          for (final block in blocks) ...block.sets,
        ];
        if (stat.subcategory == CardSubcategory.onepiece) {
          sets = await _withOnePieceTotals(sets, stat);
        }
        catalog[stat.subcategory] = sets;
      } catch (_) {}
    }
    if (catalog.isEmpty) return stats;
    return TcgCompletionService.applyCatalog(stats: stats, catalog: catalog);
  }

  static Future<List<TcgSeriesBlock>> _loadBlocks(CardSubcategory sub) async {
    final future = _blocks[sub] ??= _fetchBlocks(sub);
    var blocks = const <TcgSeriesBlock>[];
    try {
      blocks = await future;
    } finally {
      // Échec réseau : on retentera la prochaine fois.
      if (blocks.isEmpty) _blocks.remove(sub);
    }
    return blocks;
  }

  static Future<List<TcgSeriesBlock>> _fetchBlocks(CardSubcategory sub) {
    if (sub == CardSubcategory.pokemon) {
      return PokemonTcgService.fetchBlocks(lang: PokemonCardLang.fr);
    }
    final load = tcgLoadBlocksFor(sub);
    if (load == null) return Future.value(const []);
    return load();
  }

  static Future<List<TcgSetInfo>> _withOnePieceTotals(
    List<TcgSetInfo> sets,
    TcgSubcategoryStats stat,
  ) async {
    final ownedKeys = {
      for (final row in stat.topSets) ...[
        row.setKey.toLowerCase(),
        if (row.setCode != null) row.setCode!.toLowerCase(),
        if (row.setName != null) row.setName!.toLowerCase(),
        if (row.catalogId != null) row.catalogId!.toLowerCase(),
      ],
    };
    final out = <TcgSetInfo>[];
    for (final set in sets) {
      final touched = ownedKeys.contains(set.id.toLowerCase()) ||
          ownedKeys.contains(set.displayName.toLowerCase()) ||
          (set.code != null && ownedKeys.contains(set.code!.toLowerCase()));
      if (!touched || (set.totalCards != null && set.totalCards! > 0)) {
        out.add(set);
        continue;
      }
      final total = await OnepieceTcgService.fetchSetCardCount(set.id);
      out.add(
        total == null
            ? set
            : TcgSetInfo(
                id: set.id,
                name: set.name,
                nameFr: set.nameFr,
                code: set.code,
                seriesName: set.seriesName,
                imageUrl: set.imageUrl,
                symbolUrl: set.symbolUrl,
                releaseDate: set.releaseDate,
                totalCards: total,
              ),
      );
    }
    return out;
  }
}
