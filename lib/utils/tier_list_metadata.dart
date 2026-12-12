import 'package:flutter/material.dart';

import '../models/user_list.dart';

const kTierListKind = 'tier_list';
const kTierListTiers = 'tiers';
const kTierListItemTiers = 'item_tiers';

class TierDef {
  final String id;
  final String label;
  final Color color;

  const TierDef({
    required this.id,
    required this.label,
    required this.color,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'label': label,
        'color':
            '#${(color.r * 255).round().toRadixString(16).padLeft(2, '0')}'
            '${(color.g * 255).round().toRadixString(16).padLeft(2, '0')}'
            '${(color.b * 255).round().toRadixString(16).padLeft(2, '0')}',
      };

  factory TierDef.fromJson(Map<String, dynamic> json) {
    final hex = (json['color']?.toString() ?? '#9E9E9E').replaceAll('#', '');
    final color = hex.length == 6
        ? Color(int.parse('FF$hex', radix: 16))
        : Colors.grey;
    return TierDef(
      id: json['id']?.toString() ?? 'X',
      label: json['label']?.toString() ?? json['id']?.toString() ?? 'X',
      color: color,
    );
  }
}

bool isTierList(UserList list) =>
    list.metadata['kind']?.toString() == kTierListKind;

List<TierDef> defaultTierDefs() => const [
      TierDef(id: 'S', label: 'S', color: Color(0xFFE53935)),
      TierDef(id: 'A', label: 'A', color: Color(0xFFFB8C00)),
      TierDef(id: 'B', label: 'B', color: Color(0xFFFDD835)),
      TierDef(id: 'C', label: 'C', color: Color(0xFF43A047)),
      TierDef(id: 'D', label: 'D', color: Color(0xFF1E88E5)),
    ];

List<TierDef> tiersFromList(UserList list) {
  final raw = list.metadata[kTierListTiers];
  if (raw is! List || raw.isEmpty) return defaultTierDefs();
  final out = <TierDef>[];
  for (final e in raw) {
    if (e is Map) out.add(TierDef.fromJson(Map<String, dynamic>.from(e)));
  }
  return out.isEmpty ? defaultTierDefs() : out;
}

Map<String, String> itemTiersFromList(UserList list) {
  final raw = list.metadata[kTierListItemTiers];
  if (raw is! Map) return {};
  return {
    for (final e in raw.entries)
      e.key.toString(): e.value.toString(),
  };
}

String? tierOfItem(UserList list, String itemId) =>
    itemTiersFromList(list)[itemId];

Map<String, dynamic> tierListMetadata({
  List<TierDef>? tiers,
  Map<String, String>? itemTiers,
}) {
  final t = tiers ?? defaultTierDefs();
  return {
    'kind': kTierListKind,
    kTierListTiers: [for (final x in t) x.toJson()],
    kTierListItemTiers: itemTiers ?? const <String, String>{},
  };
}

UserList withItemTier(UserList list, String itemId, String tierId) {
  final map = Map<String, String>.from(itemTiersFromList(list));
  map[itemId] = tierId;
  final meta = Map<String, dynamic>.from(list.metadata);
  meta['kind'] = kTierListKind;
  meta[kTierListTiers] = [for (final t in tiersFromList(list)) t.toJson()];
  meta[kTierListItemTiers] = map;
  return list.copyWith(metadata: meta);
}

UserList withoutItemTier(UserList list, String itemId) {
  final map = Map<String, String>.from(itemTiersFromList(list));
  map.remove(itemId);
  final meta = Map<String, dynamic>.from(list.metadata);
  meta[kTierListItemTiers] = map;
  return list.copyWith(metadata: meta);
}

const kMaxTierRows = 10;

final _extraTierPalette = <Color>[
  const Color(0xFF8E24AA),
  const Color(0xFF00897B),
  const Color(0xFF5D4037),
  const Color(0xFF546E7A),
  const Color(0xFFC0CA33),
];

UserList withTiers(UserList list, List<TierDef> tiers) {
  final meta = Map<String, dynamic>.from(list.metadata);
  meta['kind'] = kTierListKind;
  meta[kTierListTiers] = [for (final t in tiers) t.toJson()];
  meta[kTierListItemTiers] = itemTiersFromList(list);
  return list.copyWith(metadata: meta);
}

UserList renameTier(UserList list, String tierId, String label) {
  final tiers = [
    for (final t in tiersFromList(list))
      if (t.id == tierId)
        TierDef(id: t.id, label: label.trim().isEmpty ? t.label : label.trim(), color: t.color)
      else
        t,
  ];
  return withTiers(list, tiers);
}

UserList? addTierRow(UserList list, {String? label}) {
  final tiers = List<TierDef>.from(tiersFromList(list));
  if (tiers.length >= kMaxTierRows) return null;
  final used = tiers.map((t) => t.id).toSet();
  var n = tiers.length + 1;
  var id = 'T$n';
  while (used.contains(id)) {
    n++;
    id = 'T$n';
  }
  final color = _extraTierPalette[tiers.length % _extraTierPalette.length];
  tiers.add(TierDef(id: id, label: label?.trim().isNotEmpty == true ? label!.trim() : id, color: color));
  return withTiers(list, tiers);
}

UserList removeTierRow(UserList list, String tierId) {
  final tiers = tiersFromList(list).where((t) => t.id != tierId).toList();
  if (tiers.isEmpty) return list;
  final map = Map<String, String>.from(itemTiersFromList(list))
    ..removeWhere((_, v) => v == tierId);
  final meta = Map<String, dynamic>.from(list.metadata);
  meta['kind'] = kTierListKind;
  meta[kTierListTiers] = [for (final t in tiers) t.toJson()];
  meta[kTierListItemTiers] = map;
  return list.copyWith(metadata: meta);
}
