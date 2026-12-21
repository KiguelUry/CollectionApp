import 'dart:async';
import 'dart:html' as html;
import 'dart:js_interop';

import 'package:web/web.dart' as web;

StreamSubscription<html.Event>? _visSub;

void bindVisibilityChange(void Function() onVisible) {
  unbindVisibilityChange();
  _visSub = html.document.onVisibilityChange.listen((_) {
    if (html.document.hidden == false) onVisible();
  });
}

void unbindVisibilityChange() {
  _visSub?.cancel();
  _visSub = null;
}

Future<void> clearWebCaches() async {
  try {
    final keys = (await web.window.caches.keys().toDart).toDart;
    for (final key in keys) {
      await web.window.caches.delete(key.toDart).toDart;
    }
  } catch (_) {}
}

void reloadPage() {
  html.window.location.reload();
}
