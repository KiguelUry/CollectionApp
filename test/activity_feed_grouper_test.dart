import 'package:collection_app/models/activity_event.dart';
import 'package:collection_app/utils/activity_feed_grouper.dart';
import 'package:flutter_test/flutter_test.dart';

ActivityEvent _ev({
  required String id,
  required String actor,
  required String type,
  required DateTime at,
  String? title,
  String? category,
}) {
  return ActivityEvent(
    id: id,
    actorId: actor,
    actorUsername: 'User$actor',
    eventType: type,
    itemId: 'item-$id',
    itemTitle: title ?? 'Item $id',
    itemCategory: category,
    createdAt: at,
  );
}

void main() {
  test('regroupe les ajouts du même ami', () {
    final now = DateTime(2026, 11, 16, 18);
    final events = [
      _ev(id: '1', actor: 'a', type: 'item_added', at: now),
      _ev(
        id: '2',
        actor: 'a',
        type: 'item_added',
        at: now.subtract(const Duration(hours: 1)),
      ),
      _ev(
        id: '3',
        actor: 'a',
        type: 'item_added',
        at: now.subtract(const Duration(hours: 2)),
      ),
    ];
    final groups = groupActivityEvents(events);
    expect(groups.length, 1);
    expect(groups.first.isBurst, isTrue);
    expect(groups.first.count, 3);
    expect(groups.first.summaryLabel(groups.first.head), contains('3 ajouts'));
  });

  test('sépare notes, wishlist et collection (même ami)', () {
    final now = DateTime(2026, 11, 16, 18);
    final events = [
      _ev(id: '1', actor: 'a', type: 'item_rated', at: now),
      _ev(
        id: '2',
        actor: 'a',
        type: 'item_added',
        at: now.subtract(const Duration(minutes: 5)),
      ),
      _ev(
        id: '3',
        actor: 'a',
        type: 'wishlist_added',
        at: now.subtract(const Duration(hours: 2)),
      ),
    ];
    final groups = groupActivityEvents(events);
    expect(groups.length, 3);
  });

  test('ne fusionne pas deux acteurs différents', () {
    final now = DateTime(2026, 11, 16, 18);
    final events = [
      _ev(id: '1', actor: 'a', type: 'item_added', at: now),
      _ev(
        id: '2',
        actor: 'b',
        type: 'item_added',
        at: now.subtract(const Duration(minutes: 5)),
      ),
    ];
    expect(groupActivityEvents(events).length, 2);
  });

  test('fusionne collection malgré un autre ami intercalé', () {
    final now = DateTime(2026, 11, 16, 18);
    final events = [
      _ev(
        id: '1',
        actor: 'a',
        type: 'item_added',
        at: now,
        category: 'book',
      ),
      _ev(
        id: 'x',
        actor: 'b',
        type: 'item_added',
        at: now.subtract(const Duration(hours: 10)),
      ),
      _ev(
        id: '2',
        actor: 'a',
        type: 'item_added',
        at: now.subtract(const Duration(hours: 20)),
        category: 'boardgame',
      ),
    ];
    final groups = groupActivityEvents(events);
    final aGroups = groups.where((g) => g.head.actorId == 'a').toList();
    expect(aGroups.length, 1);
    expect(aGroups.first.count, 2);
    expect(aGroups.first.categories, {'book', 'boardgame'});
  });

  test('coupe si écart > 5 jours', () {
    final now = DateTime(2026, 11, 16, 18);
    final events = [
      _ev(id: '1', actor: 'a', type: 'item_added', at: now),
      _ev(
        id: '2',
        actor: 'a',
        type: 'item_added',
        at: now.subtract(const Duration(days: 6)),
      ),
    ];
    expect(groupActivityEvents(events).length, 2);
  });

  test('fusionne encore à 4 jours si même type', () {
    final now = DateTime(2026, 11, 16, 18);
    final events = [
      _ev(id: '1', actor: 'a', type: 'item_added', at: now),
      _ev(
        id: '2',
        actor: 'a',
        type: 'item_added',
        at: now.subtract(const Duration(days: 4)),
      ),
    ];
    expect(groupActivityEvents(events).length, 1);
    expect(groupActivityEvents(events).first.count, 2);
  });

  test('liste vide → aucun groupe', () {
    expect(groupActivityEvents(const []), isEmpty);
  });
}
