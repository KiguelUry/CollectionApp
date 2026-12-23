import 'dart:async';

import 'package:flutter/material.dart';

import '../services/image_resume_service.dart';

const coverRetryDelays = <Duration>[
  Duration(milliseconds: 400),
  Duration(milliseconds: 1200),
];

const int coverMaxRetries = 2;

/// Coupe-circuit anti-boucle : URL en échec non redemandée pendant un TTL.
/// Les 502 MangaDex/proxy sont souvent transitoires (rafale) → TTL court.
final Map<String, DateTime> _failedUntil = <String, DateTime>{};

const _kHardFailTtl = Duration(hours: 6);
const _kSoftFailTtl = Duration(seconds: 45);

void markImageUrlFailed(String url, {bool soft = false}) {
  _failedUntil[url] = DateTime.now().add(soft ? _kSoftFailTtl : _kHardFailTtl);
  ImageResumeService.instance.noteFailure();
}

/// Vide le coupe-circuit (ex. au retour au premier plan).
void clearFailedImageUrls() => _failedUntil.clear();

bool isImageUrlFailed(String url) {
  final until = _failedUntil[url];
  if (until == null) return false;
  if (DateTime.now().isAfter(until)) {
    _failedUntil.remove(url);
    return false;
  }
  return true;
}

/// Compat historique : API [Set]-like pour les checks existants.
final kFailedImageUrls = _FailedUrlFacade();

class _FailedUrlFacade {
  bool contains(Object? element) {
    if (element is! String) return false;
    return isImageUrlFailed(element);
  }

  bool add(String value) {
    markImageUrlFailed(value, soft: false);
    return true;
  }

  void clear() => _failedUntil.clear();
}

/// Évince la clé [ImageCache] d'une URL en échec pour ne pas recoller l'erreur.
void evictNetworkImageKey(String url) {
  PaintingBinding.instance.imageCache.evict(NetworkImage(url));
}

/// [Image.network] avec coupe-circuit et retry limité.
class FailSafeNetworkImage extends StatefulWidget {
  final String url;
  final double? width;
  final double? height;
  final BoxFit fit;
  final FilterQuality filterQuality;
  final bool gaplessPlayback;
  final int? cacheWidth;
  final int? cacheHeight;
  final Widget Function(BuildContext context) placeholder;
  final Widget Function(
    BuildContext context,
    Widget child,
    ImageChunkEvent? progress,
  )? loadingBuilder;

  const FailSafeNetworkImage({
    super.key,
    required this.url,
    required this.placeholder,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.filterQuality = FilterQuality.low,
    this.gaplessPlayback = false,
    this.cacheWidth,
    this.cacheHeight,
    this.loadingBuilder,
  });

  @override
  State<FailSafeNetworkImage> createState() => _FailSafeNetworkImageState();
}

class _FailSafeNetworkImageState extends State<FailSafeNetworkImage> {
  late bool _failed;
  int _attempt = 0;
  int _seenGeneration = 0;
  Timer? _retryTimer;
  bool _handlingError = false;

  @override
  void initState() {
    super.initState();
    _failed = isImageUrlFailed(widget.url);
    _seenGeneration = ImageResumeService.instance.generation;
    ImageResumeService.instance.addListener(_onResume);
  }

  @override
  void dispose() {
    _retryTimer?.cancel();
    ImageResumeService.instance.removeListener(_onResume);
    super.dispose();
  }

  void _onResume() {
    final gen = ImageResumeService.instance.generation;
    if (gen == _seenGeneration) return;
    _seenGeneration = gen;
    _retryTimer?.cancel();
    _handlingError = false;
    if (!mounted) return;
    setState(() {
      _failed = false;
      _attempt = 0;
    });
  }

  @override
  void didUpdateWidget(covariant FailSafeNetworkImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url) {
      _retryTimer?.cancel();
      _failed = isImageUrlFailed(widget.url);
      _attempt = 0;
    }
  }

  void _onError() {
    if (_handlingError || _failed) return;
    _handlingError = true;
    evictNetworkImageKey(widget.url);
    if (_attempt < coverMaxRetries) {
      final delay = coverRetryDelays[_attempt.clamp(0, coverRetryDelays.length - 1)];
      _attempt += 1;
      _retryTimer?.cancel();
      _retryTimer = Timer(delay, () {
        if (!mounted) return;
        _handlingError = false;
        setState(() {});
      });
      return;
    }
    markImageUrlFailed(widget.url, soft: true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_failed) setState(() => _failed = true);
    });
  }

  @override
  Widget build(BuildContext context) {
    final uri = Uri.tryParse(widget.url);
    final http = uri != null &&
        (uri.scheme == 'http' || uri.scheme == 'https') &&
        uri.host.isNotEmpty;
    if (_failed || !http || isImageUrlFailed(widget.url)) {
      return widget.placeholder(context);
    }

    return Image.network(
      widget.url,
      key: ValueKey('img-${widget.url}-$_attempt-$_seenGeneration'),
      width: widget.width,
      height: widget.height,
      fit: widget.fit,
      filterQuality: widget.filterQuality,
      gaplessPlayback: widget.gaplessPlayback,
      cacheWidth: widget.cacheWidth,
      cacheHeight: widget.cacheHeight,
      errorBuilder: (_, _, _) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _onError();
        });
        return widget.placeholder(context);
      },
      loadingBuilder: widget.loadingBuilder == null
          ? null
          : (context, child, progress) =>
              widget.loadingBuilder!(context, child, progress),
    );
  }
}
