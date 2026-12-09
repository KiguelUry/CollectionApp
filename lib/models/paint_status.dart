/// Statut montage / peinture (Warhammer & miniatures).
enum PaintStatus {
  unassembled,
  assembled,
  primed,
  painting,
  finished;

  String get dbValue => name;

  String get label => switch (this) {
        PaintStatus.unassembled => 'En boîte / non monté',
        PaintStatus.assembled => 'Monté, non peint',
        PaintStatus.primed => 'Sous-couché',
        PaintStatus.painting => 'En cours de peinture',
        PaintStatus.finished => 'Peint',
      };

  String get shortLabel => switch (this) {
        PaintStatus.unassembled => 'À monter',
        PaintStatus.assembled => 'À peindre',
        PaintStatus.primed => 'Sous-couché',
        PaintStatus.painting => 'En cours',
        PaintStatus.finished => 'Peint',
      };

  static PaintStatus fromDbValue(String? v) {
    if (v == null || v.isEmpty) return PaintStatus.unassembled;
    return PaintStatus.values.firstWhere(
      (e) => e.dbValue == v,
      orElse: () => PaintStatus.unassembled,
    );
  }
}
