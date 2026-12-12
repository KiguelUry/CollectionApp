/// Cœurs par piste (`metadata.favorite_tracks` = liste de `position|title`).
String mediaTrackKey(String position, String title) {
  final p = position.trim();
  final t = title.trim();
  return p.isEmpty ? t : '$p|$t';
}

Set<String> mediaFavoriteTrackKeys(Map<String, dynamic>? metadata) {
  final raw = metadata?['favorite_tracks'];
  if (raw is! List) return {};
  return {
    for (final e in raw)
      if (e != null && e.toString().trim().isNotEmpty) e.toString().trim(),
  };
}

bool isMediaTrackFavorite(
  Map<String, dynamic>? metadata, {
  required String position,
  required String title,
}) {
  return mediaFavoriteTrackKeys(metadata).contains(
    mediaTrackKey(position, title),
  );
}

Map<String, dynamic> toggleMediaTrackFavorite(
  Map<String, dynamic>? metadata, {
  required String position,
  required String title,
}) {
  final next = Map<String, dynamic>.from(metadata ?? {});
  final keys = mediaFavoriteTrackKeys(next);
  final key = mediaTrackKey(position, title);
  if (keys.contains(key)) {
    keys.remove(key);
  } else {
    keys.add(key);
  }
  if (keys.isEmpty) {
    next.remove('favorite_tracks');
  } else {
    next['favorite_tracks'] = keys.toList()..sort();
  }
  return next;
}
