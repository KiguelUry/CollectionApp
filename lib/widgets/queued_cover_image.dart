import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../services/cover_proxy_queue.dart';
import '../services/image_resume_service.dart';

/// Affiche une couverture en passant par [CoverProxyQueue] (plafond + retry).
class QueuedCoverImage extends StatefulWidget {
  final String url;
  final double? width;
  final double? height;
  final BoxFit fit;
  final FilterQuality filterQuality;
  final int? cacheWidth;
  final Widget Function(BuildContext context) placeholder;

  const QueuedCoverImage({
    super.key,
    required this.url,
    required this.placeholder,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.filterQuality = FilterQuality.low,
    this.cacheWidth,
  });

  @override
  State<QueuedCoverImage> createState() => _QueuedCoverImageState();
}

class _QueuedCoverImageState extends State<QueuedCoverImage> {
  Uint8List? _bytes;
  bool _failed = false;
  int _seenGeneration = 0;

  @override
  void initState() {
    super.initState();
    _seenGeneration = ImageResumeService.instance.generation;
    ImageResumeService.instance.addListener(_onResume);
    _load(rebuild: false);
  }

  @override
  void dispose() {
    ImageResumeService.instance.removeListener(_onResume);
    super.dispose();
  }

  void _onResume() {
    final gen = ImageResumeService.instance.generation;
    if (gen == _seenGeneration) return;
    _seenGeneration = gen;
    _bytes = null;
    _failed = false;
    _load(rebuild: true);
  }

  @override
  void didUpdateWidget(covariant QueuedCoverImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url) {
      _bytes = null;
      _failed = false;
      _load(rebuild: false);
    }
  }

  Future<void> _load({required bool rebuild}) async {
    final url = widget.url;
    final cached = CoverProxyQueue.instance.cachedBytes(url);
    if (cached != null) {
      _bytes = cached;
      _failed = false;
      if (rebuild && mounted) setState(() {});
      return;
    }
    final bytes = await CoverProxyQueue.instance.load(url);
    if (!mounted || widget.url != url) return;
    setState(() {
      _bytes = bytes;
      _failed = bytes == null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final bytes = _bytes;
    if (_failed || bytes == null) {
      return widget.placeholder(context);
    }
    return Image.memory(
      bytes,
      width: widget.width,
      height: widget.height,
      fit: widget.fit,
      filterQuality: widget.filterQuality,
      cacheWidth: widget.cacheWidth,
      gaplessPlayback: true,
      errorBuilder: (_, _, _) => widget.placeholder(context),
    );
  }
}
