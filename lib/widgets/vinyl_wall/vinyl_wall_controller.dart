import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:flutter/scheduler.dart';

import '../../models/collection_item.dart';
import '../../services/vinyl_wall_service.dart';

/// Un crochet résolu avec l'album qu'il porte.
typedef HungVinyl = ({VinylHook hook, CollectionItem item});

/// État du mur : crochets persistés + dernier inventaire réussi.
class VinylWallController extends ChangeNotifier {
  VinylWallController({this.service = const VinylWallService()});

  /// Mur de référence pour placer un vinyle accroché depuis un téléphone.
  static const Size referenceWall = Size(1584, 830);

  static const List<double> _tilts = [-6, -3, 0, 3, 6];
  static const List<double> _newTilts = [-3, 2, -1.5, 3, 0];

  final VinylWallService service;

  VinylWallSnapshot? _data;
  List<VinylHook>? _hooks;
  String? _userId;
  bool _disposed = false;
  int _seed = 0;

  bool get ready => _data != null && _hooks != null;

  List<CollectionItem> get vinyls => _data?.vinyls ?? const [];

  List<HungVinyl> get hung {
    final data = _data;
    final hooks = _hooks;
    if (data == null || hooks == null) return const [];
    return [
      for (final h in hooks)
        if (data.owned[h.itemId] case final item?) (hook: h, item: item),
    ];
  }

  Set<String> get hungItemIds => {
        for (final h in _hooks ?? const <VinylHook>[]) h.itemId,
      };

  bool get isFull => (_hooks?.length ?? 0) >= VinylWallService.maxHooks;

  /// Appelé pendant un build : la partie synchrone ne notifie jamais.
  void update(VinylWallSnapshot? data) {
    if (data == null) return;
    _data = data;
    if (data.userId != _userId) {
      _userId = data.userId;
      _hooks = null;
      unawaited(_load(data.userId));
    } else if (_prune()) {
      // Appelé pendant un build : notifier après la frame.
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (!_disposed) notifyListeners();
      });
    }
  }

  Future<void> _load(String userId) async {
    final List<VinylHook> loaded;
    try {
      loaded = await service.load(userId);
    } catch (e) {
      // Stockage illisible : mur masqué, rien n'est écrasé.
      debugPrint('VinylWall load: $e');
      return;
    }
    if (_disposed || userId != _userId) return;
    _hooks = loaded;
    _prune();
    notifyListeners();
  }

  bool _prune() {
    final data = _data;
    final hooks = _hooks;
    if (data == null || hooks == null) return false;
    final kept = VinylWallService.prune(hooks, data.existingIds);
    if (identical(kept, hooks)) return false;
    _hooks = kept;
    commit();
    return true;
  }

  VinylHook? add(
    CollectionItem item, {
    Size wall = referenceWall,
    double scale = 1,
  }) {
    final hooks = _hooks;
    if (hooks == null || isFull) return null;
    final box = VinylWallGeometry.boxFor(
      VinylHookSize.medium.sleeve * scale,
    );
    final taken = [
      for (final h in hung)
        VinylWallGeometry.resolve(
              h.hook.x,
              h.hook.y,
              wall,
              VinylWallGeometry.boxFor(h.hook.size.sleeve * scale),
            ) &
            VinylWallGeometry.boxFor(h.hook.size.sleeve * scale),
    ];
    final spot = VinylWallGeometry.freeSpot(wall, box, taken);
    final at = VinylWallGeometry.normalize(spot, wall, box);
    final hook = VinylHook(
      id: '${DateTime.now().microsecondsSinceEpoch}-${_seed++}',
      itemId: item.id,
      x: at.x,
      y: at.y,
      tilt: _newTilts[hooks.length % _newTilts.length],
    );
    _hooks = [...hooks, hook];
    _changed();
    return hook;
  }

  /// Retire le crochet et renvoie de quoi annuler.
  VoidCallback? remove(String hookId) {
    final hooks = _hooks;
    if (hooks == null) return null;
    final index = hooks.indexWhere((h) => h.id == hookId);
    if (index < 0) return null;
    final removed = hooks[index];
    final userId = _userId;
    _hooks = [...hooks]..removeAt(index);
    _changed();
    return () {
      final now = _hooks;
      if (_disposed || now == null || userId != _userId || isFull) return;
      if (now.any((h) => h.id == removed.id)) return;
      _hooks = [...now]..insert(math.min(index, now.length), removed);
      _changed();
    };
  }

  void replace(String hookId, CollectionItem item) =>
      _edit(hookId, (h) => h.copyWith(itemId: item.id));

  void cycleSize(String hookId) =>
      _edit(hookId, (h) => h.copyWith(size: h.size.next));

  void cycleTilt(String hookId) => _edit(hookId, (h) {
        final next = _tilts.firstWhere(
          (t) => t > h.tilt,
          orElse: () => _tilts.first,
        );
        return h.copyWith(tilt: next);
      });

  /// Déplacement en cours de glisser : [commit] persiste à la fin.
  void moveTo(String hookId, double x, double y) =>
      _edit(hookId, (h) => h.copyWith(x: x, y: y), persist: false);

  /// Passe le crochet au premier plan.
  void raise(String hookId) {
    final hooks = _hooks;
    if (hooks == null || hooks.isEmpty || hooks.last.id == hookId) return;
    final index = hooks.indexWhere((h) => h.id == hookId);
    if (index < 0) return;
    final next = [...hooks];
    next.add(next.removeAt(index));
    _hooks = next;
    notifyListeners();
  }

  void commit() {
    final userId = _userId;
    final hooks = _hooks;
    if (userId == null || hooks == null) return;
    unawaited(
      service.save(userId, hooks).catchError((Object e) {
        debugPrint('VinylWall save: $e');
      }),
    );
  }

  void _edit(
    String hookId,
    VinylHook Function(VinylHook) change, {
    bool persist = true,
  }) {
    final hooks = _hooks;
    if (hooks == null) return;
    _hooks = [for (final h in hooks) h.id == hookId ? change(h) : h];
    persist ? _changed() : notifyListeners();
  }

  void _changed() {
    commit();
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
