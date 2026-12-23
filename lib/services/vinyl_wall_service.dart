import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/category_metadata.dart';
import '../models/collection_item.dart';

/// Trois gabarits d'accrochage (côté de la pochette, en px logiques).
enum VinylHookSize {
  small(112, 'S'),
  medium(148, 'M'),
  large(192, 'L');

  const VinylHookSize(this.sleeve, this.label);

  final double sleeve;
  final String label;

  VinylHookSize get next => values[(index + 1) % values.length];
}

/// Un crochet du mur et le vinyle qui y est suspendu.
///
/// [x] et [y] (0..1) sont des fractions de l'espace *libre* du mur
/// (mur moins cadre) : le cadre reste donc entier à toute largeur d'écran.
class VinylHook {
  const VinylHook({
    required this.id,
    required this.itemId,
    required this.x,
    required this.y,
    this.size = VinylHookSize.medium,
    this.tilt = 0,
  });

  static const double maxTilt = 8;

  final String id;
  final String itemId;
  final double x;
  final double y;
  final VinylHookSize size;

  /// Inclinaison en degrés.
  final double tilt;

  VinylHook copyWith({
    String? itemId,
    double? x,
    double? y,
    VinylHookSize? size,
    double? tilt,
  }) {
    return VinylHook(
      id: id,
      itemId: itemId ?? this.itemId,
      x: _unit(x ?? this.x),
      y: _unit(y ?? this.y),
      size: size ?? this.size,
      tilt: (tilt ?? this.tilt).clamp(-maxTilt, maxTilt).toDouble(),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'item': itemId,
        'x': x,
        'y': y,
        'size': size.name,
        'tilt': tilt,
      };

  static VinylHook? fromJson(Object? json) {
    if (json is! Map) return null;
    final id = json['id'];
    final itemId = json['item'];
    if (id is! String || id.isEmpty || itemId is! String || itemId.isEmpty) {
      return null;
    }
    double number(Object? v) =>
        v is num && v.toDouble().isFinite ? v.toDouble() : 0;
    return VinylHook(
      id: id,
      itemId: itemId,
      x: _unit(number(json['x'])),
      y: _unit(number(json['y'])),
      size: VinylHookSize.values.firstWhere(
        (s) => s.name == json['size'],
        orElse: () => VinylHookSize.medium,
      ),
      tilt: number(json['tilt']).clamp(-maxTilt, maxTilt).toDouble(),
    );
  }

  static double _unit(double v) =>
      v.isFinite ? v.clamp(0.0, 1.0).toDouble() : 0;
}

/// Géométrie pure du mur.
abstract final class VinylWallGeometry {
  /// Encombrement d'un crochet (clou, ficelle, cadre, disque qui dépasse).
  static Size boxFor(double sleeve) => Size(sleeve * 1.32, sleeve * 1.24 + 16);

  /// Coin haut-gauche en px, toujours à l'intérieur du mur.
  static Offset resolve(double x, double y, Size wall, Size box) {
    return Offset(
      x.clamp(0.0, 1.0) * math.max(0.0, wall.width - box.width),
      y.clamp(0.0, 1.0) * math.max(0.0, wall.height - box.height),
    );
  }

  /// Inverse de [resolve] : px vers fractions, bornées.
  static ({double x, double y}) normalize(Offset topLeft, Size wall, Size box) {
    final freeW = wall.width - box.width;
    final freeH = wall.height - box.height;
    return (
      x: freeW <= 0 ? 0 : (topLeft.dx / freeW).clamp(0.0, 1.0).toDouble(),
      y: freeH <= 0 ? 0 : (topLeft.dy / freeH).clamp(0.0, 1.0).toDouble(),
    );
  }

  /// Première place libre en partant des bords (les marges de la page).
  static Offset freeSpot(Size wall, Size box, List<Rect> taken) {
    final maxX = math.max(0.0, wall.width - box.width);
    final maxY = math.max(0.0, wall.height - box.height);
    final stepX = box.width + 12;
    final stepY = box.height + 12;
    for (var col = 0; col * stepX <= maxX / 2; col++) {
      for (final left in [col * stepX, maxX - col * stepX]) {
        for (var top = 0.0; top <= maxY; top += stepY) {
          final rect = Offset(left, top) & box;
          if (!taken.any(rect.overlaps)) return rect.topLeft;
        }
      }
    }
    // Mur plein : en cascade, pour ne pas empiler exactement.
    final step = 28.0 * (taken.length + 1);
    return Offset(step % (maxX + 1), step % (maxY + 1));
  }
}

/// Instantané d'une lecture d'inventaire **réussie**.
class VinylWallSnapshot {
  VinylWallSnapshot({required this.userId, required this.items});

  /// `null` sans compte connecté : le mur reste alors inactif.
  static VinylWallSnapshot? fromRows(
    List<Map<String, dynamic>> rows,
    String? userId,
  ) {
    if (userId == null || userId.isEmpty) return null;
    return VinylWallSnapshot(
      userId: userId,
      items: [for (final row in rows) CollectionItem.fromJson(row)],
    );
  }

  final String userId;

  /// Toutes les lignes musique, wishlist et vendus compris.
  final List<CollectionItem> items;

  late final Set<String> existingIds = {for (final i in items) i.id};

  /// Objets possédés, affichables s'ils sont accrochés.
  late final Map<String, CollectionItem> owned = {
    for (final i in items)
      if (!i.isWishlist && !i.isSold) i.id: i,
  };

  /// Vinyles proposés à l'accrochage, triés par artiste puis titre.
  late final List<CollectionItem> vinyls = [
    for (final i in owned.values)
      if (MediaFormat.fromDbValue(i.metadata?['format']?.toString()) ==
          MediaFormat.vinyl)
        i,
  ]..sort((a, b) {
      String key(CollectionItem i) =>
          '${i.metadata?['artist'] ?? ''}\u0000${i.title}'.toLowerCase();
      return key(a).compareTo(key(b));
    });
}

/// Persistance locale du mur, une clé par compte.
class VinylWallService {
  const VinylWallService();

  static const int maxHooks = 30;

  static String prefsKey(String userId) => 'vinyl_wall_v1_$userId';

  Future<List<VinylHook>> load(String userId) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(prefsKey(userId));
    if (raw == null || raw.isEmpty) return [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return [];
      return decoded
          .map(VinylHook.fromJson)
          .whereType<VinylHook>()
          .take(maxHooks)
          .toList();
    } on FormatException {
      return [];
    }
  }

  Future<void> save(String userId, List<VinylHook> hooks) async {
    // Sérialisé avant tout `await` : la liste peut changer ensuite.
    final raw = jsonEncode([for (final h in hooks) h.toJson()]);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(prefsKey(userId), raw);
  }

  /// Retire les crochets d'objets supprimés.
  ///
  /// Un inventaire vide ne prouve rien (session expirée, lecture ratée) :
  /// dans ce cas on ne retire rien.
  static List<VinylHook> prune(
    List<VinylHook> hooks,
    Set<String> existingIds,
  ) {
    if (existingIds.isEmpty) return hooks;
    final kept = [
      for (final h in hooks)
        if (existingIds.contains(h.itemId)) h,
    ];
    return kept.length == hooks.length ? hooks : kept;
  }
}
