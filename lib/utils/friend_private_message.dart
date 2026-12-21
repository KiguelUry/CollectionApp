import '../models/app_notification.dart';
import '../models/collection_item.dart';
import '../services/notification_service.dart';

/// Message privé ami → ami, livré dans les notifications.
/// Le canal existant est `item_recommendation` : le `kind` évite
/// de le traiter comme une recommandation à ajouter en wishlist.
Future<void> sendFriendPrivateMessage({
  required String recipientId,
  required CollectionItem item,
  required String message,
}) async {
  final text = message.trim();
  if (text.isEmpty) {
    throw Exception('Écris un message');
  }
  await NotificationService.instance.send(
    recipientId: recipientId,
    type: AppNotificationType.itemRecommendation,
    payload: {
      'kind': 'friend_message',
      'title': item.title,
      'item_title': item.title,
      'item_id': item.id,
      'category': item.category.dbValue,
      if (item.imageUrl != null && item.imageUrl!.isNotEmpty)
        'image_url': item.imageUrl,
      'message': text,
    },
    dedupeKey:
        'msg:${item.id}:$recipientId:${DateTime.now().millisecondsSinceEpoch}',
  );
}
