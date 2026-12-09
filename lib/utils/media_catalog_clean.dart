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
