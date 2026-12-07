class ExternalImportResult {
  final int imported;
  final int skipped;
  final int failed;
  final List<String> errors;

  const ExternalImportResult({
    required this.imported,
    required this.skipped,
    required this.failed,
    this.errors = const [],
  });

  String get summary =>
      '$imported importés, $skipped déjà présents'
      '${failed > 0 ? ', $failed échecs' : ''}';
}
