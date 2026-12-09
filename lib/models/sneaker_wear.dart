/// État d’usure d’une paire (DS / VNDS / portée).
enum SneakerWear {
  deadstock,
  vnds,
  worn;

  String get dbValue => name;

  String get label => switch (this) {
        SneakerWear.deadstock => 'Deadstock (DS)',
        SneakerWear.vnds => 'VNDS / quasi neuve',
        SneakerWear.worn => 'Portée / rotation',
      };

  String get shortLabel => switch (this) {
        SneakerWear.deadstock => 'DS',
        SneakerWear.vnds => 'VNDS',
        SneakerWear.worn => 'Portée',
      };

  static SneakerWear fromDbValue(String? v) {
    if (v == null || v.isEmpty) return SneakerWear.deadstock;
    return SneakerWear.values.firstWhere(
      (e) => e.dbValue == v,
      orElse: () => SneakerWear.deadstock,
    );
  }
}
