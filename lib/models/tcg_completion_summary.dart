import 'card_subcategory.dart';

/// Progression d’un set déduit des metadata collection (sans appel catalogue).
class TcgSetProgressRow {
  final String setKey;
  final String? setName;
  final String? setCode;
  final String? catalogId;
  final int owned;
  final int? totalCards;

  /// Logo (ou symbole) du set, connu après enrichissement catalogue.
  final String? imageUrl;

  const TcgSetProgressRow({
    required this.setKey,
    this.setName,
    this.setCode,
    this.catalogId,
    required this.owned,
    this.totalCards,
    this.imageUrl,
  });

  bool get isComplete => hasCatalogTotal && owned >= totalCards!;

  String get displayName {
    final name = setName?.trim() ?? '';
    if (name.isNotEmpty) return name;
    return setKey;
  }

  bool get hasCatalogTotal => totalCards != null && totalCards! > 0;

  double? get ratio {
    if (!hasCatalogTotal) return null;
    return (owned / totalCards!).clamp(0, 1);
  }

  int? get percent {
    final r = ratio;
    if (r == null) return null;
    return (r * 100).round();
  }

  /// `1 %` arrondi à 0 alors qu’au moins une carte est possédée → `< 1 %`.
  String? get percentLabel {
    if (!hasCatalogTotal) return null;
    if (owned >= 1 && (percent ?? 0) == 0) return '< 1 %';
    return '${percent ?? 0} %';
  }

  TcgSetProgressRow copyWith({
    String? setName,
    String? setCode,
    String? catalogId,
    int? totalCards,
    String? imageUrl,
  }) {
    return TcgSetProgressRow(
      setKey: setKey,
      setName: setName ?? this.setName,
      setCode: setCode ?? this.setCode,
      catalogId: catalogId ?? this.catalogId,
      owned: owned,
      totalCards: totalCards ?? this.totalCards,
      imageUrl: imageUrl ?? this.imageUrl,
    );
  }
}

/// Synthèse complétion pour un univers TCG.
class TcgSubcategoryStats {
  final CardSubcategory subcategory;
  final int ownedCards;
  final int setsTouched;
  final List<TcgSetProgressRow> topSets;

  const TcgSubcategoryStats({
    required this.subcategory,
    required this.ownedCards,
    required this.setsTouched,
    this.topSets = const [],
  });

  bool get hasCards => ownedCards > 0;

  String get ownedLabel => ownedCards == 1 ? '1 carte' : '$ownedCards cartes';

  String get setsLabel => setsTouched <= 1
      ? '$setsTouched série touchée'
      : '$setsTouched séries touchées';
}
