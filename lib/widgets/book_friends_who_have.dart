import 'package:flutter/material.dart';

import '../models/collection_category.dart';
import '../models/collection_item.dart';
import '../screens/friend_collection_screen.dart';
import '../services/friend_loan_lookup.dart';
import '../utils/book_friend_ownership.dart';
import '../utils/copy_friend_item.dart';
import '../utils/friend_catalog_match.dart';
import 'friend_note_sheet.dart';
import 'profile_avatar.dart';

/// Bloc compact « Amis qui l’ont » pour une série ou un tome livre.
class BookFriendsWhoHave extends StatefulWidget {
  final String seriesName;
  final CollectionItem? volumeItem;
  final int? volumeNumber;
  final List<String> isbns;

  const BookFriendsWhoHave({
    super.key,
    required this.seriesName,
    this.volumeItem,
    this.volumeNumber,
    this.isbns = const [],
  });

  @override
  State<BookFriendsWhoHave> createState() => _BookFriendsWhoHaveState();
}

class _BookFriendsWhoHaveState extends State<BookFriendsWhoHave> {
  final _lookup = FriendLoanLookup();
  bool _loading = true;
  List<BookFriendOwnerHit> _hits = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant BookFriendsWhoHave oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.seriesName != widget.seriesName ||
        oldWidget.volumeItem?.id != widget.volumeItem?.id ||
        oldWidget.volumeNumber != widget.volumeNumber) {
      _load();
    }
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final catalog = await _lookup.visibleCatalog();
      if (!mounted) return;
      setState(() {
        _hits = matchFriendsWhoOwnBook(
          seriesName: widget.seriesName,
          catalog: catalog,
          volumeItem: widget.volumeItem,
          volumeNumber: widget.volumeNumber,
          isbns: widget.isbns,
        );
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

  Future<void> _showVolumes(BookFriendOwnerHit hit) {
    return showBookFriendsSheet(context, [hit]);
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
                    avatarUrl: hit.hit.friend.avatarUrl,
                    accentColorHex: hit.hit.friend.accentColor,
                    fallbackInitial: hit.username.isEmpty
                        ? '?'
                        : hit.username.substring(0, 1).toUpperCase(),
                    radius: 10,
                  ),
                  label: Text('${hit.username} · ${hit.volumesLabel}'),
                  onPressed: () => _showVolumes(hit),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Feuille détaillée : amis et tomes, demande de prêt, collection filtrée.
Future<void> showBookFriendsSheet(
  BuildContext context,
  List<BookFriendOwnerHit> hits,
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
                for (final hit in hits) ...[
                  Text(
                    '${hit.username} · ${hit.volumesLabel}',
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 8),
                  for (final item in hit.volumesSorted)
                    ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text(item.title),
                      subtitle: Text(
                        item.isOnLoan
                            ? 'Prêté · ${item.loaneeDisplayName}'
                            : 'Disponible au prêt',
                      ),
                      trailing: item.isOnLoan
                          ? null
                          : TextButton(
                              onPressed: () async {
                                Navigator.pop(ctx);
                                await _askBookFriendLoan(context, hit, item);
                              },
                              child: const Text('Demander'),
                            ),
                    ),
                  TextButton(
                    onPressed: () {
                      Navigator.pop(ctx);
                      _openBookFriendCollection(context, hit);
                    },
                    child: const Text('Voir sa collection'),
                  ),
                  const SizedBox(height: 8),
                ],
              ],
            ),
          ),
        ),
      );
    },
  );
}

Future<void> _openBookFriendCollection(
  BuildContext context,
  BookFriendOwnerHit hit,
) {
  return Navigator.push<void>(
    context,
    MaterialPageRoute(
      builder: (_) => FriendCollectionScreen(
        profileId: hit.hit.friend.profileId,
        username: hit.hit.friend.username,
        avatarUrl: hit.hit.friend.avatarUrl,
        accentColor: hit.hit.friend.accentColor,
        shareCollections: hit.hit.shareCollections,
        collectionView: true,
        initialCategory: CollectionCategory.book,
      ),
    ),
  );
}

Future<void> _askBookFriendLoan(
  BuildContext context,
  BookFriendOwnerHit hit,
  CollectionItem item,
) async {
  final note = await showFriendNoteSheet(
    context,
    title: 'Emprunter à ${hit.username}',
    initialMessage: defaultLoanAskMessage(item.title),
    confirmLabel: 'Demander le prêt',
  );
  if (note == null || !context.mounted) return;
  final messenger = ScaffoldMessenger.of(context);
  try {
    final msg = await requestBorrowFriendItem(item, message: note);
    messenger.showSnackBar(SnackBar(content: Text(msg)));
  } catch (e) {
    messenger.showSnackBar(SnackBar(content: Text('Envoi impossible : $e')));
  }
}
