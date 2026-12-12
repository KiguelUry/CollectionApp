import '../models/media_listen_status.dart';

/// Écoutes d’un album (metadata `listen_count` / `last_listened` / `listen_status`).

MediaListenStatus mediaListenStatusOf(Map<String, dynamic>? metadata) =>
    MediaListenStatus.fromDbValue(metadata?['listen_status']?.toString());

int mediaListenCount(Map<String, dynamic>? metadata) {
  final raw = metadata?['listen_count'];
  if (raw is num) return raw.round().clamp(0, 99999);
  return int.tryParse(raw?.toString() ?? '')?.clamp(0, 99999) ?? 0;
}

DateTime? mediaLastListened(Map<String, dynamic>? metadata) {
  final raw = metadata?['last_listened']?.toString();
  if (raw == null || raw.isEmpty) return null;
  return DateTime.tryParse(raw);
}

String mediaListenSubtitle(Map<String, dynamic>? metadata) {
  final count = mediaListenCount(metadata);
  final last = mediaLastListened(metadata);
  if (count <= 0 && last == null) return 'Pas encore écouté';
  final parts = <String>[];
  if (count > 0) {
    parts.add(count == 1 ? '1 écoute' : '$count écoutes');
  }
  if (last != null) {
    final d =
        '${last.day.toString().padLeft(2, '0')}/${last.month.toString().padLeft(2, '0')}/${last.year}';
    parts.add('Dernière $d');
  }
  return parts.join(' · ');
}

Map<String, dynamic> mediaListenIncrement(Map<String, dynamic>? metadata) {
  final next = Map<String, dynamic>.from(metadata ?? {});
  next['listen_count'] = mediaListenCount(metadata) + 1;
  next['last_listened'] = DateTime.now().toIso8601String();
  next['listen_status'] = MediaListenStatus.heard.dbValue;
  return next;
}

Map<String, dynamic> mediaListenSetStatus(
  Map<String, dynamic>? metadata,
  MediaListenStatus status,
) {
  final next = Map<String, dynamic>.from(metadata ?? {});
  next['listen_status'] = status.dbValue;
  if (status == MediaListenStatus.heard && mediaListenCount(metadata) <= 0) {
    next['listen_count'] = 1;
    next['last_listened'] = DateTime.now().toIso8601String();
  }
  return next;
}
