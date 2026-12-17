import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/app_notification.dart';
import '../services/collection_change_history_service.dart';
import '../services/loan_service.dart';
import '../utils/item_recommendation.dart';
import '../utils/notification_grouping.dart';
import '../utils/wishlist_promote.dart';
import 'collection_refresh.dart';
import 'friend_service.dart';
import 'play_share_service.dart';
import 'profile_cache_service.dart';

/// Centre de notifications (table `app_notifications`).
class NotificationService extends ChangeNotifier with WidgetsBindingObserver {
  NotificationService._();
  static final instance = NotificationService._();

  static const _table = 'app_notifications';
  /// Polling rare : évite une lecture SQL toutes les minutes en arrière-plan.
  static const _pollInterval = Duration(minutes: 5);
  static const _fetchLimit = 80;

  SupabaseClient get _client => Supabase.instance.client;
  String? get _userId => _client.auth.currentUser?.id;

  List<AppNotification> _items = [];
  bool _loading = false;
  Timer? _poll;
  int _listeners = 0;
  bool _observing = false;
  bool _hidden = false;
  DateTime? _lastSuccessAt;

  List<AppNotification> get notifications => List.unmodifiable(_items);
  List<NotificationRow> get rows => groupNotifications(_items);
  int get unreadCount => unreadNotificationCount(_items);
  bool get loading => _loading;

  /// Démarre le rafraîchissement périodique (cloche visible).
  void attach() {
    _listeners++;
    if (!_observing) {
      WidgetsBinding.instance.addObserver(this);
      _observing = true;
    }
    if (_listeners == 1 && !_hidden) {
      unawaited(refresh(force: true));
      _startPoll();
    }
  }

  void detach() {
    _listeners = (_listeners - 1).clamp(0, 1 << 20);
    if (_listeners == 0) {
      _poll?.cancel();
      _poll = null;
    }
  }

  void _startPoll() {
    _poll?.cancel();
    final elapsed = _lastSuccessAt == null
        ? _pollInterval
        : DateTime.now().difference(_lastSuccessAt!);
    final wait = elapsed >= _pollInterval
        ? Duration.zero
        : _pollInterval - elapsed;
    _poll = Timer(wait, () {
      unawaited(refresh(force: true));
      _poll = Timer.periodic(_pollInterval, (_) => refresh(force: true));
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final hidden = state == AppLifecycleState.hidden ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached;
    if (hidden == _hidden) return;
    _hidden = hidden;
    _poll?.cancel();
    _poll = null;
    if (!_hidden && _listeners > 0) {
      _startPoll();
      unawaited(refresh());
    }
  }

  Future<void> refresh({bool force = false}) async {
    if (_hidden) return;
    if (!force &&
        _lastSuccessAt != null &&
        DateTime.now().difference(_lastSuccessAt!) < _pollInterval) {
      return;
    }
    final uid = _userId;
    if (uid == null || _loading) return;
    _loading = true;
    try {
      final rows = await _client
          .from(_table)
          .select()
          .eq('recipient_id', uid)
          .order('created_at', ascending: false)
          .limit(_fetchLimit);
      _items = [
        for (final r in rows as List)
          ?AppNotification.tryFromJson(Map<String, dynamic>.from(r as Map)),
      ];
      _lastSuccessAt = DateTime.now();
    } catch (e) {
      // Table absente (migration non jouée) : centre vide, pas de crash.
      if (kDebugMode) debugPrint('Notifications: $e');
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  void _replaceLocal(Iterable<String> ids, AppNotificationStatus status) {
    final set = ids.toSet();
    _items = [
      for (final n in _items)
        set.contains(n.id) ? n.copyWith(status: status) : n,
    ];
    notifyListeners();
  }

  Future<void> _setStatus(
    Iterable<String> ids,
    AppNotificationStatus status,
  ) async {
    final list = ids.toList();
    if (list.isEmpty) return;
    _replaceLocal(list, status);
    await _client
        .from(_table)
        .update({
          'status': status.dbValue,
          'read_at': DateTime.now().toUtc().toIso8601String(),
        })
        .inFilter('id', list);
  }

  /// Marque comme vues (sans répondre) les notifications non lues.
  Future<void> markRead(Iterable<AppNotification> items) async {
    final ids = items.where((n) => n.isUnread).map((n) => n.id);
    try {
      await _setStatus(ids, AppNotificationStatus.read);
    } catch (e) {
      if (kDebugMode) debugPrint('Notifications markRead: $e');
    }
  }

  Future<void> markAllRead() => markRead(_items);

  /// Envoi client (recommandation, invitation groupe, partie partagée).
  /// Les doublons ([dedupeKey]) sont ignorés silencieusement, sauf si
  /// [replaceExisting] : l'ancienne notification envoyée est remplacée
  /// (ex. réinviter après un refus).
  Future<void> send({
    required String recipientId,
    required AppNotificationType type,
    required Map<String, dynamic> payload,
    String? dedupeKey,
    bool replaceExisting = false,
  }) async {
    final uid = _userId;
    if (uid == null || recipientId == uid) return;
    if (replaceExisting && dedupeKey != null) {
      await _client
          .from(_table)
          .delete()
          .eq('recipient_id', recipientId)
          .eq('sender_id', uid)
          .eq('dedupe_key', dedupeKey);
    }
    final row = {
      'recipient_id': recipientId,
      'sender_id': uid,
      'type': type.dbValue,
      'payload': {
        'sender_username': ProfileCacheService.instance.profile?.username,
        ...payload,
      },
      'dedupe_key': ?dedupeKey,
    };
    try {
      await _client.from(_table).insert(row);
    } on PostgrestException catch (e) {
      // 23505 = déjà envoyée (dedupe_key).
      if (e.code != '23505') rethrow;
    }
  }

  /// Accepte : retourne un message à afficher.
  Future<String> accept(AppNotification n) async {
    late final String message;
    switch (n.type) {
      case AppNotificationType.friendRequest:
        final friendshipId = n.payload['friendship_id']?.toString();
        if (friendshipId == null) throw Exception('Demande introuvable');
        await FriendService().acceptFriendRequest(friendshipId);
        message = '${n.senderName} fait maintenant partie de tes amis';
      case AppNotificationType.groupInvite:
        await _client.rpc(
          'accept_group_invite',
          params: {'p_notification_id': n.id},
        );
        _replaceLocal([n.id], AppNotificationStatus.accepted);
        return 'Tu as rejoint le groupe';
      case AppNotificationType.itemRecommendation:
        message = await _addRecommendationToWishlist(n);
      case AppNotificationType.playShared:
        message = await PlayShareService.instance.importSharedPlay(n.payload);
      case AppNotificationType.borrowRequest:
        message = await _lendToSender(n);
      case AppNotificationType.groupItemRemovedOffer:
      case AppNotificationType.groupItemRemovedOwner:
        await _client.rpc(
          'accept_group_item_offer',
          params: {'p_notification_id': n.id},
        );
        _replaceLocal([n.id], AppNotificationStatus.accepted);
        CollectionRefresh.instance.bump();
        return n.type == AppNotificationType.groupItemRemovedOwner
            ? 'Objet conservé dans ta collection'
            : 'Ajouté chez toi (« Chez moi »)';
      case AppNotificationType.groupItemsBatchOffer:
        // Accept all by default; UI may call [acceptBatchOffer] with a selection.
        return acceptBatchOffer(n);
      case AppNotificationType.friendAccepted:
      case AppNotificationType.activityReaction:
      case AppNotificationType.loanDecision:
      case AppNotificationType.groupItemChanged:
        message = 'OK';
    }
    await _setStatus([n.id], AppNotificationStatus.accepted);
    return message;
  }

  /// Garde une sélection (ou tout) depuis une notif batch.
  Future<String> acceptBatchOffer(
    AppNotification n, {
    List<String>? selectedItemIds,
  }) async {
    if (n.type != AppNotificationType.groupItemsBatchOffer) {
      return accept(n);
    }
    await _client.rpc(
      'accept_group_items_batch_offer',
      params: {
        'p_notification_id': n.id,
        if (selectedItemIds != null) 'p_selected_item_ids': selectedItemIds,
      },
    );
    _replaceLocal([n.id], AppNotificationStatus.accepted);
    CollectionRefresh.instance.bump();
    final count = selectedItemIds?.length ?? n.eventCount;
    return count <= 1
        ? 'Ajouté chez toi (« Chez moi »)'
        : '$count objets ajoutés chez toi';
  }

  /// Owner : supprimer la fiche perso après retrait du groupe par un membre.
  Future<String> declineOwnerRemovedItem(AppNotification n) async {
    if (n.type != AppNotificationType.groupItemRemovedOwner) {
      return decline(n);
    }
    await _client.rpc(
      'delete_own_item_from_owner_notice',
      params: {'p_notification_id': n.id},
    );
    _replaceLocal([n.id], AppNotificationStatus.declined);
    CollectionRefresh.instance.bump();
    return 'Objet supprimé de ta collection';
  }

  /// « Prêter » : marque l'objet comme prêté au demandeur.
  Future<String> _lendToSender(AppNotification n) async {
    final uid = _userId;
    final itemId = n.payload['item_id']?.toString();
    final senderId = n.senderId;
    if (uid == null ||
        itemId == null ||
        itemId.isEmpty ||
        senderId == null ||
        senderId.isEmpty) {
      throw Exception('Demande d\'emprunt invalide');
    }
    final updated = await LoanService().lendToFriend(
      itemId: itemId,
      profileId: senderId,
      displayName: n.senderName,
    );
    unawaited(
      CollectionChangeHistoryService.instance.recordLoan(
        item: updated,
        borrower: n.senderName,
      ),
    );
    CollectionRefresh.instance.bump();
    final title = n.payload['item_title']?.toString() ?? updated.title;
    unawaited(
      send(
        recipientId: senderId,
        type: AppNotificationType.loanDecision,
        payload: {
          'item_id': itemId,
          'item_title': title,
          'accepted': true,
        },
        dedupeKey: 'loan_ok:$itemId:$senderId:${DateTime.now().millisecondsSinceEpoch}',
      ),
    );
    return '« $title » est marqué comme prêté à ${n.senderName}';
  }

  Future<String> decline(AppNotification n) async {
    if (n.type == AppNotificationType.groupItemRemovedOwner) {
      return declineOwnerRemovedItem(n);
    }
    if (n.type == AppNotificationType.friendRequest) {
      final friendshipId = n.payload['friendship_id']?.toString();
      if (friendshipId != null) {
        await FriendService().rejectFriendRequest(friendshipId);
      }
    }
    if (n.type == AppNotificationType.borrowRequest &&
        n.senderId != null &&
        n.senderId!.isNotEmpty) {
      final title = n.payload['item_title']?.toString() ?? 'l\'objet';
      unawaited(
        send(
          recipientId: n.senderId!,
          type: AppNotificationType.loanDecision,
          payload: {
            'item_id': n.payload['item_id'],
            'item_title': title,
            'accepted': false,
          },
          dedupeKey:
              'loan_no:${n.payload['item_id']}:${n.senderId}:${DateTime.now().millisecondsSinceEpoch}',
        ),
      );
    }
    await _setStatus([n.id], AppNotificationStatus.declined);
    return n.type == AppNotificationType.borrowRequest
        ? 'Demande de prêt refusée'
        : 'Refusé';
  }

  /// Demandes d'emprunt en attente (pour l'écran Prêts / Échos).
  List<AppNotification> pendingBorrowRequests() {
    return [
      for (final n in _items)
        if (n.type == AppNotificationType.borrowRequest && n.isPending) n,
    ];
  }

  Future<String> _addRecommendationToWishlist(AppNotification n) async {
    final uid = _userId;
    if (uid == null) throw Exception('Non connecté');
    final draft = wishlistDraftFromRecommendation(n.payload, userId: uid);
    if (draft == null) throw Exception('Recommandation invalide');

    for (final wishlist in [true, false]) {
      final bggId = draft.metadata?['bgg_id']?.toString();
      final existing = wishlist
          ? await findWishlistDuplicate(
              title: draft.title,
              categoryDb: draft.category.dbValue,
              bggId: bggId,
            )
          : await findOwnedDuplicate(
              title: draft.title,
              categoryDb: draft.category.dbValue,
              bggId: bggId,
            );
      if (existing != null) {
        return wishlist
            ? '« ${draft.title} » est déjà dans ta wishlist'
            : 'Tu possèdes déjà « ${draft.title} »';
      }
    }

    await _client
        .from('collection_items')
        .insert(draft.toInsertJson(isWishlist: true, addedBy: uid));
    CollectionRefresh.instance.bump();
    return '« ${draft.title} » ajouté à ta wishlist';
  }

  @visibleForTesting
  void debugSetItems(List<AppNotification> items) {
    _items = items;
    notifyListeners();
  }
}
