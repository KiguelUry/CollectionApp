import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../models/collection_item.dart';

enum BoardgameRoomCamera { room, tableZoom, shelfZoom }

enum BoardgameBoxDisplay { cover, spine }

enum BoardgameWoodTone { rustic, lightOak, darkWalnut }

/// Emplacements Kallax en U : centre 3×5 + ailes 3×1 = 21 cases.
abstract final class BoardgameKallax {
  static const centerRows = 3;
  static const centerCols = 5;
  static const wingRows = 3;
  static const wingCols = 1;
  static const spinesPerSlot = 5;

  static const centerSlotCount = centerRows * centerCols; // 15
  static const leftWingCount = wingRows * wingCols; // 3
  static const rightWingCount = wingRows * wingCols; // 3
  static const slotCount =
      centerSlotCount + leftWingCount + rightWingCount; // 21

  static const tableKey = 'table';
}

class BoardgameShelfBox {
  final String itemId;
  BoardgameBoxDisplay display;

  BoardgameShelfBox({
    required this.itemId,
    this.display = BoardgameBoxDisplay.spine,
  });

  Map<String, dynamic> toJson() => {
        'id': itemId,
        'display': display.name,
      };

  factory BoardgameShelfBox.fromJson(Map<String, dynamic> j) {
    final d = j['display']?.toString();
    return BoardgameShelfBox(
      itemId: j['id']?.toString() ?? '',
      display: d == BoardgameBoxDisplay.cover.name
          ? BoardgameBoxDisplay.cover
          : BoardgameBoxDisplay.spine,
    );
  }
}

/// Arrangement persistant armoire + table.
class BoardgameRoomLayout {
  BoardgameRoomLayout({
    Map<String, List<BoardgameShelfBox>>? slots,
    List<String>? tableItemIds,
    this.woodTone = BoardgameWoodTone.rustic,
  })  : slots = slots ??
            {
              for (var i = 0; i < BoardgameKallax.slotCount; i++)
                '$i': <BoardgameShelfBox>[],
            },
        tableItemIds = tableItemIds ?? <String>[];

  final Map<String, List<BoardgameShelfBox>> slots;
  final List<String> tableItemIds;
  BoardgameWoodTone woodTone;

  static const _prefsKey = 'boardgame_room_layout_v1';

  Map<String, dynamic> toJson() => {
        'wood': woodTone.name,
        'table': tableItemIds,
        'slots': {
          for (final e in slots.entries)
            e.key: e.value.map((b) => b.toJson()).toList(),
        },
      };

  factory BoardgameRoomLayout.fromJson(Map<String, dynamic> j) {
    final woodName = j['wood']?.toString();
    final wood = BoardgameWoodTone.values.firstWhere(
      (w) => w.name == woodName,
      orElse: () => BoardgameWoodTone.rustic,
    );
    final table = <String>[
      for (final id in (j['table'] as List? ?? const []))
        if (id != null && id.toString().isNotEmpty) id.toString(),
    ];
    final rawSlots = j['slots'];
    final slots = <String, List<BoardgameShelfBox>>{
      for (var i = 0; i < BoardgameKallax.slotCount; i++)
        '$i': <BoardgameShelfBox>[],
    };
    if (rawSlots is Map) {
      for (final e in rawSlots.entries) {
        final key = e.key.toString();
        final list = e.value;
        if (list is! List) continue;
        slots[key] = [
          for (final b in list)
            if (b is Map)
              BoardgameShelfBox.fromJson(Map<String, dynamic>.from(b)),
        ]..removeWhere((b) => b.itemId.isEmpty);
      }
    }
    return BoardgameRoomLayout(
      slots: slots,
      tableItemIds: table,
      woodTone: wood,
    );
  }

  Future<void> save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefsKey, jsonEncode(toJson()));
  }

  static Future<BoardgameRoomLayout> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_prefsKey);
      if (raw == null || raw.isEmpty) return BoardgameRoomLayout();
      return BoardgameRoomLayout.fromJson(
        jsonDecode(raw) as Map<String, dynamic>,
      );
    } catch (e) {
      if (kDebugMode) debugPrint('BoardgameRoomLayout load: $e');
      return BoardgameRoomLayout();
    }
  }

  /// Place les jeux possédés : favoris en cover, reste en spines groupés.
  void seedFromOwned(List<CollectionItem> owned) {
    final ids = owned.map((i) => i.id).toSet();
    // Purge ids disparus
    for (final e in slots.entries) {
      e.value.removeWhere((b) => !ids.contains(b.itemId));
    }
    tableItemIds.removeWhere((id) => !ids.contains(id));

    final placed = <String>{
      ...tableItemIds,
      for (final list in slots.values)
        for (final b in list) b.itemId,
    };

    final missing = owned.where((i) => !placed.contains(i.id)).toList();
    if (missing.isEmpty && tableItemIds.isNotEmpty) return;

    // Table : jusqu’à 6 favoris (ou premiers) si vide
    if (tableItemIds.isEmpty) {
      final favs = owned.where((i) => i.isFavorite).take(6).toList();
      final seed = favs.isNotEmpty ? favs : owned.take(6).toList();
      tableItemIds.addAll(seed.map((i) => i.id));
      for (final id in tableItemIds) {
        placed.add(id);
      }
    }

    final stillMissing =
        owned.where((i) => !placed.contains(i.id)).toList();
    final covers = stillMissing.where((i) => i.isFavorite).toList();
    final spines = stillMissing.where((i) => !i.isFavorite).toList();

    var slot = 0;
    for (final item in covers) {
      while (slot < BoardgameKallax.slotCount &&
          slots['$slot']!.any((b) => b.display == BoardgameBoxDisplay.cover)) {
        slot++;
      }
      if (slot >= BoardgameKallax.slotCount) break;
      slots['$slot']!.add(
        BoardgameShelfBox(itemId: item.id, display: BoardgameBoxDisplay.cover),
      );
      placed.add(item.id);
      slot++;
    }

    // Spines : packs de 4–5 par case
    var pack = <BoardgameShelfBox>[];
    void flushPack() {
      if (pack.isEmpty) return;
      while (slot < BoardgameKallax.slotCount &&
          (slots['$slot']!.isNotEmpty &&
              slots['$slot']!
                  .any((b) => b.display == BoardgameBoxDisplay.cover))) {
        slot++;
      }
      if (slot >= BoardgameKallax.slotCount) {
        // Remplit n’importe quelle case avec de la place spine
        for (var i = 0; i < BoardgameKallax.slotCount && pack.isNotEmpty; i++) {
          final list = slots['$i']!;
          final hasCover =
              list.any((b) => b.display == BoardgameBoxDisplay.cover);
          if (hasCover) continue;
          final room = BoardgameKallax.spinesPerSlot -
              list
                  .where((b) => b.display == BoardgameBoxDisplay.spine)
                  .length;
          while (room > 0 && pack.isNotEmpty) {
            list.add(pack.removeAt(0));
          }
        }
        pack.clear();
        return;
      }
      slots['$slot']!.addAll(pack);
      pack = [];
      slot++;
    }

    for (final item in spines) {
      pack.add(
        BoardgameShelfBox(itemId: item.id, display: BoardgameBoxDisplay.spine),
      );
      if (pack.length >= BoardgameKallax.spinesPerSlot) flushPack();
    }
    flushPack();
  }

  String? slotOf(String itemId) {
    for (final e in slots.entries) {
      if (e.value.any((b) => b.itemId == itemId)) return e.key;
    }
    if (tableItemIds.contains(itemId)) return BoardgameKallax.tableKey;
    return null;
  }

  BoardgameShelfBox? boxOf(String itemId) {
    for (final list in slots.values) {
      for (final b in list) {
        if (b.itemId == itemId) return b;
      }
    }
    return null;
  }

  void removeFromEverywhere(String itemId) {
    for (final list in slots.values) {
      list.removeWhere((b) => b.itemId == itemId);
    }
    tableItemIds.remove(itemId);
  }

  void moveToTable(String itemId, {int? maxOnTable = 8}) {
    final existing = boxOf(itemId);
    removeFromEverywhere(itemId);
    if (!tableItemIds.contains(itemId)) {
      tableItemIds.add(itemId);
    }
    while (maxOnTable != null && tableItemIds.length > maxOnTable) {
      final overflow = tableItemIds.removeAt(0);
      _putInFirstShelfSlot(
        BoardgameShelfBox(
          itemId: overflow,
          display: existing?.display ?? BoardgameBoxDisplay.spine,
        ),
      );
    }
  }

  void moveToSlot(String itemId, String slotKey, BoardgameBoxDisplay display) {
    removeFromEverywhere(itemId);
    if (slotKey == BoardgameKallax.tableKey) {
      moveToTable(itemId);
      return;
    }
    final list = slots[slotKey] ??= <BoardgameShelfBox>[];
    if (display == BoardgameBoxDisplay.cover) {
      // Une seule cover par case : rétrograde les covers existantes en spine
      for (final b in list) {
        if (b.display == BoardgameBoxDisplay.cover) {
          b.display = BoardgameBoxDisplay.spine;
        }
      }
    } else {
      final spines =
          list.where((b) => b.display == BoardgameBoxDisplay.spine).length;
      if (spines >= BoardgameKallax.spinesPerSlot) {
        // Pousse le plus ancien spine ailleurs
        final old = list.firstWhere(
          (b) => b.display == BoardgameBoxDisplay.spine,
        );
        list.remove(old);
        _putInFirstShelfSlot(old);
      }
    }
    list.add(BoardgameShelfBox(itemId: itemId, display: display));
  }

  void toggleDisplay(String itemId) {
    final b = boxOf(itemId);
    if (b == null) return;
    b.display = b.display == BoardgameBoxDisplay.cover
        ? BoardgameBoxDisplay.spine
        : BoardgameBoxDisplay.cover;
    if (b.display == BoardgameBoxDisplay.cover) {
      final slot = slotOf(itemId);
      if (slot == null || slot == BoardgameKallax.tableKey) return;
      for (final other in slots[slot]!) {
        if (other.itemId != itemId &&
            other.display == BoardgameBoxDisplay.cover) {
          other.display = BoardgameBoxDisplay.spine;
        }
      }
    }
  }

  void _putInFirstShelfSlot(BoardgameShelfBox box) {
    for (var i = 0; i < BoardgameKallax.slotCount; i++) {
      final list = slots['$i']!;
      if (box.display == BoardgameBoxDisplay.cover) {
        if (list.any((b) => b.display == BoardgameBoxDisplay.cover)) continue;
        list.add(box);
        return;
      }
      final spines =
          list.where((b) => b.display == BoardgameBoxDisplay.spine).length;
      if (spines < BoardgameKallax.spinesPerSlot) {
        list.add(box);
        return;
      }
    }
  }
}
