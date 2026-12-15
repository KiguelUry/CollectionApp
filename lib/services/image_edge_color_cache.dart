import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:ui' as ui;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../utils/cover_image_url.dart';

/// Extrait la couleur RGB dominante des bords d'une jaquette (cache mémoire + prefs).
///
/// Décodage via [ResizeImage] 24×24 + file max 4 pour garder un scroll fluide.
class ImageEdgeColorCache {
  ImageEdgeColorCache._();
  static final ImageEdgeColorCache instance = ImageEdgeColorCache._();

  static const prefsKey = 'img_edge_colors_v1';
  static const fallback = Color(0xFF1A1A1F);
  static const _sampleSize = 24;
  /// Desktop/web large : 2. Mobile : forcé à 1 via [setMobileThrottle].
  static int _maxWorkers = 2;
  static bool _mobileThrottle = false;

  /// Sur mobile, 1 extraction à la fois (après transitions).
  static void setMobileThrottle(bool enabled) {
    _mobileThrottle = enabled;
    _maxWorkers = enabled ? 1 : 2;
  }
  static const _quantStep = 12;

  final Map<String, Color> _memory = {};
  final Map<String, Completer<Color>> _waiters = {};
  final Queue<_EdgeJob> _queue = Queue<_EdgeJob>();
  int _workers = 0;
  bool _prefsLoaded = false;
  Future<void>? _prefsFuture;

  Color? cached(String imageUrl) {
    final key = _key(imageUrl);
    return _memory[key];
  }

  Future<void> ensurePrefsLoaded() {
    return _prefsFuture ??= _loadPrefs();
  }

  Future<void> _loadPrefs() async {
    if (_prefsLoaded) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(prefsKey);
      if (raw != null && raw.isNotEmpty) {
        final map = jsonDecode(raw) as Map<String, dynamic>;
        for (final e in map.entries) {
          final v = e.value;
          if (v is int) {
            _memory.putIfAbsent(e.key, () => Color(v));
          } else if (v is String) {
            final parsed = int.tryParse(v);
            if (parsed != null) {
              _memory.putIfAbsent(e.key, () => Color(parsed));
            }
          }
        }
      }
    } catch (e) {
      if (kDebugMode) debugPrint('ImageEdgeColorCache load: $e');
    }
    _prefsLoaded = true;
  }

  Future<void> _persist() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      // Cap persistence to avoid huge prefs payloads
      final entries = _memory.entries.take(800).toList();
      await prefs.setString(
        prefsKey,
        jsonEncode({for (final e in entries) e.key: e.value.toARGB32()}),
      );
    } catch (_) {}
  }

  String _key(String url) => coverUrlForDisplay(url, large: false);

  /// Retourne immédiatement le cache si dispo, sinon enqueue l'extraction.
  Future<Color> resolve(
    String imageUrl, {
    void Function(Color color)? onResolved,
  }) async {
    await ensurePrefsLoaded();
    final key = _key(imageUrl);
    final hit = _memory[key];
    if (hit != null) {
      onResolved?.call(hit);
      return hit;
    }

    final existing = _waiters[key];
    if (existing != null) {
      final c = await existing.future;
      onResolved?.call(c);
      return c;
    }

    final waiter = Completer<Color>();
    _waiters[key] = waiter;
    _queue.add(_EdgeJob(key, imageUrl));
    _pump();
    final color = await waiter.future;
    onResolved?.call(color);
    return color;
  }

  void _pump() {
    final limit = _mobileThrottle ? 1 : _maxWorkers;
    while (_workers < limit && _queue.isNotEmpty) {
      final job = _queue.removeFirst();
      if (_memory.containsKey(job.key)) {
        _finish(job.key, _memory[job.key]!);
        continue;
      }
      _workers++;
      _extract(job).whenComplete(() {
        _workers--;
        _pump();
      });
    }
  }

  /// Vide la file sans démarrer de nouvelles extractions (ex. pendant une route).
  void pauseQueue() {
    _queue.clear();
  }

  void _finish(String key, Color color) {
    _memory[key] = color;
    final w = _waiters.remove(key);
    if (w != null && !w.isCompleted) w.complete(color);
  }

  Future<void> _extract(_EdgeJob job) async {
    try {
      final color = await _sampleEdgeColor(job.imageUrl);
      _finish(job.key, color);
      _persist();
    } catch (e) {
      if (kDebugMode) debugPrint('ImageEdgeColorCache extract: $e');
      _finish(job.key, fallback);
    }
  }

  Future<Color> _sampleEdgeColor(String imageUrl) async {
    final thumb = gridThumbnailUrl(imageUrl, crop: false, size: 64);
    final provider = ResizeImage(
      CachedNetworkImageProvider(thumb),
      width: _sampleSize,
      height: _sampleSize,
    );

    final stream = provider.resolve(const ImageConfiguration());
    final completer = Completer<ui.Image>();
    late final ImageStreamListener listener;
    listener = ImageStreamListener(
      (info, _) {
        stream.removeListener(listener);
        if (!completer.isCompleted) completer.complete(info.image);
      },
      onError: (error, stack) {
        stream.removeListener(listener);
        if (!completer.isCompleted) completer.completeError(error, stack);
      },
    );
    stream.addListener(listener);

    final ui.Image image = await completer.future.timeout(
      const Duration(seconds: 8),
      onTimeout: () => throw TimeoutException('edge color'),
    );

    final w = image.width;
    final h = image.height;
    final bytes = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    image.dispose();
    if (bytes == null) return fallback;

    final data = bytes.buffer.asUint8List();

    // Quantization buckets → list of RGB sums
    final counts = <int, int>{};
    final sumR = <int, int>{};
    final sumG = <int, int>{};
    final sumB = <int, int>{};

    void consider(int x, int y) {
      if (x < 0 || y < 0 || x >= w || y >= h) return;
      final i = (y * w + x) * 4;
      final r = data[i];
      final g = data[i + 1];
      final b = data[i + 2];
      final a = data[i + 3];
      if (a < 180) return;
      if (r > 238 && g > 238 && b > 238) return; // white letterbox / BGG corners

      final qr = (r ~/ _quantStep) * _quantStep;
      final qg = (g ~/ _quantStep) * _quantStep;
      final qb = (b ~/ _quantStep) * _quantStep;
      final key = (qr << 16) | (qg << 8) | qb;
      counts[key] = (counts[key] ?? 0) + 1;
      sumR[key] = (sumR[key] ?? 0) + r;
      sumG[key] = (sumG[key] ?? 0) + g;
      sumB[key] = (sumB[key] ?? 0) + b;
    }

    // Perimeter: first/last 2 rows and columns
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        final onEdge = y <= 1 || y >= h - 2 || x <= 1 || x >= w - 2;
        if (onEdge) consider(x, y);
      }
    }

    if (counts.isEmpty) return fallback;

    var bestKey = counts.keys.first;
    var bestCount = 0;
    for (final e in counts.entries) {
      if (e.value > bestCount) {
        bestCount = e.value;
        bestKey = e.key;
      }
    }

    final n = counts[bestKey]!;
    return Color.fromARGB(
      255,
      (sumR[bestKey]! / n).round().clamp(0, 255),
      (sumG[bestKey]! / n).round().clamp(0, 255),
      (sumB[bestKey]! / n).round().clamp(0, 255),
    );
  }
}

class _EdgeJob {
  _EdgeJob(this.key, this.imageUrl);
  final String key;
  final String imageUrl;
}

/// Fond animé derrière une jaquette en `BoxFit.contain` (bord = couleur exacte).
class EdgeTintedCoverPad extends StatefulWidget {
  const EdgeTintedCoverPad({
    super.key,
    required this.imageUrl,
    required this.child,
    this.borderRadius = 6,
  });

  final String imageUrl;
  final Widget child;
  final double borderRadius;

  @override
  State<EdgeTintedCoverPad> createState() => _EdgeTintedCoverPadState();
}

class _EdgeTintedCoverPadState extends State<EdgeTintedCoverPad> {
  Color _bg = ImageEdgeColorCache.fallback;

  @override
  void initState() {
    super.initState();
    _resolve();
  }

  @override
  void didUpdateWidget(covariant EdgeTintedCoverPad oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.imageUrl != widget.imageUrl) {
      _bg = ImageEdgeColorCache.instance.cached(widget.imageUrl) ??
          ImageEdgeColorCache.fallback;
      _resolve();
    }
  }

  Future<void> _resolve() async {
    final cached = ImageEdgeColorCache.instance.cached(widget.imageUrl);
    if (cached != null) {
      if (mounted) setState(() => _bg = cached);
      return;
    }
    final color = await ImageEdgeColorCache.instance.resolve(widget.imageUrl);
    if (mounted) setState(() => _bg = color);
  }

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(widget.borderRadius),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
        color: _bg,
        child: widget.child,
      ),
    );
  }
}
