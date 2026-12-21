import 'package:flutter/material.dart';

import '../models/collection_category.dart';
import '../services/friend_loan_lookup.dart';
import '../utils/active_categories.dart';
import '../utils/copy_friend_item.dart';
import '../utils/friend_catalog_match.dart';
import '../utils/friend_private_message.dart';
import '../widgets/app_app_bar.dart';
import '../widgets/bgg_network_image.dart';
import '../widgets/friend_note_sheet.dart';
import 'friend_collection_screen.dart';

/// Demander un prêt : par ami, ou en cherchant un objet chez les amis.
class LoanRequestScreen extends StatefulWidget {
  const LoanRequestScreen({super.key});

  @override
  State<LoanRequestScreen> createState() => _LoanRequestScreenState();
}

class _LoanRequestScreenState extends State<LoanRequestScreen> {
  final _lookup = FriendLoanLookup();
  final _search = TextEditingController();
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _friends = [];
  List<FriendCatalogHit> _catalog = [];
  Set<CollectionCategory> _categories = {};
  CollectionCategory? _category;
  final _busy = <String>{};

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final friends = await _lookup.friendRows();
      final catalog = await _lookup.visibleCatalog();
      final categories = await ActiveCategories.load();
      if (!mounted) return;
      setState(() {
        _friends = friends;
        _catalog = catalog;
        _categories = categories;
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

  List<FriendCatalogHit> get _results {
    final query = _search.text;
    return [
      for (final hit in _catalog)
        if (friendItemMatchesSearch(
          hit.item,
          category: _category,
          query: query,
        ))
          hit,
    ];
  }

  void _openFriend(Map<String, dynamic> row) {
    final shared = row['share_collections'] == true;
    if (!shared) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Cet ami ne partage pas encore sa collection'),
        ),
      );
      return;
    }
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => FriendCollectionScreen(
          profileId: row['profile_id'] as String,
          username: row['username'] as String? ?? 'Ami',
          avatarUrl: row['avatar_url'] as String?,
          accentColor: row['accent_color'] as String?,
          shareCollections: true,
          collectionView: true,
        ),
      ),
    );
  }

  Future<void> _borrow(FriendCatalogHit hit) async {
    final note = await showFriendNoteSheet(
      context,
      title: 'Emprunter à ${hit.friend.username}',
      initialMessage: defaultLoanAskMessage(hit.item.title),
      confirmLabel: 'Demander le prêt',
    );
    if (note == null || !mounted) return;
    setState(() => _busy.add('b:${hit.item.id}'));
    try {
      final msg = await requestBorrowFriendItem(hit.item, message: note);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Envoi impossible : $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy.remove('b:${hit.item.id}'));
    }
  }

  Future<void> _wishlist(FriendCatalogHit hit) async {
    setState(() => _busy.add('w:${hit.item.id}'));
    try {
      final msg = await addFriendItemToWishlist(hit.item);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Ajout impossible : $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy.remove('w:${hit.item.id}'));
    }
  }

  Future<void> _message(FriendCatalogHit hit) async {
    final note = await showFriendNoteSheet(
      context,
      title: 'Message à ${hit.friend.username}',
      initialMessage: defaultLoanAskMessage(hit.item.title),
    );
    if (note == null || !mounted) return;
    setState(() => _busy.add('m:${hit.item.id}'));
    try {
      await sendFriendPrivateMessage(
        recipientId: hit.friend.profileId,
        item: hit.item,
        message: note,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Message envoyé à ${hit.friend.username}')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Envoi impossible : $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy.remove('m:${hit.item.id}'));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: const AppAppBar(title: 'Demander un prêt', showBackButton: true),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(child: Text(_error!))
              : ListView(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
                  children: [
                    Text(
                      'Par ami',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Ouvre sa collection, filtre par catégorie, puis demande un prêt ou ajoute l\'objet à ta wishlist.',
                      style: TextStyle(color: Colors.grey.shade700),
                    ),
                    const SizedBox(height: 8),
                    if (_friends.isEmpty)
                      const Text('Ajoute des amis pour voir leurs collections.')
                    else
                      for (final row in _friends)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: const CircleAvatar(
                            child: Icon(Icons.person_outline),
                          ),
                          title: Text(row['username'] as String? ?? 'Ami'),
                          subtitle: Text(
                            row['share_collections'] == true
                                ? 'Voir sa collection'
                                : 'Collection non partagée',
                          ),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () => _openFriend(row),
                        ),
                    const SizedBox(height: 18),
                    Text(
                      'Par objet',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Choisis une catégorie, cherche un titre : on indique quels amis l\'ont.',
                      style: TextStyle(color: Colors.grey.shade700),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        ChoiceChip(
                          label: const Text('Toutes'),
                          selected: _category == null,
                          onSelected: (_) => setState(() => _category = null),
                        ),
                        for (final category in _categories)
                          ChoiceChip(
                            label: Text(category.label),
                            selected: _category == category,
                            onSelected: (_) =>
                                setState(() => _category = category),
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _search,
                      onChanged: (_) => setState(() {}),
                      decoration: const InputDecoration(
                        prefixIcon: Icon(Icons.search),
                        hintText: 'Chercher un objet',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    if (_results.isEmpty)
                      Text(
                        _catalog.isEmpty
                            ? 'Aucune collection amie visible pour l\'instant.'
                            : 'Aucun ami n\'a d\'objet correspondant.',
                        style: TextStyle(color: Colors.grey.shade700),
                      )
                    else
                      for (final hit in _results.take(40)) _resultTile(hit),
                  ],
                ),
    );
  }

  Widget _resultTile(FriendCatalogHit hit) {
    final item = hit.item;
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: SizedBox(
                    width: 44,
                    height: 44,
                    child: item.imageUrl != null
                        ? BggNetworkImage(url: item.imageUrl!, fit: BoxFit.contain)
                        : ColoredBox(
                            color: item.category.color.withValues(alpha: 0.15),
                            child: Icon(item.category.icon, color: item.category.color),
                          ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      Text(
                        'Chez ${hit.friend.username} · ${item.category.label}',
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.grey.shade700,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                FilledButton.tonal(
                  onPressed: _busy.contains('b:${item.id}')
                      ? null
                      : () => _borrow(hit),
                  child: const Text('Emprunter'),
                ),
                OutlinedButton(
                  onPressed: _busy.contains('w:${item.id}')
                      ? null
                      : () => _wishlist(hit),
                  child: const Text('Wishlist'),
                ),
                TextButton(
                  onPressed: _busy.contains('m:${item.id}')
                      ? null
                      : () => _message(hit),
                  child: const Text('Message'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
