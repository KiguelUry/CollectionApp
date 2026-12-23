/// Disposition d’un classeur TCG (rangement local, hors schéma).
const tcgBinderSlotsPerPage = 9;
const tcgBinderWideBreakpoint = 900.0;
const tcgBinderPocketsDefault = 4;
const tcgBinderPocketsDense = 9;

class TcgBinderLayout {
  /// Fusionne les pochettes sauvegardées ('' = vide) avec les ids actuels.
  ///
  /// Une carte disparue libère sa pochette sans décaler les suivantes, pour
  /// préserver le rangement des pages. Les nouvelles cartes vont à la fin.
  static List<String> mergeSlots({
    required List<String> savedSlots,
    required List<String> currentIds,
  }) {
    final current = currentIds.where((id) => id.isNotEmpty).toSet();
    final out = <String>[];
    final seen = <String>{};
    for (final slot in savedSlots) {
      final keep = current.contains(slot) && seen.add(slot);
      out.add(keep ? slot : '');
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

/// Pagination double-page (PC) / simple (GSM) d’un classeur.
abstract final class TcgBinderPaging {
  static bool isWide(double width) => width >= tcgBinderWideBreakpoint;

  static int pocketsPerPage({required bool dense}) =>
      dense ? tcgBinderPocketsDense : tcgBinderPocketsDefault;

  static int pagesPerSpread({required bool wide}) => wide ? 2 : 1;

  static int pocketsPerSpread({required bool wide, required bool dense}) =>
      pocketsPerPage(dense: dense) * pagesPerSpread(wide: wide);

  static int columns({required bool dense}) => dense ? 3 : 2;

  static int rows({required bool dense}) => dense ? 3 : 2;

  static int spreadCount({required int pageCount, required bool wide}) {
    final step = pagesPerSpread(wide: wide);
    if (pageCount <= 0) return 1;
    return (pageCount + step - 1) ~/ step;
  }

  /// Aligne l’index 0-based sur le début de double-page.
  static int alignPageIndex(int pageIndex, {required bool wide}) {
    if (pageIndex < 0) return 0;
    if (!wide) return pageIndex;
    return pageIndex - (pageIndex % 2);
  }

  static int clampPageIndex(int pageIndex, int pageCount) {
    if (pageCount <= 0) return 0;
    return pageIndex.clamp(0, pageCount - 1);
  }

  /// Page 1-based demandée → index 0-based aligné.
  static int pageIndexFromJump(
    int page1Based, {
    required int pageCount,
    required bool wide,
  }) {
    final clamped = page1Based.clamp(1, pageCount < 1 ? 1 : pageCount);
    return alignPageIndex(clamped - 1, wide: wide);
  }

  static String indicator({
    required int pageIndex,
    required int pageCount,
    required bool wide,
  }) {
    final total = pageCount < 1 ? 1 : pageCount;
    final start = alignPageIndex(pageIndex, wide: wide);
    if (!wide || total <= 1) {
      return 'Page ${start + 1} / $total';
    }
    final end = (start + 1).clamp(0, total - 1);
    if (end == start) return 'Page ${start + 1} / $total';
    return 'Pages ${start + 1}–${end + 1} / $total';
  }
}
