class ExternalImportResult {
  final int imported;
  final int skipped;
  final int failed;
  final List<String> errors;
  /// Nombre d’entrées dans le fichier / API source.
  final int? sourceTotal;
  final int? batchLimit;
  /// Entrées encore non importées après cette passe (approx.).
  final int? remaining;

  const ExternalImportResult({
    required this.imported,
    required this.skipped,
    required this.failed,
    this.errors = const [],
    this.sourceTotal,
    this.batchLimit,
    this.remaining,
  });

  String get summary {
    var s =
        '$imported importés, $skipped déjà présents'
        '${failed > 0 ? ', $failed échecs' : ''}';
    final left = remaining;
    if (left != null && left > 0) {
      s += ' — encore ~$left à importer, relance pour continuer';
    } else if (sourceTotal != null && imported + skipped > 0 && (left == 0)) {
      s += ' — collection source couverte';
    }
    return s;
  }
}
