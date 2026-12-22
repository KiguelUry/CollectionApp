import '../models/card_subcategory.dart';

/// Écriture `subcategory` compatible avec la contrainte SQL existante.
String cardStorageSubcategory(CardSubcategory sub) => sub.storageDbValue;

/// Garantit `card_universe` pour relire l’univers réel.
Map<String, dynamic> withCardUniverse(
  Map<String, dynamic>? metadata,
  CardSubcategory sub,
) {
  return {
    ...?metadata,
    'card_universe': sub.dbValue,
  };
}

bool cardRowMatchesUniverse(
  Map<String, dynamic> row,
  CardSubcategory sub,
) {
  final meta = row['metadata'];
  return sub.matchesStored(
    subcategory: row['subcategory']?.toString(),
    metadata: meta is Map ? Map<String, dynamic>.from(meta) : null,
  );
}
