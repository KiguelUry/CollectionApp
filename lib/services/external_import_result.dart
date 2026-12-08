class ExternalImportResult {
  final int imported;
  final int skipped;
  final int failed;
  final List<String> errors;
  /// Nombre d’entrées source avant plafond de batch.
  final int? sourceTotal;
  final int? batchLimit;

  const ExternalImportResult({
    required this.imported,
    required this.skipped,
    required this.failed,
    this.errors = const [],
    this.sourceTotal,
    this.batchLimit,
  });

  String get summary {
    var s =
        '$imported importés, $skipped déjà présents'
        '${failed > 0 ? ', $failed échecs' : ''}';
    final total = sourceTotal;
    final limit = batchLimit;
    if (total != null && limit != null && total > limit) {
      final left = total - limit;
      s += ' (batch $limit / $total — relance pour ~$left restants)';
    }
    return s;
  }
}
