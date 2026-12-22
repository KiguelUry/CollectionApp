/// Disposition 3×3 d’un classeur TCG (rangement local, hors schéma).
const tcgBinderSlotsPerPage = 9;

class TcgBinderLayout {
  /// Fusionne les pochettes sauvegardées ('' = vide) avec les ids actuels.
  static List<String> mergeSlots({
    required List<String> savedSlots,
    required List<String> currentIds,
  }) {
    final current = currentIds.where((id) => id.isNotEmpty).toSet();
    final out = <String>[];
    final seen = <String>{};
    for (final slot in savedSlots) {
      if (slot.isEmpty) {
        out.add('');
        continue;
      }
      if (current.contains(slot) && seen.add(slot)) out.add(slot);
    }
    for (final id in currentIds) {
      if (id.isEmpty) continue;
      if (seen.add(id)) out.add(id);
    }
    while (out.isNotEmpty && out.last.isEmpty) {
      out.removeLast();
    }
    return out;
  }

  /// Compat : ordre simple sans trous.
  static List<String> mergeOrder({
    required List<String> savedIds,
    required List<String> currentIds,
  }) =>
      mergeSlots(savedSlots: savedIds, currentIds: currentIds)
          .where((id) => id.isNotEmpty)
          .toList();

  static int pageCount(int slotCount, {int slots = tcgBinderSlotsPerPage}) {
    if (slotCount <= 0) return 1;
    return (slotCount + slots - 1) ~/ slots;
  }

  static List<String?> pageSlots({
    required List<String> orderedSlots,
    required int pageIndex,
    int slots = tcgBinderSlotsPerPage,
  }) {
    final start = pageIndex * slots;
    return [
      for (var i = 0; i < slots; i++)
        start + i < orderedSlots.length && orderedSlots[start + i].isNotEmpty
            ? orderedSlots[start + i]
            : null,
    ];
  }

  static List<String> swapSlots(List<String> orderedSlots, int a, int b) {
    if (a == b || a < 0 || b < 0) return List<String>.from(orderedSlots);
    final out = List<String>.from(orderedSlots);
    final need = (a > b ? a : b) + 1;
    while (out.length < need) {
      out.add('');
    }
    final tmp = out[a];
    out[a] = out[b];
    out[b] = tmp;
    while (out.isNotEmpty && out.last.isEmpty) {
      out.removeLast();
    }
    return out;
  }
}
