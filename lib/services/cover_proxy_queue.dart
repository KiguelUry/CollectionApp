import 'dart:async';
import 'dart:collection';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../utils/retry_backoff.dart';
import '../utils/web_image_proxy.dart';

class CoverFetchResult {
  final int statusCode;
  final Uint8List? bytes;
  final bool timedOut;

  const CoverFetchResult({
    required this.statusCode,
    this.bytes,
    this.timedOut = false,
  });

  bool get ok =>
      !timedOut && statusCode >= 200 && statusCode < 300 && bytes != null;
}

typedef CoverFetcher = Future<CoverFetchResult> Function(Uri uri);

/// File d’attente des couvertures catalog-proxy / MangaDex / wsrv.
///
/// Plafond de requêtes simultanées + retry court sur 429/502/503/timeout,
/// cache mémoire de session, cooldown sur échec définitif.
class CoverProxyQueue {
  CoverProxyQueue({
    this.maxConcurrent = 4,
    this.maxRetries = 2,
    CoverFetcher? fetcher,
    Future<void> Function(Duration delay)? sleep,
    this.failCooldown = const Duration(seconds: 45),
  })  : _fetcher = fetcher ?? _httpFetch,
        _sleep = sleep ?? ((d) => Future<void>.delayed(d));

  static final CoverProxyQueue instance = CoverProxyQueue();

  final int maxConcurrent;
  final int maxRetries;
  final Duration failCooldown;
  final CoverFetcher _fetcher;
  final Future<void> Function(Duration delay) _sleep;

  final Map<String, Uint8List> _sessionBytes = {};
  final Map<String, DateTime> _failUntil = {};
  final Map<String, Future<Uint8List?>> _inflight = {};
  final Queue<Completer<void>> _waiters = Queue<Completer<void>>();
  int _active = 0;
  int peakActive = 0;

  static bool needsQueue(String url) {
    final uri = Uri.tryParse(url);
    if (uri == null || uri.host.isEmpty) return false;
    final host = uri.host.toLowerCase();
    if (host.contains('mangadex.org')) return true;
    if (host == kWsrvHost) return true;
    if (url.contains('catalog-proxy') || host.contains('workers.dev')) {
      return true;
    }
    return false;
  }

  Uint8List? cachedBytes(String url) => _sessionBytes[url];

  bool isCoolingDown(String url) {
    final until = _failUntil[url];
    if (until == null) return false;
    if (DateTime.now().isAfter(until)) {
      _failUntil.remove(url);
      return false;
    }
    return true;
  }

  void clearSession() {
    _sessionBytes.clear();
    _failUntil.clear();
  }

  /// Lève le cooldown d'échec sans jeter les octets déjà en session.
  void clearFailures() => _failUntil.clear();

  Future<Uint8List?> load(String url) {
    final cached = _sessionBytes[url];
    if (cached != null) return Future<Uint8List?>.value(cached);
    if (isCoolingDown(url)) return Future<Uint8List?>.value(null);
    return _inflight.putIfAbsent(url, () async {
      try {
        return await _loadUncached(url);
      } finally {
        _inflight.remove(url);
      }
    });
  }

  Future<Uint8List?> _loadUncached(String url) async {
    await _acquire();
    try {
      CoverFetchResult? last;
      for (var attempt = 0; attempt <= maxRetries; attempt++) {
        try {
          last = await _fetcher(Uri.parse(url));
        } on TimeoutException {
          last = const CoverFetchResult(statusCode: 0, timedOut: true);
        } catch (_) {
          last = const CoverFetchResult(statusCode: 0, timedOut: true);
        }
        if (last.ok) {
          _sessionBytes[url] = last.bytes!;
          return last.bytes;
        }
        final retryable = last.timedOut ||
            isRetryableHttpStatus(last.statusCode) ||
            last.statusCode == 0;
        if (!retryable || attempt == maxRetries) break;
        await _sleep(Duration(milliseconds: 280 * (attempt + 1)));
      }
      _failUntil[url] = DateTime.now().add(failCooldown);
      return null;
    } finally {
      _release();
    }
  }

  Future<void> _acquire() async {
    if (_active < maxConcurrent) {
      _active += 1;
      if (_active > peakActive) peakActive = _active;
      return;
    }
    final waiter = Completer<void>();
    _waiters.add(waiter);
    await waiter.future;
    // Le créneau est transmis sans décrémenter `_active`, pour qu’aucun
    // autre appel ne puisse dépasser le plafond entre les deux.
    if (_active > peakActive) peakActive = _active;
  }

  void _release() {
    if (_waiters.isNotEmpty) {
      _waiters.removeFirst().complete();
      return;
    }
    _active -= 1;
  }

  static Future<CoverFetchResult> _httpFetch(Uri uri) async {
    try {
      final res = await http.get(uri).timeout(const Duration(seconds: 12));
      return CoverFetchResult(
        statusCode: res.statusCode,
        bytes: res.statusCode >= 200 && res.statusCode < 300
            ? res.bodyBytes
            : null,
      );
    } on TimeoutException {
      return const CoverFetchResult(statusCode: 0, timedOut: true);
    }
  }
}
