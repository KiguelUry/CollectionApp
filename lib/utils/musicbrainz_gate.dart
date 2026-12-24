import 'dart:async';

/// MusicBrainz : 1 requête / seconde maximum (sinon 503).
class MusicbrainzGate {
  MusicbrainzGate._();

  static const minGap = Duration(seconds: 1);

  static Future<void> _chain = Future<void>.value();
  static DateTime _lastAt = DateTime.fromMillisecondsSinceEpoch(0);

  /// Horloge injectable pour les tests.
  static DateTime Function() now = DateTime.now;

  static Future<void> Function(Duration delay) delay =
      (d) => Future<void>.delayed(d);

  static Future<T> run<T>(Future<T> Function() action) {
    final done = Completer<T>();
    _chain = _chain.then((_) async {
      final wait = _lastAt.add(minGap).difference(now());
      if (wait > Duration.zero) await delay(wait);
      _lastAt = now();
      try {
        done.complete(await action());
      } catch (e, st) {
        done.completeError(e, st);
      }
    });
    return done.future;
  }

  static void debugReset() {
    _chain = Future<void>.value();
    _lastAt = DateTime.fromMillisecondsSinceEpoch(0);
    now = DateTime.now;
    delay = (d) => Future<void>.delayed(d);
  }
}
