import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:web/web.dart' as web;

/// Chrome Android (PWA / Flutter Web) applique la History Manipulation
/// Intervention : après un Retour, le `pushState` qui ré-arme l’entrée
/// sentinelle de Flutter est marqué « skippable ». Le 2ᵉ Retour, sans
/// nouveau tap, saute cette entrée et ferme l’app.
///
/// Correctif : chaque navigation ouverte par un tap pousse une entrée
/// d’historique *pendant* l’activation utilisateur (donc non skippable).
/// Les Retours suivants consomment ces entrées, une par écran.
///
/// Le `popstate` est intercepté avant le moteur Flutter (sinon celui-ci
/// ré-arme une entrée skippable). Le dépilement passe par un message
/// `popRoute` *entrant* sur `flutter/navigation`.
/// `invokeMethod('popRoute')` part vers le moteur, qui ne le renvoie pas.
class PalomaWebBack {
  PalomaWebBack._();

  static final NavigatorObserver observer = _PalomaWebBackObserver();

  static bool _installed = false;
  static bool _rootArmed = false;
  static int _ignorePopStates = 0;
  static bool _handlingBrowserPop = false;
  static int _extraDepth = 0;

  static void install() {
    if (_installed) return;
    _installed = true;
    // Capture : passe avant le listener bubble du moteur Flutter.
    web.window.addEventListener('popstate', _onPopState.toJS, true.toJS);
    web.window.addEventListener('pointerdown', _onPointerDown.toJS, true.toJS);
  }

  static void noteUiPop() {
    if (_extraDepth <= 0) return;
    _extraDepth -= 1;
    // Plusieurs dialogues peuvent se fermer avant le premier popstate.
    // Un booléen n'ignorerait que le premier Retour et le suivant
    // dépilerait l'écran Collection / Wishlist.
    _ignorePopStates += 1;
    web.window.history.back();
  }

  static void _onPointerDown(web.Event _) {
    _armRootIfNeeded();
  }

  static void _armRootIfNeeded() {
    if (_rootArmed) return;
    _rootArmed = true;
    _pushEntry();
  }

  static void _pushEntry() {
    final state = JSObject();
    state.setProperty('palomaBack'.toJS, true.toJS);
    web.window.history.pushState(state, '', web.window.location.href);
  }

  static void _onPopState(web.Event event) {
    event.stopImmediatePropagation();
    if (_ignorePopStates > 0) {
      _ignorePopStates -= 1;
      return;
    }
    if (_extraDepth > 0) {
      _extraDepth -= 1;
    } else {
      // La garde racine a été consommée : le prochain tap la ré-arme.
      _rootArmed = false;
    }
    _handlingBrowserPop = true;
    // Message entrant = même handler que le Retour système (maybePop / PopScope).
    unawaited(_dispatchPopRoute());
  }

  static Future<void> _dispatchPopRoute() async {
    try {
      final data = SystemChannels.navigation.codec.encodeMethodCall(
        const MethodCall('popRoute'),
      );
      final done = Completer<void>();
      ServicesBinding.instance.channelBuffers.push(
        SystemChannels.navigation.name,
        data,
        (_) {
          if (!done.isCompleted) done.complete();
        },
      );
      await done.future;
    } finally {
      _handlingBrowserPop = false;
    }
  }

  static void onRoutePushed() {
    if (_handlingBrowserPop) return;
    _armRootIfNeeded();
    _extraDepth += 1;
    _pushEntry();
  }

  static void onRoutePoppedByBrowserOrUi() {
    if (_handlingBrowserPop) return;
    noteUiPop();
  }
}

class _PalomaWebBackObserver extends NavigatorObserver {
  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (previousRoute == null) return;
    PalomaWebBack.onRoutePushed();
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    PalomaWebBack.onRoutePoppedByBrowserOrUi();
  }

  // didRemove / didReplace : splash → /categories et pushAndRemoveUntil
  // ne sont pas un Retour utilisateur. Un history.back() ici désynchronise
  // la pile et le 2ᵉ Back ferme la PWA.
}
