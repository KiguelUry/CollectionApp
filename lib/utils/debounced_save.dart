import 'dart:async';

/// Sauvegarde différée : [flush] écrit tout de suite ce qui attendait.
class DebouncedSave {
  Timer? _timer;
  bool pending = false;

  void schedule(Duration delay, void Function() run) {
    pending = true;
    _timer?.cancel();
    _timer = Timer(delay, () {
      pending = false;
      _timer = null;
      run();
    });
  }

  /// Annule le délai et exécute [run] si une sauvegarde était en attente.
  bool flush(void Function() run) {
    final waiting = pending || (_timer?.isActive ?? false);
    _timer?.cancel();
    _timer = null;
    if (!waiting) return false;
    pending = false;
    run();
    return true;
  }

  void cancel() {
    _timer?.cancel();
    _timer = null;
    pending = false;
  }
}
