import '../models/category_metadata.dart';

/// Nettoie les noms Discogs (ANV `*`, doublons `(2)`…).
String cleanDiscogsArtistName(String raw) {
  var s = raw.trim();
  if (s.isEmpty) return s;
  s = s.replaceFirst(RegExp(r'\*+$'), '').trim();
  s = s.replaceFirst(RegExp(r'\s*\(\d+\)\s*$'), '').trim();
  return s;
}

/// Déduit Vinyle / CD / Cassette depuis les libellés Discogs / MusicBrainz.
MediaFormat mediaFormatFromLabels(Iterable<String> labels) {
  final joined = labels.map((e) => e.toLowerCase()).join(' ');
  if (joined.contains('cassette') ||
      joined.contains('cass') ||
      joined.contains('tape')) {
    return MediaFormat.cassette;
  }
  if (joined.contains('cd') ||
      joined.contains('compact disc') ||
      joined.contains('cdr') ||
      joined.contains('sacd')) {
    return MediaFormat.cd;
  }
  return MediaFormat.vinyl;
}

MediaFormat mediaFormatFromPressing(String? pressing) {
  if (pressing == null || pressing.trim().isEmpty) return MediaFormat.vinyl;
  return mediaFormatFromLabels([pressing]);
}

/// Extrait 33 / 45 / 78 RPM depuis libellés Discogs (`33 RPM`, `45 RPM`…).
String? vinylRpmFromLabels(Iterable<String> labels) {
  final joined = labels.map((e) => e.toLowerCase()).join(' ');
  final m = RegExp(r'\b(33|45|78)\s*rpm\b').firstMatch(joined);
  if (m != null) return '${m.group(1)}t';
  // Fallback: "7\"" / "12\"" seuls ne disent pas la vitesse, mais "45" nu apparaît parfois.
  if (RegExp(r'\b45\b').hasMatch(joined) && joined.contains('vinyl')) {
    return '45t';
  }
  if (RegExp(r'\b33[\s⅓1/3]*\b').hasMatch(joined) && joined.contains('vinyl')) {
    return '33t';
  }
  return null;
}

String? vinylRpmFromPressing(String? pressing) {
  if (pressing == null || pressing.trim().isEmpty) return null;
  return vinylRpmFromLabels([pressing]);
}

/// True si la saisie ressemble à un n° catalogue (ex. ABCS 1502), pas un EAN.
bool looksLikeCatalogNumber(String raw) {
  final s = raw.trim();
  if (s.length < 3) return false;
  final digitsOnly = s.replaceAll(RegExp(r'\D'), '');
  if (digitsOnly.length >= 8 && digitsOnly.length <= 14 && !RegExp(r'[A-Za-z]').hasMatch(s)) {
    return false; // EAN / ISBN
  }
  return RegExp(r'[A-Za-z]').hasMatch(s) && RegExp(r'\d').hasMatch(s);
}
