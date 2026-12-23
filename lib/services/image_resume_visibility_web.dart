import 'dart:js_interop';

import 'package:web/web.dart' as web;

bool _bound = false;

/// PWA mobile : le retour au premier plan passe souvent par
/// `visibilitychange` sans `AppLifecycleState.resumed` fiable.
void bindCoverVisibility(void Function() onVisible) {
  if (_bound) return;
  _bound = true;
  web.document.addEventListener(
    'visibilitychange',
    ((web.Event _) {
      if (web.document.visibilityState == 'visible') onVisible();
    }).toJS,
  );
}
