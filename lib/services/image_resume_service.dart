import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import 'cover_image_recovery.dart';
import 'image_resume_visibility.dart';

/// Au retour au premier plan : les jaquettes en échec restent des carrés
/// de couleur (fond [EdgeTintedCoverPad]) tant que le widget garde l'erreur.
/// On lève le ban, on évince les clés ImageCache et on demande un reload.
class ImageResumeService with WidgetsBindingObserver, ChangeNotifier {
  ImageResumeService._();
  static final instance = ImageResumeService._();

  bool _bound = false;
  int _generation = 0;
  DateTime? _lastPurge;
  DateTime? _lastBackgroundAt;
  bool _hadFailures = false;

  /// Incrémenté quand on force un rechargement des couvertures.
  int get generation => _generation;

  void start() {
    if (_bound) return;
    _bound = true;
    WidgetsBinding.instance.addObserver(this);
    bindCoverVisibility(_onBecameVisible);
  }

  @override
  void dispose() {
    if (_bound) {
      WidgetsBinding.instance.removeObserver(this);
      _bound = false;
    }
    super.dispose();
  }

  void noteFailure() => _hadFailures = true;

  /// Pull-to-refresh : vide les échecs et force le rechargement des jaquettes.
  Future<void> retryFailedCovers() async {
    _recover(forceReload: true);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.hidden) {
      _lastBackgroundAt ??= DateTime.now();
      return;
    }
    if (state != AppLifecycleState.resumed) return;
    _onBecameVisible();
  }

  void _onBecameVisible() {
    final now = DateTime.now();
    // Alt-tab / focus web : debounce pour éviter le flash permanent.
    if (_lastPurge != null &&
        now.difference(_lastPurge!) < const Duration(milliseconds: 2500)) {
      _lastBackgroundAt = null;
      return;
    }
    _lastPurge = now;

    final away = _lastBackgroundAt == null
        ? Duration.zero
        : now.difference(_lastBackgroundAt!);
    _lastBackgroundAt = null;

    final shouldReload = _hadFailures || away > const Duration(seconds: 2);
    _recover(forceReload: shouldReload, away: away);
  }

  void _recover({required bool forceReload, Duration away = Duration.zero}) {
    evictFailedCoverImages();
    _hadFailures = false;

    try {
      final cache = PaintingBinding.instance.imageCache;
      // Les textures Web décodées peuvent rester blanches après veille PWA.
      if (kIsWeb && (forceReload || away > const Duration(seconds: 2))) {
        cache.clearLiveImages();
      } else if (away > const Duration(seconds: 45)) {
        cache.clearLiveImages();
      }
      if (kIsWeb && away > const Duration(minutes: 3)) {
        cache.clear();
      }
    } catch (_) {}

    if (forceReload) {
      _generation++;
      notifyListeners();
    }
  }
}
