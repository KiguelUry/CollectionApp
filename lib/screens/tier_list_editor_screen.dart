import 'package:flutter/material.dart';

import '../models/collection_item.dart';
import '../models/user_list.dart';
import '../services/user_list_service.dart';
import '../utils/tier_list_metadata.dart';
import '../widgets/app_app_bar.dart';
import '../widgets/bgg_network_image.dart';
import 'item_detail_screen.dart';

/// Éditeur TierMaker-like (S/A/B/C/D) cross-cat via user_lists.
class TierListEditorScreen extends StatefulWidget {
  final String listId;

  const TierListEditorScreen({super.key, required this.listId});

  @override
  State<TierListEditorScreen> createState() => _TierListEditorScreenState();
}

class _TierListEditorScreenState extends State<TierListEditorScreen> {
  final _service = UserListService();
  bool _loading = true;
  UserListWithItems? _bundle;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final bundle = await _service.fetchWithItems(widget.listId);
      if (!mounted) return;
      setState(() {
        _bundle = bundle;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loading = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  Future<void> _setTier(CollectionItem item, String tierId) async {
    final list = _bundle?.list;
    if (list == null) return;
    final updated = withItemTier(list, item.id, tierId);
    await _service.update(updated);
    await _load();
  }

  Future<void> _removeItem(CollectionItem item) async {
    final list = _bundle?.list;
    if (list == null) return;
    await _service.removeItem(list.id, item.id);
    final updated = withoutItemTier(list, item.id);
    await _service.update(updated);
    await _load();
  }

  Future<void> _addItems() async {
    final list = _bundle?.list;
    if (list == null) return;
    final candidates = await _service.fetchAddableItems(list.id);
    if (!mounted) return;
    if (candidates.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Rien à ajouter depuis ta collection')),
      );
      return;
    }

    final tiers = tiersFromList(list);

    final picked = await showModalBottomSheet<({List<CollectionItem> items, String tier})>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (ctx) {
        final selected = <String>{};
        var selectedTier = tiers.first.id;
        return StatefulBuilder(
          builder: (context, setLocal) {
            final h = MediaQuery.sizeOf(context).height * 0.85;
            return SizedBox(
              height: h,
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                    child: Row(
                      children: [
                        const Expanded(
                          child: Text(
                            'Ajouter à la tier list',
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 16,
                            ),
                          ),
                        ),
                        DropdownButton<String>(
                          value: selectedTier,
                          items: [
                            for (final t in tiers)
                              DropdownMenuItem(
                                value: t.id,
                                child: Text('Rangée ${t.label}'),
                              ),
                          ],
                          onChanged: (v) {
                            if (v == null) return;
                            setLocal(() => selectedTier = v);
                          },
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: ListView.builder(
                      itemCount: candidates.length,
                      itemBuilder: (context, i) {
                        final item = candidates[i];
                        final on = selected.contains(item.id);
                        return CheckboxListTile(
                          value: on,
                          onChanged: (v) {
                            setLocal(() {
                              if (v == true) {
                                selected.add(item.id);
                              } else {
                                selected.remove(item.id);
                              }
                            });
                          },
                          secondary: item.imageUrl != null &&
                                  item.imageUrl!.isNotEmpty
                              ? SizedBox(
                                  width: 40,
                                  height: 40,
                                  child: BggNetworkImage(url: item.imageUrl!),
                                )
                              : Icon(item.category.icon),
                          title: Text(item.title, maxLines: 1),
                          subtitle: Text(item.category.label),
                        );
                      },
                    ),
                  ),
                  SafeArea(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: FilledButton(
                        onPressed: selected.isEmpty
                            ? null
                            : () {
                                Navigator.pop(
                                  context,
                                  (
                                    items: candidates
                                        .where((c) => selected.contains(c.id))
                                        .toList(),
                                    tier: selectedTier,
                                  ),
                                );
                              },
                        child: Text(
                          'Ajouter (${selected.length}) → $selectedTier',
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );

    if (picked == null || picked.items.isEmpty || !mounted) return;
    var metaList = list;
    for (final item in picked.items) {
      await _service.addItem(list.id, item.id);
      metaList = withItemTier(metaList, item.id, picked.tier);
    }
    await _service.update(metaList);
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final bundle = _bundle;
    final list = bundle?.list;
    final tiers = list == null ? defaultTierDefs() : tiersFromList(list);
    final itemTiers = list == null ? <String, String>{} : itemTiersFromList(list);
    final byId = {
      for (final i in bundle?.items ?? const <CollectionItem>[]) i.id: i,
    };

    return Scaffold(
      appBar: AppAppBar(
        title: list?.name ?? 'Tier list',
        showBackButton: true,
        actions: [
          IconButton(
            tooltip: 'Ajouter',
            onPressed: _loading ? null : _addItems,
            icon: const Icon(Icons.add_rounded),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : list == null
              ? const Center(child: Text('Liste introuvable'))
              : ListView(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
                  children: [
                    Text(
                      'Glisse mentalement : tape un objet pour changer de rangée.',
                      style: TextStyle(
                        fontSize: 12,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 10),
                    for (final tier in tiers) ...[
                      _TierRow(
                        tier: tier,
                        items: [
                          for (final e in itemTiers.entries)
                            if (e.value == tier.id && byId.containsKey(e.key))
                              byId[e.key]!,
                        ],
                        allTiers: tiers,
                        onOpen: (item) => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => ItemDetailScreen(item: item),
                          ),
                        ),
                        onMove: _setTier,
                        onRemove: _removeItem,
                      ),
                      const SizedBox(height: 8),
                    ],
                    // Orphelins (ajoutés sans tier)
                    Builder(
                      builder: (context) {
                        final orphans = (bundle?.items ?? const [])
                            .where((i) => !itemTiers.containsKey(i.id))
                            .toList();
                        if (orphans.isEmpty) return const SizedBox.shrink();
                        return _TierRow(
                          tier: const TierDef(
                            id: '_',
                            label: 'Non classés',
                            color: Color(0xFF757575),
                          ),
                          items: orphans,
                          allTiers: tiers,
                          onOpen: (item) => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => ItemDetailScreen(item: item),
                            ),
                          ),
                          onMove: _setTier,
                          onRemove: _removeItem,
                        );
                      },
                    ),
                  ],
                ),
    );
  }
}

class _TierRow extends StatelessWidget {
  final TierDef tier;
  final List<CollectionItem> items;
  final List<TierDef> allTiers;
  final ValueChanged<CollectionItem> onOpen;
  final void Function(CollectionItem item, String tierId) onMove;
  final ValueChanged<CollectionItem> onRemove;

  const _TierRow({
    required this.tier,
    required this.items,
    required this.allTiers,
    required this.onOpen,
    required this.onMove,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Theme.of(context).colorScheme.surfaceContainerLow,
      borderRadius: BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              width: 44,
              color: tier.color,
              alignment: Alignment.center,
              child: Text(
                tier.label,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontWeight: FontWeight.w900,
                  fontSize: 16,
                  color: Colors.white,
                ),
              ),
            ),
            Expanded(
              child: items.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.all(12),
                      child: Text(
                        'Vide — ajoute des objets',
                        style: TextStyle(
                          fontSize: 12,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    )
                  : SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.all(8),
                      child: Row(
                        children: [
                          for (final item in items)
                            Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: _TierThumb(
                                item: item,
                                tiers: allTiers,
                                onOpen: () => onOpen(item),
                                onMove: (id) => onMove(item, id),
                                onRemove: () => onRemove(item),
                              ),
                            ),
                        ],
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TierThumb extends StatelessWidget {
  final CollectionItem item;
  final List<TierDef> tiers;
  final VoidCallback onOpen;
  final ValueChanged<String> onMove;
  final VoidCallback onRemove;

  const _TierThumb({
    required this.item,
    required this.tiers,
    required this.onOpen,
    required this.onMove,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 72,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          InkWell(
            onTap: () async {
              final action = await showModalBottomSheet<String>(
                context: context,
                showDragHandle: true,
                builder: (ctx) => SafeArea(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ListTile(
                        leading: const Icon(Icons.open_in_new),
                        title: const Text('Ouvrir la fiche'),
                        onTap: () => Navigator.pop(ctx, 'open'),
                      ),
                      const Divider(height: 1),
                      for (final t in tiers)
                        ListTile(
                          leading: CircleAvatar(
                            backgroundColor: t.color,
                            radius: 10,
                          ),
                          title: Text('Mettre en ${t.label}'),
                          onTap: () => Navigator.pop(ctx, 'tier:${t.id}'),
                        ),
                      ListTile(
                        leading: Icon(Icons.delete_outline, color: Colors.red.shade700),
                        title: Text(
                          'Retirer de la liste',
                          style: TextStyle(color: Colors.red.shade700),
                        ),
                        onTap: () => Navigator.pop(ctx, 'remove'),
                      ),
                    ],
                  ),
                ),
              );
              if (action == null) return;
              if (action == 'open') {
                onOpen();
              } else if (action == 'remove') {
                onRemove();
              } else if (action.startsWith('tier:')) {
                onMove(action.substring(5));
              }
            },
            borderRadius: BorderRadius.circular(8),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: AspectRatio(
                aspectRatio: 1,
                child: item.imageUrl != null && item.imageUrl!.isNotEmpty
                    ? BggNetworkImage(url: item.imageUrl!)
                    : ColoredBox(
                        color: item.category.color.withValues(alpha: 0.2),
                        child: Icon(item.category.icon),
                      ),
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            item.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}
