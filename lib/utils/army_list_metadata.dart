import '../models/collection_item.dart';
import '../models/miniature_system.dart';
import '../models/user_list.dart';

const kArmyListKind = 'army';
const kArmySystem = 'system';
const kArmyFaction = 'faction';
const kArmyPointsLimit = 'points_limit';
const kUnitPoints = 'points';

bool isArmyList(UserList list) =>
    list.metadata['kind']?.toString() == kArmyListKind;

MiniatureSystem armySystemFromList(UserList list) =>
    MiniatureSystem.fromDbValue(list.metadata[kArmySystem]?.toString());

String? armyFactionFromList(UserList list) {
  final f = (list.metadata[kArmyFaction]?.toString() ?? '').trim();
  return f.isEmpty ? null : f;
}

int? armyPointsLimitFromList(UserList list) {
  final raw = list.metadata[kArmyPointsLimit];
  if (raw is num) return raw.round();
  return int.tryParse(raw?.toString() ?? '');
}

int? unitPointsFromItem(CollectionItem item) {
  final raw = item.metadata?[kUnitPoints];
  if (raw is num) return raw.round();
  return int.tryParse(raw?.toString() ?? '');
}

int armyTotalPoints(List<CollectionItem> items) {
  var total = 0;
  for (final item in items) {
    final p = unitPointsFromItem(item);
    if (p != null && p > 0) total += p;
  }
  return total;
}

String armyPointsLabel(UserList list, List<CollectionItem> items) {
  final total = armyTotalPoints(items);
  final limit = armyPointsLimitFromList(list);
  if (limit != null && limit > 0) return '$total / $limit pts';
  return total > 0 ? '$total pts' : '0 pt';
}

Map<String, dynamic> armyListMetadata({
  required MiniatureSystem system,
  String? faction,
  int? pointsLimit,
}) {
  return {
    'kind': kArmyListKind,
    kArmySystem: system.dbValue,
    if (faction != null && faction.trim().isNotEmpty)
      kArmyFaction: faction.trim(),
    if (pointsLimit != null && pointsLimit > 0)
      kArmyPointsLimit: pointsLimit,
  };
}
