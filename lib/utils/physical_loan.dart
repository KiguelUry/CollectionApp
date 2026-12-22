import '../models/collection_category.dart';
import '../models/collection_item.dart';
import 'videogame_metadata.dart';

/// Copie physique prêtable : films du hub physique, jeux hors Steam/mobile seuls.
bool collectionItemIsPhysicalLendable(CollectionItem item) {
  if (item.category == CollectionCategory.movie) {
    final format = item.metadata?['physical_format']?.toString().toLowerCase();
    return format != 'digital';
  }
  if (item.category != CollectionCategory.videogame) return true;

  final meta = item.metadata ?? const <String, dynamic>{};
  if (meta['digital'] == true) return false;
  final format = meta['physical_format']?.toString().toLowerCase();
  if (format == 'digital') return false;

  final platforms = videogamePlatformIdsFromMetadata(meta);
  final steam = meta['steam_appid']?.toString().trim() ?? '';
  final onlyPc =
      platforms.isNotEmpty && platforms.every((id) => id == 'pc');
  if (onlyPc && steam.isNotEmpty) return false;
  if (platforms.length == 1 && platforms.single == 'mobile') return false;
  return true;
}
