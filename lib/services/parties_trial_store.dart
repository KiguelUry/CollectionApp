import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'collection_local_cache.dart';
import 'inventory_service.dart';

typedef Doc = Map<String, dynamic>;

/// Réglages de l'essai Parties 2.0, rattachés au compte : feuilles et
/// conditions avec le jeu (`metadata.parties_v2`), couleurs et groupes avec le
/// profil. L'appareil n'en garde qu'une copie pour le hors-ligne.
class PartiesTrialStore {
  /// [itemId] nul : le document du profil. [live] : métadonnées en mémoire du
  /// jeu, tenues à jour pour qu'un autre enregistrement ne l'efface pas.
  PartiesTrialStore({this.itemId, this.live});

  final String? itemId;
  final Map<String, dynamic>? live;

  static const _field = 'parties_v2';

  /// Les envois partent dans l'ordre des modifications.
  static Future<void>? _queue;
  int _revision = 0;

  SupabaseClient? get _client {
    try {
      return Supabase.instance.client;
    } catch (_) {
      return null;
    }
  }

  String get _key =>
      'parties_v2_doc_${_client?.auth.currentUser?.id ?? 'local'}_'
      '${itemId ?? 'profile'}';
  String get _dirtyKey => '${_key}_dirty';
  String get _syncedKey => '${_key}_synced';

  /// Une partie et une feuille réécrivent le même bloc du jeu : l'une après
  /// l'autre, jamais en même temps.
  static Future<void> locked(Future<void> Function() write) {
    final previous = _queue;
    final result = previous == null ? write() : previous.then((_) => write());
    final tail = result.then((_) {}, onError: (_) {});
    _queue = tail;
    tail.whenComplete(() {
      if (identical(_queue, tail)) _queue = null;
    });
    return result;
  }

  /// La copie de l'appareil, ou les anciennes clés d'avant le compte.
  Future<Doc> local() async {
    final prefs = await SharedPreferences.getInstance();
    final cached = _decode(prefs.getString(_key));
    if (cached != null) return cached;
    Object? read(String key) {
      try {
        return jsonDecode(prefs.getString(key) ?? 'null');
      } catch (_) {
        return null;
      }
    }

    if (itemId == null) {
      return {
        'favcolors': ?read('parties_v2_favcolors'),
        'groups': ?read('parties_v2_groups'),
      };
    }
    final prefix = 'parties_v2_conditions_${itemId}_';
    final conditions = {
      for (final key in prefs.getKeys())
        if (key.startsWith(prefix)) key.substring(prefix.length): ?read(key),
    };
    return {
      'sheets': ?read('parties_v2_sheets_$itemId'),
      if (conditions.isNotEmpty) 'conditions': conditions,
    };
  }

  /// Aligne l'appareil et le compte. Rend null quand il n'y a rien à changer
  /// (hors ligne, ou modification faite entre-temps).
  Future<Doc?> sync() async {
    final revision = _revision;
    try {
      final mine = await local();
      final remote = await _fetch();
      final prefs = await SharedPreferences.getInstance();
      if (revision != _revision) return null;
      final Doc next;
      if (remote == null || (prefs.getBool(_dirtyKey) ?? false)) {
        next = mine;
      } else if (prefs.getBool(_syncedKey) ?? false) {
        next = remote;
      } else {
        next = merge(remote, mine);
      }
      await prefs.setString(_key, jsonEncode(next));
      if (next.isNotEmpty && jsonEncode(next) != jsonEncode(remote)) {
        await _send(next);
      } else {
        await prefs.setBool(_syncedKey, true);
      }
      return next;
    } catch (_) {
      return null;
    }
  }

  Future<void> save(Doc doc) async {
    _revision++;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, jsonEncode(doc));
    await prefs.setBool(_dirtyKey, true);
    await _send(doc);
  }

  Future<void> _send(Doc doc) => locked(() async {
        try {
          await _push(doc);
          final prefs = await SharedPreferences.getInstance();
          await prefs.setBool(_syncedKey, true);
          if (prefs.getString(_key) == jsonEncode(doc)) {
            await prefs.remove(_dirtyKey);
          }
        } catch (_) {
          // Hors ligne : la copie reste marquée à envoyer.
        }
      });

  /// Premier passage d'un appareil : on réunit, le compte primant.
  static Doc merge(Doc remote, Doc mine) {
    final out = <String, dynamic>{...mine, ...remote};
    for (final key in mine.keys) {
      final a = remote[key];
      final b = mine[key];
      if (a is Map && b is Map) {
        out[key] = {...b, ...a};
      } else if (a is List && b is List) {
        final names = {for (final e in a) (e as Map)['name']};
        out[key] = [
          ...a,
          for (final e in b)
            if (!names.contains((e as Map)['name'])) e,
        ];
      }
    }
    return out;
  }

  static Doc? _decode(Object? raw) {
    if (raw is! String) return null;
    try {
      return Map<String, dynamic>.from(jsonDecode(raw) as Map);
    } catch (_) {
      return null;
    }
  }

  /// Métadonnées fraîches d'un seul jeu (le cache peut dater).
  Future<Map<String, dynamic>> _itemMetadata(SupabaseClient client) async {
    final row = await client
        .from('collection_items')
        .select('metadata')
        .eq('id', itemId!)
        .single();
    return Map<String, dynamic>.from(row['metadata'] as Map? ?? {});
  }

  Future<Doc?> _fetch() async {
    final client = _client;
    if (client?.auth.currentUser == null) throw StateError('hors compte');
    if (itemId == null) {
      final user = (await client!.auth.getUser()).user;
      return _decode(user?.userMetadata?[_field]);
    }
    final raw = (await _itemMetadata(client!))[_field];
    return raw is Map ? Map<String, dynamic>.from(raw) : null;
  }

  Future<void> _push(Doc doc) async {
    final client = _client;
    if (client?.auth.currentUser == null) throw StateError('hors compte');
    if (itemId == null) {
      await client!.auth.updateUser(
        UserAttributes(data: {_field: jsonEncode(doc)}),
      );
      return;
    }
    final meta = await _itemMetadata(client!);
    meta[_field] = doc;
    final updated = await client
        .from('collection_items')
        .update({'metadata': meta})
        .eq('id', itemId!)
        .select('id');
    if (updated.isEmpty) throw StateError('jeu non modifiable');
    live?[_field] = doc;
    InventoryService.patchRow(itemId!, (row) => row['metadata'] = meta);
    await CollectionLocalCache.patchItemMetadata(itemId!, meta);
  }
}
