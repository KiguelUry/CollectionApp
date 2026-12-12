/// Grades Discogs (média / pochette) — sillon & sleeve.
enum DiscogsGrade {
  mint,
  nearMint,
  veryGoodPlus,
  veryGood,
  goodPlus,
  good,
  fair,
  poor,
  unknown;

  String get dbValue => switch (this) {
        DiscogsGrade.mint => 'M',
        DiscogsGrade.nearMint => 'NM',
        DiscogsGrade.veryGoodPlus => 'VG+',
        DiscogsGrade.veryGood => 'VG',
        DiscogsGrade.goodPlus => 'G+',
        DiscogsGrade.good => 'G',
        DiscogsGrade.fair => 'F',
        DiscogsGrade.poor => 'P',
        DiscogsGrade.unknown => '',
      };

  String get label => switch (this) {
        DiscogsGrade.mint => 'Mint (M)',
        DiscogsGrade.nearMint => 'Near Mint (NM)',
        DiscogsGrade.veryGoodPlus => 'Very Good+ (VG+)',
        DiscogsGrade.veryGood => 'Very Good (VG)',
        DiscogsGrade.goodPlus => 'Good+ (G+)',
        DiscogsGrade.good => 'Good (G)',
        DiscogsGrade.fair => 'Fair (F)',
        DiscogsGrade.poor => 'Poor (P)',
        DiscogsGrade.unknown => 'Non renseigné',
      };

  String get shortLabel => dbValue.isEmpty ? '—' : dbValue;

  static DiscogsGrade fromDbValue(String? v) {
    final t = (v ?? '').trim().toUpperCase();
    if (t.isEmpty) return DiscogsGrade.unknown;
    return DiscogsGrade.values.firstWhere(
      (e) => e.dbValue == t,
      orElse: () => DiscogsGrade.unknown,
    );
  }
}
