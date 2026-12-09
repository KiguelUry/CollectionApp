/// Familles de marques pour le hub sneakers (filtre réel sur `metadata.brand`).
enum SneakerBrandFamily {
  nikeJordan,
  adidasYeezy,
  other;

  String get label => switch (this) {
        SneakerBrandFamily.nikeJordan => 'Nike / Jordan',
        SneakerBrandFamily.adidasYeezy => 'Adidas / Yeezy',
        SneakerBrandFamily.other => 'New Balance & co',
      };

  String get hintBrand => switch (this) {
        SneakerBrandFamily.nikeJordan => 'Nike',
        SneakerBrandFamily.adidasYeezy => 'Adidas',
        SneakerBrandFamily.other => '',
      };

  static bool matches(String? brand, SneakerBrandFamily family) {
    final b = (brand ?? '').trim().toLowerCase();
    final nike = b.contains('nike') ||
        b.contains('jordan') ||
        b.contains('air jordan') ||
        b == 'aj';
    final adidas = b.contains('adidas') ||
        b.contains('yeezy') ||
        b.contains('boost');
    return switch (family) {
      SneakerBrandFamily.nikeJordan => nike,
      SneakerBrandFamily.adidasYeezy => adidas,
      SneakerBrandFamily.other => !nike && !adidas,
    };
  }

  static SneakerBrandFamily fromBrand(String? brand) {
    if (matches(brand, SneakerBrandFamily.nikeJordan)) {
      return SneakerBrandFamily.nikeJordan;
    }
    if (matches(brand, SneakerBrandFamily.adidasYeezy)) {
      return SneakerBrandFamily.adidasYeezy;
    }
    return SneakerBrandFamily.other;
  }
}
