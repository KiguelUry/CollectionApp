import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/card_subcategory.dart';
import '../models/collection_category.dart';
import '../models/collection_item.dart';
import 'card_catalog_service.dart';
import 'collection_refresh.dart';
import 'external_import_result.dart';
import 'profile_service.dart';
import 'user_card_collection_service.dart';

class TcgCsvImportRow {
  final String name;
  final String? setName;
  final String? number;
  final int quantity;
  final bool wishlist;

  const TcgCsvImportRow({
    required this.name,
    this.setName,
    this.number,
    this.quantity = 1,
    this.wishlist = false,
  });
}

/// Import CSV TCG (Dragon Shield / TCGPlayer / export générique).
/// Colonnes reconnues : Name/Card Name/Title · Set/Set Name · Number/Card Number · Qty/Quantity.
abstract final class TcgCsvImportService {
  static const batchLimit = 40;

  static List<TcgCsvImportRow> parseCsv(String raw) {
    final lines = _splitCsvLines(raw);
    if (lines.isEmpty) return const [];
    final header = lines.first.map((c) => c.trim().toLowerCase()).toList();
    final nameIdx = _col(header, const [
      'name',
      'card name',
      'card_name',
      'title',
      'card',
    ]);
    final setIdx = _col(header, const [
      'set name',
      'set_name',
      'set',
      'expansion',
      'edition',
    ]);
    final numIdx = _col(header, const [
      'card number',
      'card_number',
      'number',
      'collector number',
      'collector_number',
      'no',
      '#',
    ]);
    final qtyIdx = _col(header, const [
      'quantity',
      'qty',
      'count',
      'amount',
    ]);
    final wishIdx = _col(header, const [
      'wishlist',
      'want',
      'is_wishlist',
    ]);

    if (nameIdx < 0) return const [];

    final out = <TcgCsvImportRow>[];
    for (final cols in lines.skip(1)) {
      String cell(int i) =>
          i >= 0 && i < cols.length ? cols[i].trim() : '';
      final name = cell(nameIdx);
      if (name.isEmpty) continue;
      final qtyRaw = cell(qtyIdx);
      final qty = int.tryParse(qtyRaw) ?? 1;
      final wishRaw = cell(wishIdx).toLowerCase();
      final wishlist = wishRaw == '1' ||
          wishRaw == 'true' ||
          wishRaw == 'yes' ||
          wishRaw == 'wishlist';
      final setName = cell(setIdx);
      final number = cell(numIdx);
      out.add(
        TcgCsvImportRow(
          name: name,
          setName: setName.isEmpty ? null : setName,
          number: number.isEmpty ? null : number,
          quantity: qty < 1 ? 1 : qty,
          wishlist: wishlist,
        ),
      );
    }
    return out;
  }

  static Future<ExternalImportResult> importRows(
    List<TcgCsvImportRow> rows, {
    required CardSubcategory subcategory,
    String pokemonLang = 'fr',
    int limit = batchLimit,
  }) async {
    if (!subcategory.supportsCatalogSearch) {
      return const ExternalImportResult(
        imported: 0,
        skipped: 0,
        failed: 0,
        errors: ['Cet univers TCG n’a pas de catalogue (saisie manuelle).'],
      );
    }

    final client = Supabase.instance.client;
    final userId = client.auth.currentUser?.id;
    if (userId == null) throw Exception('Non connecté');
    await ProfileService().ensureCurrentUserProfile();

    final owned = await UserCardCollectionService().ownedCatalogIds(subcategory);
    final wished =
        await UserCardCollectionService().wishlistCatalogIds(subcategory);
    final known = {...owned, ...wished};

    var imported = 0;
    var skipped = 0;
    var failed = 0;
    var remaining = 0;
    var attemptedNew = 0;
    final errors = <String>[];

    for (final row in rows) {
      if (attemptedNew >= limit) {
        remaining++;
        continue;
      }
      attemptedNew++;
      try {
        final query = [
          row.name,
          if (row.number != null) row.number!,
          if (row.setName != null) row.setName!,
        ].join(' ');
        final hits = await CardCatalogService.search(
          query,
          subcategory: subcategory,
          pokemonLang: pokemonLang,
        );
        final hit = _pickBestHit(hits, row);
        if (hit == null) {
          failed++;
          if (errors.length < 8) {
            errors.add('${row.name}: introuvable dans le catalogue');
          }
          continue;
        }

        final card =
            CardCatalogService.catalogCardFromSearchHit(hit, subcategory);
        final key =
            UserCardCollectionService.catalogKeyForTcgCard(card, subcategory);
        if (known.contains(key)) {
          skipped++;
          continue;
        }

        final meta = CardCatalogService.metadataFromTcgCard(card, subcategory);
        meta['import_source'] = 'tcg_csv';

        final item = CollectionItem(
          id: '',
          title: card.name.trim().isEmpty ? row.name : card.name.trim(),
          category: CollectionCategory.card,
          subcategory: subcategory.storageDbValue,
          metadata: meta,
          imageUrl: card.imageUrl,
          isWishlist: row.wishlist,
          quantity: row.quantity,
          addedBy: userId,
        );
        await client.from('collection_items').insert(
              item.toInsertJson(
                isWishlist: row.wishlist,
                locationUserId: row.wishlist ? null : userId,
                addedBy: userId,
              ),
            );
        known.add(key);
        imported++;
        await Future<void>.delayed(const Duration(milliseconds: 120));
      } catch (e) {
        failed++;
        if (errors.length < 8) errors.add('${row.name}: $e');
      }
    }

    if (imported > 0) CollectionRefresh.instance.bump();
    return ExternalImportResult(
      imported: imported,
      skipped: skipped,
      failed: failed,
      errors: errors,
      sourceTotal: rows.length,
      batchLimit: limit,
      remaining: remaining,
    );
  }

  static Map<String, String>? _pickBestHit(
    List<Map<String, String>> hits,
    TcgCsvImportRow row,
  ) {
    if (hits.isEmpty) return null;
    final num = (row.number ?? '').toLowerCase().trim();
    final set = (row.setName ?? '').toLowerCase().trim();

    bool numberMatches(Map<String, String> h) {
      if (num.isEmpty) return false;
      final cn = (h['card_number'] ?? '').toLowerCase().trim();
      if (cn.isEmpty) return false;
      if (cn == num) return true;
      final left = cn.split('/').first.trim();
      return left == num;
    }

    bool setMatches(Map<String, String> h) {
      if (set.isEmpty) return true;
      final sn = (h['set_name'] ?? '').toLowerCase();
      final sc = (h['set_code'] ?? '').toLowerCase();
      return sn.contains(set) || set.contains(sn) || sc == set;
    }

    if (num.isNotEmpty) {
      for (final h in hits) {
        if (numberMatches(h) && setMatches(h)) return h;
      }
      for (final h in hits) {
        if (numberMatches(h)) return h;
      }
    }
    if (set.isNotEmpty) {
      for (final h in hits) {
        if (setMatches(h)) return h;
      }
    }
    return hits.first;
  }

  static int _col(List<String> header, List<String> names) {
    for (var i = 0; i < header.length; i++) {
      if (names.contains(header[i])) return i;
    }
    return -1;
  }

  static List<List<String>> _splitCsvLines(String raw) {
    final text = raw.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
    final rows = <List<String>>[];
    var row = <String>[];
    final cell = StringBuffer();
    var inQuotes = false;
    for (var i = 0; i < text.length; i++) {
      final ch = text[i];
      if (inQuotes) {
        if (ch == '"') {
          if (i + 1 < text.length && text[i + 1] == '"') {
            cell.write('"');
            i++;
          } else {
            inQuotes = false;
          }
        } else {
          cell.write(ch);
        }
      } else if (ch == '"') {
        inQuotes = true;
      } else if (ch == ',') {
        row.add(cell.toString());
        cell.clear();
      } else if (ch == '\n') {
        row.add(cell.toString());
        cell.clear();
        if (row.any((c) => c.trim().isNotEmpty)) rows.add(row);
        row = [];
      } else {
        cell.write(ch);
      }
    }
    row.add(cell.toString());
    if (row.any((c) => c.trim().isNotEmpty)) rows.add(row);
    return rows;
  }
}
