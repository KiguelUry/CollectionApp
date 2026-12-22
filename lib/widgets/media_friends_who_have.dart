import 'package:flutter/material.dart';

import '../models/collection_category.dart';
import '../models/collection_item.dart';
import '../screens/friend_collection_screen.dart';
import '../services/friend_loan_lookup.dart';
import '../utils/copy_friend_item.dart';
import '../utils/friend_catalog_match.dart';
import '../utils/media_friend_ownership.dart';
import 'friend_note_sheet.dart';
import 'profile_avatar.dart';

/// Bloc « Amis qui l’ont » pour un jeu vidéo ou un film.
///
/// Rien n’est affiché tant que le catalogue charge ou si aucun ami ne l’a.
class MediaFriendsWhoHave extends StatefulWidget {
  const MediaFriendsWhoHave({super.key, required this.item});

  final CollectionItem item;

  @override
  State<MediaFriendsWhoHave> createState() => _MediaFriendsWhoHaveState();
}

class _MediaFriendsWhoHaveState extends State<MediaFriendsWhoHave> {
  final _lookup = FriendLoanLookup();
  bool _loading = true;
  List<FriendCatalogHit> _hits = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant MediaFriendsWhoHave oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.item.id != widget.item.id ||
        oldWidget.item.title != widget.item.title) {
      _load();
    }
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final catalog = await _lookup.visibleCatalog();
      if (!mounted) return;
      setState(() {
        _hits = friendsWhoOwnItem(widget.item, catalog);
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _hits = [];
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading || _hits.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Amis qui l’ont',
            style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              for (final hit in _hits)
                ActionChip(
                  avatar: ProfileAvatar(
                    avatarUrl: hit.friend.avatarUrl,
                    accentColorHex: hit.friend.accentColor,
                    fallbackInitial: hit.friend.username.isEmpty
                        ? '?'
                        : hit.friend.username.substring(0, 1).toUpperCase(),
                    radius: 10,
                  ),
                  label: Text(hit.friend.username),
                  onPressed: () => showMediaFriendsSheet(context, _hits),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Feuille : prêt + ouverture de la collection ami.
Future<void> showMediaFriendsSheet(
  BuildContext context,
  List<FriendCatalogHit> hits,
) {
  if (hits.isEmpty) return Future.value();
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (ctx) {
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Amis qui l’ont',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                ),
                const SizedBox(height: 8),
                for (final hit in hits) ...[
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: ProfileAvatar(
                      avatarUrl: hit.friend.avatarUrl,
                      accentColorHex: hit.friend.accentColor,
                      fallbackInitial: hit.friend.username,
                      radius: 16,
                    ),
                    title: Text(hit.friend.username),
                    subtitle: Text(
                      hit.item.isOnLoan
                          ? 'Prêté · ${hit.item.loaneeDisplayName}'
                          : 'Disponible au prêt',
                    ),
                    trailing: hit.item.isOnLoan
                        ? null
                        : TextButton(
                            onPressed: () async {
                              Navigator.pop(ctx);
                              await _askMediaFriendLoan(context, hit);
                            },
                            child: const Text('Demander'),
                          ),
                  ),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton(
                      onPressed: () {
                        Navigator.pop(ctx);
                        _openMediaFriendCollection(context, hit);
                      },
                      child: const Text('Voir sa collection'),
                    ),
                  ),
                  const SizedBox(height: 4),
                ],
              ],
            ),
          ),
        ),
      );
    },
  );
}

Future<void> _openMediaFriendCollection(
  BuildContext context,
  FriendCatalogHit hit,
) {
  return Navigator.push<void>(
    context,
    MaterialPageRoute(
      builder: (_) => FriendCollectionScreen(
        profileId: hit.friend.profileId,
        username: hit.friend.username,
        avatarUrl: hit.friend.avatarUrl,
        accentColor: hit.friend.accentColor,
        shareCollections: hit.shareCollections,
        collectionView: true,
        initialCategory: hit.item.category == CollectionCategory.movie
            ? CollectionCategory.movie
            : CollectionCategory.videogame,
      ),
    ),
  );
}

Future<void> _askMediaFriendLoan(
  BuildContext context,
  FriendCatalogHit hit,
) async {
  final note = await showFriendNoteSheet(
    context,
    title: 'Emprunter à ${hit.friend.username}',
    initialMessage: defaultLoanAskMessage(hit.item.title),
    confirmLabel: 'Demander le prêt',
  );
  if (note == null || !context.mounted) return;
  final messenger = ScaffoldMessenger.of(context);
  try {
    final msg = await requestBorrowFriendItem(hit.item, message: note);
    messenger.showSnackBar(SnackBar(content: Text(msg)));
  } catch (e) {
    messenger.showSnackBar(SnackBar(content: Text('Envoi impossible : $e')));
  }
}
