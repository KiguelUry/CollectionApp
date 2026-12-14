import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:http/http.dart' as http;

import '../models/collection_category.dart';
import '../models/collection_item.dart';
import '../utils/media_catalog_clean.dart';
import 'inventory_service.dart';
import 'musicbrainz_service.dart';
import 'rolling_stone_catalog.dart';

enum MediaJournalKind { rollingStone, award, concert }

class MediaJournalEntry {
  final MediaJournalKind kind;
  final String title;
  final String? subtitle;
  final DateTime? date;
  final String? imageUrl;
  final String? artist;
  final int? rsRank;
  final String? url;

  const MediaJournalEntry({
    required this.kind,
    required this.title,
    this.subtitle,
    this.date,
    this.imageUrl,
    this.artist,
    this.rsRank,
    this.url,
  });
}

/// Fil journal : Rolling Stone (local) + awards Wikidata + concerts Ticketmaster.
class MediaJournalService {
  MediaJournalService._();
  static final instance = MediaJournalService._();

  static const _cacheTtl = Duration(minutes: 15);

  List<MediaJournalEntry>? _cachedFeed;
  DateTime? _cachedAt;
  Future<List<MediaJournalEntry>>? _inFlight;

  static String? get ticketmasterApiKey {
    final v = dotenv.env['TICKETMASTER_API_KEY']?.trim();
    if (v == null || v.isEmpty) return null;
    return v;
  }

  static bool get ticketmasterConfigured => ticketmasterApiKey != null;

  void invalidateCache() {
    _cachedFeed = null;
    _cachedAt = null;
  }

  Future<List<MediaJournalEntry>> loadFeed({
    int maxPerSource = 24,
    bool force = false,
  }) async {
    final now = DateTime.now();
    if (!force &&
        _cachedFeed != null &&
        _cachedAt != null &&
        now.difference(_cachedAt!) < _cacheTtl) {
      return _cachedFeed!;
    }
    if (!force && _inFlight != null) return _inFlight!;

    final future = _buildFeed(maxPerSource: maxPerSource);
    _inFlight = future;
    // Met à jour le cache même si l’UI a déjà timeout.
    unawaited(
      future.then((entries) {
        if (entries.isNotEmpty) {
          _cachedFeed = entries;
          _cachedAt = DateTime.now();
        }
      }),
    );
    try {
      final entries = await future.timeout(
        const Duration(seconds: 18),
        onTimeout: () => _cachedFeed ?? const <MediaJournalEntry>[],
      );
      if (entries.isNotEmpty) {
        _cachedFeed = entries;
        _cachedAt = DateTime.now();
      }
      return entries.isNotEmpty ? entries : (_cachedFeed ?? entries);
    } finally {
      if (identical(_inFlight, future)) _inFlight = null;
    }
  }

  Future<List<MediaJournalEntry>> _buildFeed({required int maxPerSource}) async {
    final rows = await InventoryService()
        .fetchRows(category: CollectionCategory.media.dbValue)
        .timeout(const Duration(seconds: 8), onTimeout: () => const []);
    final owned = rows
        .map(CollectionItem.fromJson)
        .where((i) => !i.isWishlist && !i.isSold)
        .toList();

    final artists = <String>{};
    for (final i in owned) {
      final a = cleanDiscogsArtistName(
        i.metadata?['artist']?.toString() ?? '',
      );
      if (a.isNotEmpty) artists.add(a);
    }
    final artistList = artists.toList()..shuffle();

    // RS local d’abord, awards + concerts en parallèle.
    final rs = await _rsEntries(owned, maxPerSource.clamp(1, 12));
    final awardArtists = artistList.take(4).toList();
    final awardsF = _awardEntries(awardArtists, maxPerSource.clamp(1, 6));
    final concertsF = ticketmasterConfigured
        ? _concertEntriesTicketmaster(
            artistList.take(4).toList(),
            maxPerSource.clamp(1, 6),
          )
        : _concertEntriesMusicBrainz(
            artistList.take(2).toList(),
            maxPerSource.clamp(1, 4),
          );

    final extras = await Future.wait([awardsF, concertsF]);
    final entries = <MediaJournalEntry>[...rs, ...extras[0], ...extras[1]];

    entries.sort((a, b) {
      final da = a.date ?? DateTime.fromMillisecondsSinceEpoch(0);
      final db = b.date ?? DateTime.fromMillisecondsSinceEpoch(0);
      final byDate = db.compareTo(da);
      if (byDate != 0) return byDate;
      return a.title.compareTo(b.title);
    });
    return entries;
  }

  /// Aperçu hub : RS local uniquement (rapide). Awards/concerts = écran Journal.
  Future<List<MediaJournalEntry>> loadHubTeaser({int max = 3}) async {
    if (_cachedFeed != null && _cachedFeed!.isNotEmpty) {
      return _pickTeaser(_cachedFeed!, max);
    }
    try {
      final rows = await InventoryService()
          .fetchRows(category: CollectionCategory.media.dbValue)
          .timeout(const Duration(seconds: 6), onTimeout: () => const []);
      final owned = rows
          .map(CollectionItem.fromJson)
          .where((i) => !i.isWishlist && !i.isSold)
          .toList();
      final rs = await _rsEntries(owned, max.clamp(1, 8));
      return rs.take(max).toList();
    } catch (_) {
      return const [];
    }
  }

  /// Aperçu complet (cache feed ou build).
  Future<List<MediaJournalEntry>> loadTeaser({int max = 3}) async {
    final feed = await loadFeed(maxPerSource: 6);
    return _pickTeaser(feed, max);
  }

  List<MediaJournalEntry> _pickTeaser(List<MediaJournalEntry> feed, int max) {
    final picked = <MediaJournalEntry>[];
    MediaJournalEntry? firstOf(MediaJournalKind k) {
      for (final e in feed) {
        if (e.kind == k) return e;
      }
      return null;
    }

    for (final k in MediaJournalKind.values) {
      final e = firstOf(k);
      if (e != null) picked.add(e);
      if (picked.length >= max) break;
    }
    if (picked.length < max) {
      for (final e in feed) {
        if (picked.any(
          (p) => p.kind == e.kind && p.title == e.title,
        )) {
          continue;
        }
        picked.add(e);
        if (picked.length >= max) break;
      }
    }
    return picked;
  }

  Future<List<MediaJournalEntry>> _concertEntriesMusicBrainz(
    List<String> artists,
    int max,
  ) async {
    final out = <MediaJournalEntry>[];
    for (final artist in artists) {
      if (out.length >= max) break;
      try {
        final events = await MusicbrainzService.searchUpcomingEvents(
          artist,
          limit: 2,
        ).timeout(const Duration(seconds: 4), onTimeout: () => const []);
        for (final e in events) {
          if (out.length >= max) break;
          out.add(
            MediaJournalEntry(
              kind: MediaJournalKind.concert,
              title: e['title'] ?? 'Concert',
              subtitle: [
                artist,
                if ((e['event_type'] ?? '').isNotEmpty) e['event_type']!,
              ].join(' · '),
              artist: artist,
              date: DateTime.tryParse(e['date'] ?? ''),
              url: e['url'],
            ),
          );
        }
      } catch (e) {
        if (kDebugMode) debugPrint('MB concerts $artist: $e');
      }
      await Future<void>.delayed(const Duration(milliseconds: 900));
    }
    return out;
  }

  Future<List<MediaJournalEntry>> _rsEntries(
    List<CollectionItem> owned,
    int max,
  ) async {
    final out = <MediaJournalEntry>[];
    for (final item in owned) {
      if (out.length >= max) break;
      final artist = cleanDiscogsArtistName(
        item.metadata?['artist']?.toString() ?? '',
      );
      final rank = await RollingStoneCatalog.rankFor(
        artist: artist,
        title: item.title,
      );
      if (rank == null) continue;
      out.add(
        MediaJournalEntry(
          kind: MediaJournalKind.rollingStone,
          title: item.title,
          subtitle: artist.isEmpty
              ? 'Rolling Stone #$rank'
              : '$artist · Rolling Stone #$rank',
          artist: artist.isEmpty ? null : artist,
          imageUrl: item.imageUrl,
          rsRank: rank,
          date: DateTime(2023, 1, 1).subtract(Duration(days: rank)),
        ),
      );
    }
    out.sort((a, b) => (a.rsRank ?? 999).compareTo(b.rsRank ?? 999));
    return out;
  }

  Future<List<MediaJournalEntry>> _awardEntries(
    List<String> artists,
    int max,
  ) async {
    if (artists.isEmpty) return const [];
    final out = <MediaJournalEntry>[];
    for (final artist in artists) {
      if (out.length >= max) break;
      try {
        final awards = await _wikidataAwardsForArtist(artist)
            .timeout(const Duration(seconds: 5), onTimeout: () => const []);
        for (final a in awards) {
          if (out.length >= max) break;
          out.add(a);
        }
      } catch (e) {
        if (kDebugMode) debugPrint('Wikidata awards $artist: $e');
      }
      await Future<void>.delayed(const Duration(milliseconds: 350));
    }
    return out;
  }

  Future<List<MediaJournalEntry>> _wikidataAwardsForArtist(
    String artist,
  ) async {
    final safe = artist.replaceAll(r'\', r'\\').replaceAll('"', r'\"');
    final query = '''
SELECT DISTINCT ?awardLabel ?year WHERE {
  ?person wdt:P31 wd:Q5 ;
          rdfs:label "$safe"@en ;
          p:P166 ?stmt .
  ?stmt ps:P166 ?award .
  ?award (wdt:P31/wdt:P279*) wd:Q41254 .
  OPTIONAL { ?stmt pq:P585 ?date . BIND(YEAR(?date) AS ?year) }
  SERVICE wikibase:label { bd:serviceParam wikibase:language "en,fr". }
}
LIMIT 4
''';
    final uri = Uri.https('query.wikidata.org', '/sparql', {
      'format': 'json',
      'query': query,
    });
    final res = await http.get(
      uri,
      headers: const {
        'Accept': 'application/sparql-results+json',
        'User-Agent': 'PalomaCollectionApp/1.0 (music journal)',
      },
    );
    if (res.statusCode != 200) return const [];
    final data = jsonDecode(res.body) as Map<String, dynamic>;
    final bindings =
        (data['results'] as Map?)?['bindings'] as List? ?? const [];
    final out = <MediaJournalEntry>[];
    for (final b in bindings) {
      if (b is! Map) continue;
      final award =
          ((b['awardLabel'] as Map?)?['value']?.toString() ?? '').trim();
      if (award.isEmpty) continue;
      final yearRaw = (b['year'] as Map?)?['value']?.toString();
      final year = int.tryParse(yearRaw ?? '');
      out.add(
        MediaJournalEntry(
          kind: MediaJournalKind.award,
          title: award,
          subtitle: year == null ? artist : '$artist · $year',
          artist: artist,
          date: year == null ? null : DateTime(year, 2, 1),
        ),
      );
    }
    return out;
  }

  Future<List<MediaJournalEntry>> _concertEntriesTicketmaster(
    List<String> artists,
    int max,
  ) async {
    final key = ticketmasterApiKey;
    if (key == null || artists.isEmpty) return const [];
    final out = <MediaJournalEntry>[];
    for (final artist in artists) {
      if (out.length >= max) break;
      try {
        final uri = Uri.https(
          'app.ticketmaster.com',
          '/discovery/v2/events.json',
          {
            'apikey': key,
            'keyword': artist,
            'classificationName': 'music',
            'size': '3',
            'sort': 'date,asc',
          },
        );
        final res = await http
            .get(uri)
            .timeout(const Duration(seconds: 5));
        if (res.statusCode != 200) continue;
        final data = jsonDecode(res.body) as Map<String, dynamic>;
        final embedded = data['_embedded'];
        if (embedded is! Map) continue;
        final events = embedded['events'];
        if (events is! List) continue;
        for (final e in events) {
          if (out.length >= max) break;
          if (e is! Map) continue;
          final name = e['name']?.toString() ?? 'Concert';
          final url = e['url']?.toString();
          final dates = e['dates'];
          DateTime? when;
          if (dates is Map) {
            final start = dates['start'];
            if (start is Map) {
              final local = start['localDate']?.toString();
              if (local != null) when = DateTime.tryParse(local);
            }
          }
          String? venue;
          final emb = e['_embedded'];
          if (emb is Map) {
            final venues = emb['venues'];
            if (venues is List && venues.isNotEmpty && venues.first is Map) {
              final v = venues.first as Map;
              final city = (v['city'] as Map?)?['name']?.toString();
              final vName = v['name']?.toString();
              venue = [
                if (vName != null && vName.isNotEmpty) vName,
                if (city != null && city.isNotEmpty) city,
              ].join(' · ');
            }
          }
          String? image;
          final images = e['images'];
          if (images is List && images.isNotEmpty && images.first is Map) {
            image = (images.first as Map)['url']?.toString();
          }
          out.add(
            MediaJournalEntry(
              kind: MediaJournalKind.concert,
              title: name,
              subtitle: [
                artist,
                if (venue != null && venue.isNotEmpty) venue,
              ].join(' · '),
              artist: artist,
              date: when,
              imageUrl: image,
              url: url,
            ),
          );
        }
      } catch (e) {
        if (kDebugMode) debugPrint('Ticketmaster $artist: $e');
      }
      await Future<void>.delayed(const Duration(milliseconds: 200));
    }
    return out;
  }
}
