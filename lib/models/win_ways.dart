import 'dart:convert';
import 'dart:math' as math;

/// Rôle d'une façon de gagner dans les règles d'un jeu.
enum WinWayKind {
  sole('Suffit à elle seule'),
  required('Obligatoire'),
  counts('Compte dans le total');

  const WinWayKind(this.label);
  final String label;
}

class WinWay {
  final String name;
  final WinWayKind kind;
  const WinWay(this.name, [this.kind = WinWayKind.sole]);
}

/// Façons de gagner d'un jeu et combien il en faut.
class WinWaySet {
  final List<WinWay> ways;

  /// Nombre minimal parmi les façons obligatoires ou comptées.
  final int needed;

  const WinWaySet({this.ways = const [], this.needed = 1});

  static const separator = ' + ';

  List<WinWay> get _group =>
      [for (final w in ways) if (w.kind != WinWayKind.sole) w];

  bool get hasGroup => _group.isNotEmpty;

  int get required =>
      ways.where((w) => w.kind == WinWayKind.required).length;

  int get minimum =>
      math.min(math.max(needed, math.max(required, 1)), _group.length);

  /// Une victoire immédiate est cochée : les points ne comptent pas.
  bool instant(Set<String> checked) => ways.any(
    (w) => w.kind == WinWayKind.sole && checked.contains(w.name),
  );

  bool isMet(Set<String> checked) {
    if (instant(checked)) return true;
    final group = _group;
    if (group.isEmpty) return false;
    final hits = group.where((w) => checked.contains(w.name)).length;
    return hits >= minimum &&
        group.every(
          (w) => w.kind != WinWayKind.required || checked.contains(w.name),
        );
  }

  /// Ce qui manque pour gagner, ou null si la victoire est acquise.
  String? missing(Set<String> checked) {
    if (isMet(checked) || !hasGroup) return null;
    final lacking = [
      for (final w in ways)
        if (w.kind == WinWayKind.required && !checked.contains(w.name)) w.name,
    ];
    if (lacking.isNotEmpty) return 'Il manque : ${lacking.join(', ')}';
    final hits = _group.where((w) => checked.contains(w.name)).length;
    return 'Il en manque ${minimum - hits}';
  }

  String encode() => jsonEncode({
    'needed': needed,
    'ways': [
      for (final w in ways) {'name': w.name, 'kind': w.kind.name},
    ],
  });

  static WinWaySet decode(String? raw) {
    if (raw == null || raw.isEmpty) return const WinWaySet();
    try {
      final json = jsonDecode(raw) as Map<String, dynamic>;
      return WinWaySet(
        needed: (json['needed'] as num?)?.toInt() ?? 1,
        ways: [
          for (final w in json['ways'] as List)
            WinWay(
              (w as Map)['name'].toString(),
              WinWayKind.values.firstWhere(
                (k) => k.name == w['kind'],
                orElse: () => WinWayKind.sole,
              ),
            ),
        ],
      );
    } catch (_) {
      return const WinWaySet();
    }
  }
}
