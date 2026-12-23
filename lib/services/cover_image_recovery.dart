import 'package:flutter/painting.dart';

import '../widgets/fail_safe_network_image.dart';
import 'cover_proxy_queue.dart';

/// URLs de jaquettes affichées pendant la session, pour les ré-évincer
/// après un échec réseau ou un retour PWA.
final Set<String> _trackedCoverUrls = <String>{};

void trackCoverUrl(String url) {
  if (url.isEmpty) return;
  _trackedCoverUrls.add(url);
}

/// Retire du [ImageCache] les clés réseau en échec et lève le coupe-circuit.
void evictFailedCoverImages({Iterable<String>? urls}) {
  final targets = urls ?? _trackedCoverUrls;
  final cache = PaintingBinding.instance.imageCache;
  for (final url in targets) {
    if (url.isEmpty) continue;
    cache.evict(NetworkImage(url));
  }
  clearFailedImageUrls();
  CoverProxyQueue.instance.clearFailures();
}
