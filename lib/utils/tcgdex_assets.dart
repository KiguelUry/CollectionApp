/// URLs d'assets TCGdex (logos séries / extensions).
///
/// N'invente jamais `…/logo.webp` : sans URL API valide, on ne requête pas
/// `assets.tcgdex.net` (évite 404 + CORS sur les sous-sets).
String? tcgdexAssetUrl(
  dynamic logo, {
  required String kind,
  required String id,
  String lang = 'fr',
}) {
  if (kind.isEmpty && id.isEmpty && lang.isEmpty) return null;
  if (logo is! String) return null;
  final raw = logo.trim();
  if (raw.isEmpty) return null;
  if (raw.startsWith('http')) {
    return raw.endsWith('/logo') ? '$raw.webp' : raw;
  }
  if (raw.startsWith('/')) {
    final path = raw.endsWith('/logo') ? '$raw.webp' : raw;
    return 'https://assets.tcgdex.net$path';
  }
  return null;
}
