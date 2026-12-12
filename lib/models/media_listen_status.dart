/// Statut d’écoute pour albums (file « À écouter »).
enum MediaListenStatus {
  toListen,
  listening,
  heard;

  String get dbValue => switch (this) {
        MediaListenStatus.toListen => 'to_listen',
        MediaListenStatus.listening => 'listening',
        MediaListenStatus.heard => 'heard',
      };

  String get label => switch (this) {
        MediaListenStatus.toListen => 'À écouter',
        MediaListenStatus.listening => 'En cours',
        MediaListenStatus.heard => 'Écouté',
      };

  static MediaListenStatus fromDbValue(String? v) {
    if (v == null || v.isEmpty) return MediaListenStatus.toListen;
    return MediaListenStatus.values.firstWhere(
      (e) => e.dbValue == v,
      orElse: () => MediaListenStatus.toListen,
    );
  }
}
