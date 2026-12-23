import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/card_subcategory.dart';
import '../models/collection_category.dart';
import '../models/collection_item.dart';
import '../models/tcg_completion_summary.dart';
import '../models/tcg_set_info.dart';
import 'inventory_service.dart';

/// Agrège la progression TCG depuis la collection locale (pas d’API catalogue).
class TcgCompletionService {
  final _client = Supabase.instance.client;

  String? get _userId => _client.auth.currentUser?.id;

  Future<List<TcgSubcategoryStats>> fetchSubcategoryStats() async {
    final userId = _userId;
    if (userId == null) return [];

    final rows = await InventoryService().fetchRows(
      category: CollectionCategory.card.dbValue,
    );
    return computeFromRows(rows);
  }

  Future<int> totalOwnedCards() async {
    final stats = await fetchSubcategoryStats();
    return stats.fold<int>(0, (sum, s) => sum + s.ownedCards);
  }

  static List<TcgSubcategoryStats> computeFromItems(
    Iterable<CollectionItem> items,
  ) {
    return computeFromRows([
      for (final item in items)
        {
          'is_wishlist': item.isWishlist,
          'is_sold': item.isSold,
          'quantity': item.quantity,
          'subcategory': item.subcategory,
          'title': item.title,
          'metadata': item.metadata,
        },
    ]);
  }

  static List<TcgSubcategoryStats> computeFromRows(
    Iterable<Map<String, dynamic>> rows,
  ) {
    final ownedBySub = <String, int>{};
    final setCounts = <String, Map<String, _SetAgg>>{};
    final aliasToKey = <String, Map<String, String>>{};

    for (final map in rows) {
      if (map['is_wishlist'] == true) continue;
      if (map['is_sold'] == true) continue;
      final qty = map['quantity'];
      if (qty is num && qty <= 0) continue;

      final meta = _asMeta(map['metadata']);
      final sub = CardSubcategory.resolve(
        subcategory: map['subcategory']?.toString(),
        metadata: meta,
      ).dbValue;
      if (sub.isEmpty) continue;

      ownedBySub[sub] = (ownedBySub[sub] ?? 0) + 1;

      final identity = TcgSetIdentity.fromMetadata(meta);
      if (identity == null) continue;

      final aliases = aliasToKey.putIfAbsent(sub, () => {});
      final groups = setCounts.putIfAbsent(sub, () => {});
      var key = identity.primaryKey;
      for (final alias in identity.aliases) {
        final existing = aliases[alias];
        if (existing != null) {
          key = existing;
          break;
        }
      }
      for (final alias in identity.aliases) {
        aliases[alias] = key;
      }

      final agg = groups.putIfAbsent(key, () => _SetAgg());
      // Deux exemplaires de la même carte ne font pas avancer le set.
      final card = _cardKey(map, meta);
      if (card == null || agg.cards.add(card)) agg.owned += 1;
      agg.merge(identity);
    }

    final out = <TcgSubcategoryStats>[];
    for (final sub in CardSubcategory.hubOrder) {
      if (!sub.hasSetBrowser) continue;
      final owned = ownedBySub[sub.dbValue] ?? 0;
      final sets = setCounts[sub.dbValue];
      final topSets = <TcgSetProgressRow>[];
      if (sets != null) {
        final entries = sets.entries.toList()
          ..sort((a, b) => b.value.owned.compareTo(a.value.owned));
        for (final e in entries) {
          topSets.add(
            TcgSetProgressRow(
              setKey: e.key,
              setName: e.value.displayName,
              setCode: e.value.setCode,
              catalogId: e.value.catalogId ?? e.key,
              owned: e.value.owned,
              totalCards: e.value.totalCards,
            ),
          );
        }
      }
      out.add(
        TcgSubcategoryStats(
          subcategory: sub,
          ownedCards: owned,
          setsTouched: sets?.length ?? 0,
          topSets: topSets,
        ),
      );
    }
    return out;
  }

  /// Identité d'une carte dans son set ; `null` si les données ne le disent pas.
  static String? _cardKey(
    Map<String, dynamic> row,
    Map<String, dynamic>? meta,
  ) {
    for (final key in const [
      'card_number',
      'tcgdex_id',
      'pokemon_tcg_id',
      'scryfall_id',
      'ygoprodeck_id',
      'lorcast_id',
      'riftscribe_id',
      'onepiece_card_id',
      'catalog_id',
    ]) {
      final value = meta?[key]?.toString().trim().toLowerCase() ?? '';
      if (value.isNotEmpty) return '$key:$value';
    }
    final title = row['title']?.toString().trim().toLowerCase() ?? '';
    return title.isEmpty ? null : 'title:$title';
  }

  /// Enrichit noms / totaux / ids catalogue (échec silencieux côté appelant).
  static List<TcgSubcategoryStats> applyCatalog({
    required List<TcgSubcategoryStats> stats,
    required Map<CardSubcategory, List<TcgSetInfo>> catalog,
  }) {
    return [
      for (final stat in stats)
        TcgSubcategoryStats(
          subcategory: stat.subcategory,
          ownedCards: stat.ownedCards,
          setsTouched: stat.setsTouched,
          topSets: [
            for (final row in stat.topSets)
              _enrichRow(row, catalog[stat.subcategory] ?? const []),
          ],
        ),
    ];
  }

  static TcgSetProgressRow _enrichRow(
    TcgSetProgressRow row,
    List<TcgSetInfo> sets,
  ) {
    TcgSetInfo? match;
    for (final set in sets) {
      if (_matchesSet(row, set)) {
        match = set;
        break;
      }
    }
    if (match == null) {
      final readable = readableSetName(row.setName, row.setKey, row.setCode);
      return row.copyWith(setName: readable ?? row.setName);
    }
    return row.copyWith(
      setName: match.displayName,
      setCode: match.code ?? row.setCode,
      catalogId: match.id,
      totalCards: match.totalCards ?? row.totalCards,
      imageUrl: match.imageUrl ?? match.symbolUrl,
    );
  }

  static bool _matchesSet(TcgSetProgressRow row, TcgSetInfo set) {
    final keys = {
      row.setKey,
      if (row.catalogId != null) row.catalogId!,
      if (row.setCode != null) row.setCode!,
      if (row.setName != null) row.setName!,
    }.map(_norm).where((e) => e.isNotEmpty).toSet();
    final candidates = {
      set.id,
      if (set.code != null) set.code!,
      set.name,
      set.displayName,
    }.map(_norm);
    return candidates.any(keys.contains);
  }

  static String? readableSetName(String? setName, String setKey, String? code) {
    final name = setName?.trim() ?? '';
    if (name.isNotEmpty && !looksLikeTechnicalSetCode(name)) return name;
    if (code != null &&
        code.isNotEmpty &&
        !looksLikeTechnicalSetCode(code) &&
        code != setKey) {
      return code;
    }
    if (name.isNotEmpty) return name;
    return null;
  }

  static bool looksLikeTechnicalSetCode(String raw) {
    final s = raw.trim();
    if (s.isEmpty) return false;
    if (s.contains(' ')) return false;
    return RegExp(
      r'^(?:[a-z]{1,6}\d+(?:\.\d+)?|[a-z]{2,5}|[A-Z]{2,5}\d*)$',
    ).hasMatch(s);
  }

  static Map<String, dynamic>? _asMeta(dynamic raw) {
    if (raw is Map<String, dynamic>) return raw;
    if (raw is Map) return Map<String, dynamic>.from(raw);
    return null;
  }

  static String _norm(String value) => value.trim().toLowerCase();
}

class TcgSetIdentity {
  final String primaryKey;
  final List<String> aliases;
  final String? setId;
  final String? setCode;
  final String? setName;
  final int? totalCards;

  const TcgSetIdentity({
    required this.primaryKey,
    required this.aliases,
    this.setId,
    this.setCode,
    this.setName,
    this.totalCards,
  });

  static TcgSetIdentity? fromMetadata(Map<String, dynamic>? meta) {
    if (meta == null) return null;
    final setId = _clean(meta['set_id']);
    final setCode = _clean(meta['set_code']);
    final setName = _clean(meta['set_name']);
    final inferred = _inferSetId(meta);
    final total = int.tryParse(meta['set_total']?.toString() ?? '');
    final aliases = <String>[
      if (setId != null) setId.toLowerCase(),
      if (setCode != null) setCode.toLowerCase(),
      if (setName != null) setName.toLowerCase(),
      if (inferred != null) inferred.toLowerCase(),
    ];
    if (aliases.isEmpty) return null;
    final primary = setId ?? setCode ?? inferred ?? setName!;
    return TcgSetIdentity(
      primaryKey: primary,
      aliases: aliases,
      setId: setId ?? inferred,
      setCode: setCode,
      setName: setName,
      totalCards: (total != null && total > 0) ? total : null,
    );
  }

  static String? _inferSetId(Map<String, dynamic> meta) {
    for (final key in ['tcgdex_id', 'pokemon_tcg_id', 'catalog_id']) {
      final raw = _clean(meta[key]);
      if (raw == null) continue;
      final cut = raw.lastIndexOf('-');
      if (cut > 0) return raw.substring(0, cut);
    }
    return null;
  }

  static String? _clean(dynamic raw) {
    final s = raw?.toString().trim() ?? '';
    return s.isEmpty ? null : s;
  }
}

class _SetAgg {
  String? setName;
  String? setCode;
  String? catalogId;
  int? totalCards;
  int owned = 0;
  final cards = <String>{};

  String? get displayName {
    final readable = TcgCompletionService.readableSetName(
      setName,
      catalogId ?? setCode ?? '',
      setCode,
    );
    return readable ?? setName;
  }

  void merge(TcgSetIdentity identity) {
    catalogId ??= identity.setId;
    setCode ??= identity.setCode;
    if ((setName == null ||
            setName!.isEmpty ||
            TcgCompletionService.looksLikeTechnicalSetCode(setName!)) &&
        identity.setName != null &&
        identity.setName!.isNotEmpty) {
      setName = identity.setName;
    }
    totalCards ??= identity.totalCards;
  }
}
