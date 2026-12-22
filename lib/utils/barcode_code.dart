/// Normalisation et validation des codes EAN / ISBN / n° catalogue.
library;

/// Extrait un EAN/ISBN depuis un code-barres 1D ou un QR texte/URL.
String? extractBarcode(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return null;
  final cleaned = trimmed.replaceAll(RegExp(r'[^0-9Xx]'), '');
  if (cleaned.length >= 8 && cleaned.length <= 14) {
    return cleaned.toUpperCase();
  }
  String? best;
  for (final m in RegExp(r'\d{8,14}').allMatches(trimmed)) {
    final g = m.group(0)!;
    if (best == null || g.length > best.length) best = g;
  }
  return best;
}

/// EAN/ISBN, ou n° catalogue (ABCS 1502) si [allowCatalogNumber].
String? extractCode(String raw, {bool allowCatalogNumber = false}) {
  final ean = extractBarcode(raw);
  if (ean != null) return ean;
  if (!allowCatalogNumber) return null;
  final trimmed = raw.trim();
  if (trimmed.length < 3) return null;
  // N° catalogue Discogs : lettres + chiffres, espaces/tirets OK.
  if (RegExp(r'^[A-Za-z0-9][A-Za-z0-9\s\-/]{1,24}$').hasMatch(trimmed) &&
      RegExp(r'[A-Za-z]').hasMatch(trimmed) &&
      RegExp(r'\d').hasMatch(trimmed)) {
    return trimmed.toUpperCase();
  }
  return null;
}
