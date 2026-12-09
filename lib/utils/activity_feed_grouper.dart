import '../models/activity_event.dart';

/// Regroupe les rafales d'activité du même ami pour un fil plus lisible.
class ActivityFeedGroup {
  final List<ActivityEvent> events;

  const ActivityFeedGroup(this.events);

  ActivityEvent get head => events.first;

  bool get isBurst => events.length > 1;

  int get count => events.length;

  DateTime get createdAt => head.createdAt;

  int get wishlistCount =>
      events.where((e) => e.eventType == 'wishlist_added').length;

  int get collectionCount =>
      events.where((e) => e.eventType == 'item_added').length;

  int get ratingCount => events
      .where(
        (e) => e.eventType == 'item_rated' || e.eventType == 'trophies_updated',
      )
      .length;

  /// Catégories distinctes dans le lot (pour badge « Mixte »).
  Set<String> get categories => {
        for (final e in events)
          if (e.itemCategory != null && e.itemCategory!.trim().isNotEmpty)
            e.itemCategory!.trim(),
      };

  /// Libellé mixte (wishlist + collection + notes dans la même bulle).
  String summaryLabel(ActivityEvent e) {
    final name = e.actorUsername;
    if (!isBurst) return e.description;
    final parts = <String>[];
    if (collectionCount > 0) {
      parts.add(
        '$collectionCount ajout${collectionCount > 1 ? 's' : ''} collection',
      );
    }
    if (wishlistCount > 0) {
      parts.add('$wishlistCount wishlist');
    }
    if (ratingCount > 0) {
      parts.add('$ratingCount note${ratingCount > 1 ? 's' : ''}');
    }
    if (parts.isEmpty) {
      return '$name · $count activité${count > 1 ? 's' : ''}';
    }
    return '$name · ${parts.join(' · ')}';
  }
}

/// Retire les événements identiques (même personne, même type, même objet ou
/// même titre) à moins de [window] d'écart — ex. triple ajout wishlist —
/// ainsi que les ajouts dont l'objet a été supprimé depuis.
/// [events] est trié du plus récent au plus ancien ; on garde le plus récent.
List<ActivityEvent> dedupeActivityEvents(
  List<ActivityEvent> events, {
  Duration window = const Duration(hours: 24),
}) {
  const itemEvents = {'item_added', 'wishlist_added', 'item_rated'};
  final lastSeen = <String, DateTime>{};
  final out = <ActivityEvent>[];
  for (final e in events) {
    final title = e.itemTitle?.trim().toLowerCase();
    if (itemEvents.contains(e.eventType) &&
        e.itemId == null &&
        (title == null || title.isEmpty)) {
      continue;
    }
    final identity = (title != null && title.isNotEmpty)
        ? 't:$title'
        : (e.itemId != null ? 'i:${e.itemId}' : 'e:${e.id}');
    final key = '${e.actorId}|${e.eventType}|$identity';
    final seenAt = lastSeen[key];
    if (seenAt != null && seenAt.difference(e.createdAt).abs() <= window) {
      continue;
    }
    lastSeen[key] = e.createdAt;
    out.add(e);
  }
  return out;
}

/// Regroupe **par personne d'abord** (ignore l'intercalage d'autres amis),
/// puis fusionne collection / wishlist / notes sur ~7 jours.
List<ActivityFeedGroup> groupActivityEvents(List<ActivityEvent> events) {
  events = dedupeActivityEvents(events);
  if (events.isEmpty) return [];

  final actorOrder = <String>[];
  final byActor = <String, List<ActivityEvent>>{};
  for (final e in events) {
    if (!byActor.containsKey(e.actorId)) actorOrder.add(e.actorId);
    byActor.putIfAbsent(e.actorId, () => []).add(e);
  }

  final groups = <ActivityFeedGroup>[];
  for (final actorId in actorOrder) {
    final list = byActor[actorId]!;
    // list déjà du plus récent au plus ancien (ordre du fil global).
    var current = <ActivityEvent>[list.first];
    for (var i = 1; i < list.length; i++) {
      final e = list[i];
      final newestInGroup = current.first;
      final previous = current.last;
      if (_mergeable(newestInGroup, e) || _chainMergeable(previous, e)) {
        current.add(e);
      } else {
        groups.add(ActivityFeedGroup(List.unmodifiable(current)));
        current = [e];
      }
    }
    groups.add(ActivityFeedGroup(List.unmodifiable(current)));
  }

  groups.sort((a, b) => b.createdAt.compareTo(a.createdAt));
  return groups;
}

const _mergeableTypes = {
  'item_added',
  'wishlist_added',
  'item_rated',
  'trophies_updated',
};

/// Fenêtre ~5 j — mais **même type** seulement (collection ≠ wishlist ≠ notes).
const _mergeWindow = Duration(days: 5);

String _kindBucket(String eventType) => switch (eventType) {
      'item_added' => 'collection',
      'wishlist_added' => 'wishlist',
      'item_rated' || 'trophies_updated' => 'rating',
      _ => eventType,
    };

bool _mergeable(ActivityEvent newer, ActivityEvent older) {
  if (newer.actorId != older.actorId) return false;
  if (!_mergeableTypes.contains(newer.eventType)) return false;
  if (!_mergeableTypes.contains(older.eventType)) return false;
  if (_kindBucket(newer.eventType) != _kindBucket(older.eventType)) {
    return false;
  }
  return newer.createdAt.difference(older.createdAt).abs() <= _mergeWindow;
}

/// Chaînage : même ami, même type d'acti, ≤ 5 j d'écart.
bool _chainMergeable(ActivityEvent a, ActivityEvent b) {
  if (a.actorId != b.actorId) return false;
  if (!_mergeableTypes.contains(a.eventType)) return false;
  if (!_mergeableTypes.contains(b.eventType)) return false;
  if (_kindBucket(a.eventType) != _kindBucket(b.eventType)) return false;
  return a.createdAt.difference(b.createdAt).abs() <= _mergeWindow;
}
