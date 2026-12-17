import 'package:collection_app/models/app_notification.dart';
import 'package:collection_app/widgets/notifications/group_batch_offer_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

AppNotification _batch({required List<Map<String, dynamic>> items}) {
  return AppNotification(
    id: 'n1',
    recipientId: 'me',
    type: AppNotificationType.groupItemsBatchOffer,
    createdAt: DateTime(2026, 12, 17),
    payload: {
      'sender_username': 'Alice',
      'group_name': 'Soirée',
      'reason': 'leave_group',
      'count': items.length,
      'items': items,
      'summary': 'Alice a quitté Soirée · ${items.length} objets retirés',
    },
  );
}

void main() {
  test('fromNotification parse les snapshots', () {
    final n = _batch(items: [
      {
        'source_item_id': 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa',
        'title': 'Everdell',
        'image_url': 'https://example.com/e.png',
      },
      {
        'source_item_id': 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb',
        'title': 'Dixit',
      },
    ]);
    final items = GroupBatchOfferItem.fromNotification(n);
    expect(items.length, 2);
    expect(items.first.title, 'Everdell');
    expect(items.last.sourceId, 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb');
  });

  testWidgets('sélection partielle puis Garder la sélection', (tester) async {
    final n = _batch(items: [
      {
        'source_item_id': 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa',
        'title': 'Everdell',
      },
      {
        'source_item_id': 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb',
        'title': 'Dixit',
      },
    ]);

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                final selected = await showGroupBatchOfferSheet(
                  context: context,
                  notification: n,
                );
                // ignore: use_build_context_synchronously
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('sel=${selected?.join(",")}')),
                );
              },
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(find.text('Everdell'), findsOneWidget);
    expect(find.text('Dixit'), findsOneWidget);

    // Décoche Dixit
    await tester.tap(find.byKey(
      const ValueKey('batch_offer_bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb'),
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('batch_offer_keep_selected')));
    await tester.pumpAndSettle();

    expect(
      find.text('sel=aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'),
      findsOneWidget,
    );
  });

  testWidgets('Tout garder chez moi renvoie tous les ids', (tester) async {
    final n = _batch(items: [
      {
        'source_item_id': 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa',
        'title': 'Everdell',
      },
      {
        'source_item_id': 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb',
        'title': 'Dixit',
      },
    ]);

    List<String>? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                result = await showGroupBatchOfferSheet(
                  context: context,
                  notification: n,
                );
              },
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('batch_offer_keep_all')));
    await tester.pumpAndSettle();

    expect(result, [
      'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa',
      'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb',
    ]);
  });
}
