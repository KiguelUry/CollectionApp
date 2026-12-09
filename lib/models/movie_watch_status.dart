/// Statut visionnage pour films physiques.
enum MovieWatchStatus {
  toWatch,
  watched,
  rewatch;

  String get dbValue => switch (this) {
        MovieWatchStatus.toWatch => 'to_watch',
        MovieWatchStatus.watched => 'watched',
        MovieWatchStatus.rewatch => 'rewatch',
      };

  String get label => switch (this) {
        MovieWatchStatus.toWatch => 'À voir',
        MovieWatchStatus.watched => 'Vu',
        MovieWatchStatus.rewatch => 'À revoir',
      };

  String get shortLabel => label;

  static MovieWatchStatus fromDbValue(String? v) {
    if (v == null || v.isEmpty) return MovieWatchStatus.toWatch;
    return MovieWatchStatus.values.firstWhere(
      (e) => e.dbValue == v,
      orElse: () => MovieWatchStatus.toWatch,
    );
  }
}
