import 'package:flutter/widgets.dart';

/// Hors web : le Retour système passe déjà par [Navigator].
class PalomaWebBack {
  PalomaWebBack._();

  static final NavigatorObserver observer = _NoopObserver();

  static void install() {}

  static void noteUiPop() {}
}

class _NoopObserver extends NavigatorObserver {}
