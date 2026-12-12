import 'package:flutter/material.dart';

import '../models/collection_category.dart';
import '../models/collection_item.dart';
import '../models/user_list.dart';
import '../services/user_list_service.dart';
import '../utils/tier_list_metadata.dart';
import '../widgets/app_app_bar.dart';
import '../widgets/bgg_network_image.dart';
import 'item_detail_screen.dart';

/// Éditeur TierMaker-like cross-cat via user_lists.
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
  CollectionCategory? _trayCategory;
  List<CollectionItem> _trayItems = const [];
  bool _trayLoading = false;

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
      await _reloadTray();
    } catch (e) {
      if (!mounted) return;
      setState(() => _loading = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  Future<void> _reloadTray() async {
    final list = _bundle?.list;
    if (list == null) return;
    setState(() => _trayLoading = true);
    try {
      final items = await _service.fetchAddableItems(
        list.id,
        category: _trayCategory,
      );
      if (!mounted) return;
      setState(() {
        _trayItems = items.take(80).toList();
        _trayLoading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _trayLoading = false);
    }
  }

  Future<void> _persist(UserList updated) async {
    await _service.update(updated);
    await _load();
  }

  Future<void> _setTier(CollectionItem item, String tierId) async {
    final list = _bundle?.list;
    if (list == null) return;
    final already = (_bundle?.items ?? const []).any((i) => i.id == item.id);
    if (!already) {
      await _service.addItem(list.id, item.id);
    }
    await _persist(withItemTier(list, item.id, tierId));
  }

  Future<void> _removeItem(CollectionItem item) async {
    final list = _bundle?.list;
    if (list == null) return;
    await _service.removeItem(list.id, item.id);
    await _persist(withoutItemTier(list, item.id));
  }

  Future<void> _renameTier(TierDef tier) async {
    final list = _bundle?.list;
    if (list == null) return;
    final controller = TextEditingController(text: tier.label);
    final next = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Renommer la rangée'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Nom'),
          onSubmitted: (v) => Navigator.pop(ctx, v),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, controller.text),
            child: const Text('OK'),
          ),
        ],
      ),
    );
    if (next == null || !mounted) return;
    await _persist(renameTier(list, tier.id, next));
  }

  Future<void> _addTier() async {
    final list = _bundle?.list;
    if (list == null) return;
    final updated = addTierRow(list);
    if (updated == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Maximum $kMaxTierRows rangées')),
      );
      return;
    }
    await _persist(updated);
  }

  Future<void> _deleteTier(TierDef tier) async {
    final list = _bundle?.list;
    if (list == null) return;
    final tiers = tiersFromList(list);
    if (tiers.length <= 1) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Il faut au moins une rangée')),
      );
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Supprimer « ${tier.label} » ?'),
        content: const Text(
          'Les objets de cette rangée redeviendront non classés.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Supprimer'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await _persist(removeTierRow(list, tier.id));
  }

  Future<void> _addItems() async {
    final list = _bundle?.list;
    if (list == null) return;
    final candidates = await _service.fetchAddableItems(
      list.id,
      category: _trayCategory,
    );
    if (!mounted) return;
    if (candidates.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Rien à ajouter depuis ta collection')),
      );
      return;
    }

    final tiers = tiersFromList(list);
    final picked = await showModalBottomSheet<
        ({List<CollectionItem> items, String tier})>(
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
    await _persist(metaList);
  }

  @override
  Widget build(BuildContext context) {
    final bundle = _bundle;
    final list = bundle?.list;
    final tiers = list == null ? defaultTierDefs() : tiersFromList(list);
    final itemTiers =
        list == null ? <String, String>{} : itemTiersFromList(list);
    final byId = {
      for (final i in bundle?.items ?? const <CollectionItem>[]) i.id: i,
    };
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppAppBar(
        title: list?.name ?? 'Tier list',
        showBackButton: true,
        actions: [
          IconButton(
            tooltip: 'Ajouter une rangée',
            onPressed: _loading ? null : _addTier,
            icon: const Icon(Icons.playlist_add_rounded),
          ),
          IconButton(
            tooltip: 'Ajouter des objets',
            onPressed: _loading ? null : _addItems,
            icon: const Icon(Icons.add_rounded),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : list == null
              ? const Center(child: Text('Liste introuvable'))
              : Column(
                  children: [
                    Expanded(
                      child: ListView(
                        padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
                        children: [
                          Text(
                            'Maintiens une couverture pour la glisser dans une rangée.',
                            style: TextStyle(
                              fontSize: 12,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 10),
                          for (final tier in tiers) ...[
                            _TierRow(
                              tier: tier,
                              items: [
                                for (final e in itemTiers.entries)
                                  if (e.value == tier.id &&
                                      byId.containsKey(e.key))
                                    byId[e.key]!,
                              ],
                              allTiers: tiers,
                              onOpen: (item) => Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) =>
                                      ItemDetailScreen(item: item),
                                ),
                              ),
                              onMove: _setTier,
                              onRemove: _removeItem,
                              onRename: () => _renameTier(tier),
                              onDeleteRow: () => _deleteTier(tier),
                              onAcceptDrop: (item) => _setTier(item, tier.id),
                            ),
                            const SizedBox(height: 8),
                          ],
                          Builder(
                            builder: (context) {
                              final orphans = (bundle?.items ?? const [])
                                  .where((i) => !itemTiers.containsKey(i.id))
                                  .toList();
                              if (orphans.isEmpty) {
                                return const SizedBox.shrink();
                              }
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
                                    builder: (_) =>
                                        ItemDetailScreen(item: item),
                                  ),
                                ),
                                onMove: _setTier,
                                onRemove: _removeItem,
                                onAcceptDrop: (item) async {
                                  final list = _bundle?.list;
                                  if (list == null) return;
                                  await _persist(
                                    withoutItemTier(list, item.id),
                                  );
                                },
                              );
                            },
                          ),
                        ],
                      ),
                    ),
                    Material(
                      elevation: 8,
                      color: scheme.surfaceContainerHighest,
                      child: SafeArea(
                        top: false,
                        child: SizedBox(
                          height: 168,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              SizedBox(
                                height: 40,
                                child: ListView(
                                  scrollDirection: Axis.horizontal,
                                  padding:
                                      const EdgeInsets.fromLTRB(12, 8, 12, 0),
                                  children: [
                                    Padding(
                                      padding: const EdgeInsets.only(right: 8),
                                      child: FilterChip(
                                        label: const Text('Toutes'),
                                        selected: _trayCategory == null,
                                        onSelected: (_) {
                                          setState(() => _trayCategory = null);
                                          _reloadTray();
                                        },
                                      ),
                                    ),
                                    for (final c in CollectionCategory.values)
                                      Padding(
                                        padding:
                                            const EdgeInsets.only(right: 8),
                                        child: FilterChip(
                                          label: Text(c.label),
                                          selected: _trayCategory == c,
                                          avatar: Icon(c.icon, size: 16),
                                          onSelected: (_) {
                                            setState(() => _trayCategory = c);
                                            _reloadTray();
                                          },
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                              Expanded(
                                child: _trayLoading
                                    ? const Center(
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                        ),
                                      )
                                    : _trayItems.isEmpty
                                        ? Center(
                                            child: Text(
                                              'Rien à placer — tout est déjà dans la liste',
                                              style: TextStyle(
                                                fontSize: 12,
                                                color: scheme.onSurfaceVariant,
                                              ),
                                            ),
                                          )
                                        : ListView.separated(
                                            scrollDirection: Axis.horizontal,
                                            padding: const EdgeInsets.fromLTRB(
                                              12,
                                              8,
                                              12,
                                              10,
                                            ),
                                            itemCount: _trayItems.length,
                                            separatorBuilder: (_, _) =>
                                                const SizedBox(width: 8),
                                            itemBuilder: (context, i) {
                                              final item = _trayItems[i];
                                              return LongPressDraggable<
                                                  CollectionItem>(
                                                data: item,
                                                feedback: Material(
                                                  elevation: 6,
                                                  borderRadius:
                                                      BorderRadius.circular(8),
                                                  child: SizedBox(
                                                    width: 64,
                                                    height: 64,
                                                    child: item.imageUrl !=
                                                                null &&
                                                            item.imageUrl!
                                                                .isNotEmpty
                                                        ? BggNetworkImage(
                                                            url: item.imageUrl!,
                                                          )
                                                        : ColoredBox(
                                                            color: item
                                                                .category.color
                                                                .withValues(
                                                              alpha: 0.3,
                                                            ),
                                                            child: Icon(
                                                              item.category
                                                                  .icon,
                                                            ),
                                                          ),
                                                  ),
                                                ),
                                                childWhenDragging: Opacity(
                                                  opacity: 0.35,
                                                  child: _TrayThumb(item: item),
                                                ),
                                                child: _TrayThumb(item: item),
                                              );
                                            },
                                          ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
    );
  }
}

class _TrayThumb extends StatelessWidget {
  final CollectionItem item;

  const _TrayThumb({required this.item});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 72,
      child: Column(
        children: [
          ClipRRect(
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
          const SizedBox(height: 4),
          Text(
            item.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w600),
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
  final VoidCallback? onRename;
  final VoidCallback? onDeleteRow;
  final Future<void> Function(CollectionItem item)? onAcceptDrop;

  const _TierRow({
    required this.tier,
    required this.items,
    required this.allTiers,
    required this.onOpen,
    required this.onMove,
    required this.onRemove,
    this.onRename,
    this.onDeleteRow,
    this.onAcceptDrop,
  });

  @override
  Widget build(BuildContext context) {
    return DragTarget<CollectionItem>(
      onWillAcceptWithDetails: (_) => onAcceptDrop != null,
      onAcceptWithDetails: (details) {
        onAcceptDrop?.call(details.data);
      },
      builder: (context, candidate, rejected) {
        final hovering = candidate.isNotEmpty;
        return Material(
          color: hovering
              ? tier.color.withValues(alpha: 0.18)
              : Theme.of(context).colorScheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(12),
          clipBehavior: Clip.antiAlias,
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Material(
                  color: tier.color,
                  child: InkWell(
                    onTap: onRename,
                    onLongPress: onDeleteRow,
                    child: SizedBox(
                      width: 48,
                      child: Center(
                        child: Text(
                          tier.label,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontWeight: FontWeight.w900,
                            fontSize: 14,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: items.isEmpty
                      ? Padding(
                          padding: const EdgeInsets.all(12),
                          child: Text(
                            hovering
                                ? 'Déposer ici'
                                : 'Vide — glisse depuis le plateau',
                            style: TextStyle(
                              fontSize: 12,
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurfaceVariant,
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
                                  child: LongPressDraggable<CollectionItem>(
                                    data: item,
                                    feedback: Material(
                                      elevation: 6,
                                      borderRadius: BorderRadius.circular(8),
                                      child: SizedBox(
                                        width: 64,
                                        height: 64,
                                        child: item.imageUrl != null &&
                                                item.imageUrl!.isNotEmpty
                                            ? BggNetworkImage(
                                                url: item.imageUrl!,
                                              )
                                            : ColoredBox(
                                                color: item.category.color
                                                    .withValues(alpha: 0.3),
                                                child: Icon(item.category.icon),
                                              ),
                                      ),
                                    ),
                                    childWhenDragging: Opacity(
                                      opacity: 0.3,
                                      child: _TierThumb(
                                        item: item,
                                        tiers: allTiers,
                                        onOpen: () => onOpen(item),
                                        onMove: (id) => onMove(item, id),
                                        onRemove: () => onRemove(item),
                                      ),
                                    ),
                                    child: _TierThumb(
                                      item: item,
                                      tiers: allTiers,
                                      onOpen: () => onOpen(item),
                                      onMove: (id) => onMove(item, id),
                                      onRemove: () => onRemove(item),
                                    ),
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
      },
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
                        leading: Icon(
                          Icons.delete_outline,
                          color: Colors.red.shade700,
                        ),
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
