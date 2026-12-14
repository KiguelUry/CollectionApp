import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Classement Rolling Stone 500 (dataset ouvert 2023) — match local artiste/titre.
class RollingStoneCatalog {
  static List<_RsEntry>? _cache;

  static Future<void> ensureLoaded() async {
    if (_cache != null) return;
    try {
      final raw =
          await rootBundle.loadString('assets/data/rolling_stone_500.json');
      final list = jsonDecode(raw) as List<dynamic>;
      _cache = [
        for (final e in list)
          if (e is Map)
            _RsEntry(
              rank: (e['rank'] as num?)?.toInt() ?? 0,
              artist: _norm(e['artist']?.toString() ?? ''),
              album: _norm(e['album']?.toString() ?? ''),
              displayArtist: (e['artist']?.toString() ?? '').trim(),
              displayAlbum: (e['album']?.toString() ?? '').trim(),
            ),
      ]..removeWhere((e) => e.rank <= 0 || e.artist.isEmpty || e.album.isEmpty);
    } catch (e) {
      if (kDebugMode) debugPrint('Rolling Stone catalog: $e');
      _cache = const [];
    }
  }

  static String _norm(String s) {
    var t = s.toLowerCase().trim();
    t = t.replaceAll(RegExp(r"[’']"), "'");
    t = t.replaceAll(RegExp(r'[^a-z0-9]+'), ' ');
    t = t.replaceAll(RegExp(r'\s+'), ' ').trim();
    // Articles / bruit fréquent.
    for (final prefix in const ['the ', 'a ', 'an ', 'le ', 'la ', 'les ']) {
      if (t.startsWith(prefix)) t = t.substring(prefix.length);
    }
    return t;
  }

  /// Rang 1–500 si match, sinon null.
  static Future<int?> rankFor({
    required String artist,
    required String title,
  }) async {
    await ensureLoaded();
    final entries = _cache ?? const [];
    if (entries.isEmpty) return null;
    final a = _norm(artist);
    final t = _norm(title);
    if (a.isEmpty || t.isEmpty) return null;

    for (final e in entries) {
      if (e.artist == a && (e.album == t || e.album.contains(t) || t.contains(e.album))) {
        return e.rank;
      }
    }
    // Match souple : artiste contenu + titre contenu.
    for (final e in entries) {
      if ((e.artist.contains(a) || a.contains(e.artist)) &&
          (e.album.contains(t) || t.contains(e.album))) {
        return e.rank;
      }
    }
    return null;
  }

  /// Classement entier (pour écran Top 500).
  static Future<List<({int rank, String artist, String album})>> allEntries() async {
    await ensureLoaded();
    final entries = [...(_cache ?? const <_RsEntry>[])]
      ..sort((a, b) => a.rank.compareTo(b.rank));
    return [
      for (final e in entries)
        (
          rank: e.rank,
          artist: e.displayArtist.isNotEmpty ? e.displayArtist : e.artist,
          album: e.displayAlbum.isNotEmpty ? e.displayAlbum : e.album,
        ),
    ];
  }

  static Future<List<Map<String, String>>> annotateAlbums(
    List<Map<String, String>> albums, {
    String? artistFallback,
  }) async {
    await ensureLoaded();
    final out = <Map<String, String>>[];
    for (final a in albums) {
      final artist = (a['artist'] ?? artistFallback ?? '').trim();
      final title = (a['title'] ?? '').trim();
      final rank = await rankFor(artist: artist, title: title);
      if (rank == null) {
        out.add(a);
      } else {
        out.add({...a, 'rolling_stone_rank': '$rank'});
      }
    }
    return out;
  }
}

class _RsEntry {
  final int rank;
  final String artist;
  final String album;
  final String displayArtist;
  final String displayAlbum;

  const _RsEntry({
    required this.rank,
    required this.artist,
    required this.album,
    this.displayArtist = '',
    this.displayAlbum = '',
  });
}
