import 'package:flutter/material.dart';

import '../models/card_subcategory.dart';
import '../models/collection_category.dart';
import '../models/tcg_set_info.dart';
import '../screens/home_screen.dart';
import '../screens/tcg/pokemon_series_blocks_screen.dart';
import '../screens/tcg/tcg_series_blocks_screen.dart';
import '../services/altered_tcg_service.dart';
import '../services/dbs_tcg_service.dart';
import '../services/digimon_tcg_service.dart';
import '../services/lorcast_service.dart';
import '../services/onepiece_tcg_service.dart';
import '../services/riftscribe_service.dart';
import '../services/scryfall_service.dart';
import '../services/swu_db_service.dart';
import '../services/ygoprodeck_service.dart';

Future<List<TcgSeriesBlock>> Function()? tcgLoadBlocksFor(CardSubcategory sub) {
  return switch (sub) {
    CardSubcategory.magic => ScryfallService.fetchBlocks,
    CardSubcategory.yugioh => YgoprodeckService.fetchBlocks,
    CardSubcategory.onepiece => OnepieceTcgService.fetchBlocks,
    CardSubcategory.lorcana => LorcastService.fetchBlocks,
    CardSubcategory.riftbound => RiftscribeService.fetchBlocks,
    CardSubcategory.altered => AlteredTcgService.fetchBlocks,
    CardSubcategory.swu => SwuDbService.fetchBlocks,
    CardSubcategory.dragonball => DbsTcgService.fetchBlocks,
    CardSubcategory.digimon => DigimonTcgService.fetchBlocks,
    _ => null,
  };
}

String? tcgCatalogLastError(CardSubcategory sub) => switch (sub) {
      CardSubcategory.altered => AlteredTcgService.lastError,
      CardSubcategory.swu => SwuDbService.lastError,
      CardSubcategory.dragonball => DbsTcgService.lastError,
      CardSubcategory.digimon => DigimonTcgService.lastError,
      _ => null,
    };

void openTcgCatalogBrowser(BuildContext context, CardSubcategory sub) {
  if (sub == CardSubcategory.pokemon) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const PokemonSeriesBlocksScreen()),
    );
    return;
  }
  final loadBlocks = tcgLoadBlocksFor(sub);
  if (loadBlocks == null) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => HomeScreen(
          category: CollectionCategory.card,
          screenTitle: sub.label,
          fixedCardSubcategory: sub,
          accentOverride: sub.color,
        ),
      ),
    );
    return;
  }
  Navigator.push(
    context,
    MaterialPageRoute(
      builder: (_) => TcgSeriesBlocksScreen(
        subcategory: sub,
        loadBlocks: loadBlocks,
      ),
    ),
  );
}
