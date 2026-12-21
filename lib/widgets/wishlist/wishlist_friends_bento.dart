import 'package:flutter/material.dart';

import '../../models/collection_item.dart';
import '../../services/friend_loan_lookup.dart';
import '../../utils/copy_friend_item.dart';
import '../../utils/friend_catalog_match.dart';
import '../../utils/friend_private_message.dart';
import '../detail_bento_tile.dart';
import '../friend_note_sheet.dart';

/// Sur une fiche wishlist : quels amis ont déjà l'objet, prêt et message.
class WishlistFriendsBento extends StatefulWidget {
  final CollectionItem item;

  const WishlistFriendsBento({super.key, required this.item});

  @override
  State<WishlistFriendsBento> createState() => _WishlistFriendsBentoState();
}

class _WishlistFriendsBentoState extends State<WishlistFriendsBento> {
  final _lookup = FriendLoanLookup();
  bool _expanded = false;
  bool _loading = true;
  String? _error;
  List<FriendCatalogHit> _owners = [];
  final _busy = <String>{};

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant WishlistFriendsBento oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.item.id != widget.item.id ||
        oldWidget.item.title != widget.item.title) {
      _load();
    }
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final owners = await _lookup.ownersOf(widget.item);
      if (!mounted) return;
      setState(() {
        _owners = owners;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = '$e';
        _loading = false;
      });
    }
  }

  String get _subtitle {
    if (_loading) return 'Recherche chez tes amis…';
    if (_error != null) return 'Impossible de vérifier les collections amies';
    if (_owners.isEmpty) return 'Aucun ami ne l\'a pour l\'instant';
    if (_owners.length == 1) {
      return '${_owners.first.friend.username} l\'a déjà';
    }
    return '${_owners.length} amis l\'ont déjà';
  }

  Future<void> _borrow(FriendCatalogHit hit) async {
    final note = await showFriendNoteSheet(
      context,
      title: 'Emprunter à ${hit.friend.username}',
      initialMessage: defaultLoanAskMessage(widget.item.title),
      confirmLabel: 'Demander le prêt',
    );
    if (note == null || !mounted) return;
    setState(() => _busy.add('borrow:${hit.item.id}'));
    final messenger = ScaffoldMessenger.of(context);
    try {
      final msg = await requestBorrowFriendItem(hit.item, message: note);
      messenger.showSnackBar(SnackBar(content: Text(msg)));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('Envoi impossible : $e')));
    } finally {
      if (mounted) setState(() => _busy.remove('borrow:${hit.item.id}'));
    }
  }

  Future<void> _message(FriendCatalogHit hit) async {
    final note = await showFriendNoteSheet(
      context,
      title: 'Message à ${hit.friend.username}',
      initialMessage: defaultLoanAskMessage(widget.item.title),
    );
    if (note == null || !mounted) return;
    setState(() => _busy.add('msg:${hit.friend.profileId}'));
    final messenger = ScaffoldMessenger.of(context);
    try {
      await sendFriendPrivateMessage(
        recipientId: hit.friend.profileId,
        item: hit.item,
        message: note,
      );
      messenger.showSnackBar(
        SnackBar(content: Text('Message envoyé à ${hit.friend.username}')),
      );
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('Envoi impossible : $e')));
    } finally {
      if (mounted) setState(() => _busy.remove('msg:${hit.friend.profileId}'));
    }
  }

  @override
  Widget build(BuildContext context) {
    return DetailBentoTile(
      icon: Icons.handshake_outlined,
      title: 'Chez tes amis',
      subtitle: _subtitle,
      accent: widget.item.category.color,
      expanded: _expanded,
      onTap: () => setState(() => _expanded = !_expanded),
      child: _loading
          ? const Padding(
              padding: EdgeInsets.all(16),
              child: Center(child: CircularProgressIndicator()),
            )
          : _owners.isEmpty
              ? Padding(
                  padding: const EdgeInsets.fromLTRB(4, 4, 4, 8),
                  child: Text(
                    _error ??
                        'Personne dans tes amis ne possède cet objet, '
                            'ou leur collection n\'est pas partagée.',
                    style: TextStyle(color: Colors.grey.shade700),
                  ),
                )
              : Column(
                  children: [
                    for (final hit in _owners)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              hit.friend.username,
                              style: const TextStyle(fontWeight: FontWeight.w700),
                            ),
                            const SizedBox(height: 6),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                FilledButton.tonal(
                                  onPressed: _busy.contains('borrow:${hit.item.id}')
                                      ? null
                                      : () => _borrow(hit),
                                  child: const Text('Demander un prêt'),
                                ),
                                OutlinedButton(
                                  onPressed: _busy
                                          .contains('msg:${hit.friend.profileId}')
                                      ? null
                                      : () => _message(hit),
                                  child: const Text('Message'),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
    );
  }
}
