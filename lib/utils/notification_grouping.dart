import '../models/app_notification.dart';

/// À partir de combien de non-lues du même type on fusionne en une ligne.
const kNotificationGroupThreshold = 3;

/// Ligne du menu déroulant : une notification seule ou un groupe.
class NotificationRow {
  final AppNotificationType type;
  final List<AppNotification> items;
  final bool isGroup;

  const NotificationRow._(this.type, this.items, this.isGroup);

  factory NotificationRow.single(AppNotification n) =>
      NotificationRow._(n.type, [n], false);

  factory NotificationRow.group(
    AppNotificationType type,
    List<AppNotification> items,
  ) => NotificationRow._(type, List.unmodifiable(items), true);

  DateTime get latestAt =>
      items.map((n) => n.createdAt).reduce((a, b) => a.isAfter(b) ? a : b);

  bool get hasUnread => items.any((n) => n.isUnread);

  int get count => items.length;

  String get title => isGroup
      ? groupedNotificationTitle(type, count)
      : notificationTitle(items.first);

  String? get subtitle => isGroup ? groupedSenderSummary(items) : null;
}

/// Regroupe les non-lues d'un même type dès [threshold] occurrences.
/// Les notifications lues / traitées restent toujours individuelles.
/// Résultat trié du plus récent au plus ancien.
List<NotificationRow> groupNotifications(
  Iterable<AppNotification> notifications, {
  int threshold = kNotificationGroupThreshold,
}) {
  final unreadByType = <AppNotificationType, List<AppNotification>>{};
  final rest = <AppNotification>[];
  for (final n in notifications) {
    if (n.isUnread) {
      unreadByType.putIfAbsent(n.type, () => []).add(n);
    } else {
      rest.add(n);
    }
  }

  final rows = <NotificationRow>[];
  for (final entry in unreadByType.entries) {
    final sorted = [...entry.value]
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    if (sorted.length >= threshold) {
      rows.add(NotificationRow.group(entry.key, sorted));
    } else {
      rows.addAll(sorted.map(NotificationRow.single));
    }
  }
  rows.addAll(rest.map(NotificationRow.single));
  rows.sort((a, b) => b.latestAt.compareTo(a.latestAt));
  return rows;
}

int unreadNotificationCount(Iterable<AppNotification> notifications) =>
    notifications.where((n) => n.isUnread).length;

String groupedNotificationTitle(AppNotificationType type, int count) {
  switch (type) {
    case AppNotificationType.friendRequest:
      return '$count personnes vous ont demandé en ami';
    case AppNotificationType.groupInvite:
      return '$count invitations à rejoindre un groupe';
    case AppNotificationType.itemRecommendation:
      return '$count objets vous ont été recommandés';
    case AppNotificationType.playShared:
      return '$count parties ont été partagées avec vous';
    case AppNotificationType.borrowRequest:
      return '$count demandes d\'emprunt';
    case AppNotificationType.friendAccepted:
      return '$count personnes ont accepté ta demande d\'ami';
    case AppNotificationType.activityReaction:
      return '$count réactions à ton activité';
    case AppNotificationType.loanDecision:
      return '$count réponses à tes demandes de prêt';
    case AppNotificationType.groupItemChanged:
      return '$count changements sur des objets de groupe';
    case AppNotificationType.groupItemRemovedOffer:
      return '$count objets de groupe à récupérer';
    case AppNotificationType.groupItemRemovedOwner:
      return '$count objets revenus dans ta collection';
    case AppNotificationType.groupItemsBatchOffer:
      return '$count lots d\'objets de groupe à récupérer';
  }
}

/// Section temporelle d'une notification (liste plein écran).
enum NotificationPeriod { today, thisWeek, older }

NotificationPeriod notificationPeriodOf(DateTime at, DateTime now) {
  final local = at.toLocal();
  final startOfToday = DateTime(now.year, now.month, now.day);
  if (!local.isBefore(startOfToday)) return NotificationPeriod.today;
  if (now.difference(local).inDays < 7) return NotificationPeriod.thisWeek;
  return NotificationPeriod.older;
}

String notificationPeriodLabel(NotificationPeriod p) => switch (p) {
      NotificationPeriod.today => 'Aujourd\'hui',
      NotificationPeriod.thisWeek => 'Cette semaine',
      NotificationPeriod.older => 'Plus ancien',
    };

/// Lignes regroupées par période, ordre Aujourd'hui → Plus ancien.
Map<NotificationPeriod, List<NotificationRow>> rowsByPeriod(
  List<NotificationRow> rows,
  DateTime now,
) {
  final out = <NotificationPeriod, List<NotificationRow>>{};
  for (final r in rows) {
    out.putIfAbsent(notificationPeriodOf(r.latestAt, now), () => []).add(r);
  }
  return {
    for (final p in NotificationPeriod.values)
      if (out[p] != null) p: out[p]!,
  };
}

String notificationTitle(AppNotification n) {
  final who = n.senderName;
  switch (n.type) {
    case AppNotificationType.friendRequest:
      return '$who vous a demandé en ami';
    case AppNotificationType.groupInvite:
      final group = n.payload['group_name']?.toString().trim();
      return group == null || group.isEmpty
          ? '$who vous invite dans un groupe'
          : '$who vous invite dans le groupe « $group »';
    case AppNotificationType.itemRecommendation:
      final title = n.payload['title']?.toString().trim() ?? 'un objet';
      if (n.isFriendMessage) {
        return '$who t\'a écrit à propos de « $title »';
      }
      return '$who vous recommande « $title »';
    case AppNotificationType.playShared:
      final game = n.payload['game_title']?.toString().trim() ?? 'un jeu';
      return '$who a enregistré une partie de $game avec vous. '
          'Voulez-vous l\'ajouter à votre historique ?';
    case AppNotificationType.borrowRequest:
      final title = n.payload['item_title']?.toString().trim() ?? 'un jeu';
      return '$who aimerait t\'emprunter « $title »';
    case AppNotificationType.friendAccepted:
      return '$who a accepté ta demande d\'ami';
    case AppNotificationType.activityReaction:
      final emoji = n.payload['emoji']?.toString() ?? '👍';
      final title = n.payload['item_title']?.toString().trim();
      return title == null || title.isEmpty
          ? '$who a réagi $emoji à ton activité'
          : '$who a réagi $emoji à « $title »';
    case AppNotificationType.loanDecision:
      final title = n.payload['item_title']?.toString().trim() ?? 'l\'objet';
      final accepted = n.payload['accepted'] == true;
      return accepted
          ? '$who a accepté de te prêter « $title »'
          : '$who a refusé ta demande pour « $title »';
    case AppNotificationType.groupItemChanged:
      final summary = n.summaryText;
      if (summary != null) return summary;
      final title = n.payload['last_item_title']?.toString().trim() ??
          n.payload['item_title']?.toString().trim() ??
          'un objet';
      final detail = n.payload['detail']?.toString().trim();
      final count = n.eventCount;
      if (count > 1) {
        final group = n.payload['group_name']?.toString().trim() ?? 'le groupe';
        return '$who a apporté $count modifications dans $group';
      }
      return detail == null || detail.isEmpty
          ? '$who a modifié « $title » (groupe)'
          : '$who · « $title » · $detail';
    case AppNotificationType.groupItemRemovedOffer:
      final title = n.payload['item_title']?.toString().trim() ?? 'un objet';
      return '$who a retiré « $title » du groupe — le garder chez toi ?';
    case AppNotificationType.groupItemRemovedOwner:
      final title = n.payload['item_title']?.toString().trim() ?? 'un objet';
      return '$who a retiré « $title » du groupe — il est revenu chez toi';
    case AppNotificationType.groupItemsBatchOffer:
      final summary = n.summaryText;
      if (summary != null) return summary;
      final group = n.payload['group_name']?.toString().trim() ?? 'le groupe';
      final count = n.eventCount;
      final reason = n.payload['reason']?.toString();
      if (reason == 'leave_group') {
        return '$who a quitté $group · $count objet${count > 1 ? 's' : ''} retiré${count > 1 ? 's' : ''}';
      }
      return '$count objet${count > 1 ? 's' : ''} retiré${count > 1 ? 's' : ''} de $group';
  }
}

/// « Alice, Bob et 4 autres ».
String groupedSenderSummary(List<AppNotification> items, {int maxNames = 2}) {
  final names = <String>[];
  final seen = <String>{};
  for (final n in items) {
    final name = n.senderName;
    if (seen.add(name.toLowerCase())) names.add(name);
  }
  if (names.length <= maxNames) {
    if (names.length <= 1) return names.join();
    return '${names.sublist(0, names.length - 1).join(', ')} et ${names.last}';
  }
  final others = names.length - maxNames;
  return '${names.take(maxNames).join(', ')} et $others '
      '${others == 1 ? 'autre' : 'autres'}';
}
