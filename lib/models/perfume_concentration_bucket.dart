/// Buckets hub parfums (filtre sur `metadata.concentration`).
enum PerfumeConcentrationBucket {
  extrait,
  edpEdt,
  decant;

  String get label => switch (this) {
        PerfumeConcentrationBucket.extrait => 'Parfum / Extrait',
        PerfumeConcentrationBucket.edpEdt => 'EDP / EDT',
        PerfumeConcentrationBucket.decant => 'Décants & samples',
      };

  /// Valeurs `concentration` couvertes par ce bucket.
  List<String> get dbValues => switch (this) {
        PerfumeConcentrationBucket.extrait => const ['extrait'],
        PerfumeConcentrationBucket.edpEdt => const ['edp', 'edt'],
        PerfumeConcentrationBucket.decant => const ['edc', 'other'],
      };

  String get defaultConcentration => dbValues.first;

  static bool matches(String? concentration, PerfumeConcentrationBucket bucket) {
    final c = (concentration ?? 'edp').trim().toLowerCase();
    return bucket.dbValues.contains(c);
  }

  static PerfumeConcentrationBucket fromConcentration(String? concentration) {
    final c = (concentration ?? '').trim().toLowerCase();
    for (final b in PerfumeConcentrationBucket.values) {
      if (b.dbValues.contains(c)) return b;
    }
    return PerfumeConcentrationBucket.edpEdt;
  }
}
