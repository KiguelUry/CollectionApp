import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/collection_category.dart';
import '../models/collection_item.dart';
import '../models/paint_status.dart';
import '../models/user_list.dart';
import '../services/collection_refresh.dart';
import '../services/inventory_service.dart';
import '../services/user_list_service.dart';
import '../utils/army_list_metadata.dart';
import '../widgets/app_app_bar.dart';
import '../widgets/collection_cover_image.dart';
import 'item_detail_screen.dart';

class MiniatureArmyDetailScreen extends StatefulWidget {
  final String listId;

  const MiniatureArmyDetailScreen({super.key, required this.listId});

  @override
  State<MiniatureArmyDetailScreen> createState() =>
      _MiniatureArmyDetailScreenState();
}

class _MiniatureArmyDetailScreenState extends State<MiniatureArmyDetailScreen> {
  final _service = UserListService();
  bool _loading = true;
  UserListWithItems? _bundle;

  Color get _accent => CollectionCategory.miniature.color;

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
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$e')),
      );
    }
  }

  Future<void> _addUnits() async {
    final candidates = await _service.fetchAddableItems(
      widget.listId,
      category: CollectionCategory.miniature,
    );
    if (!mounted) return;
    if (candidates.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Aucune miniature dispo — ajoute des kits d’abord'),
        ),
      );
      return;
    }

    final selected = await showModalBottomSheet<CollectionItem>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.7,
        minChildSize: 0.4,
        maxChildSize: 0.92,
        builder: (context, scrollController) => Column(
          children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text(
                'Ajouter une unité',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
              ),
            ),
            Expanded(
              child: ListView.builder(
                controller: scrollController,
                itemCount: candidates.length,
                itemBuilder: (context, i) {
                  final item = candidates[i];
                  final pts = unitPointsFromItem(item);
                  final paint = PaintStatus.fromDbValue(
                    item.metadata?['paint_status']?.toString(),
                  );
                  return ListTile(
                    leading: item.imageUrl != null && item.imageUrl!.isNotEmpty
                        ? CollectionCoverImage(
                            url: item.imageUrl!,
                            width: 40,
                            height: 40,
                            fit: BoxFit.cover,
                          )
                        : Icon(CollectionCategory.miniature.icon),
                    title: Text(item.title),
                    subtitle: Text(
                      [
                        if (item.listSubtitle != null) item.listSubtitle!,
                        paint.shortLabel,
                        if (pts != null) '$pts pts',
                      ].join(' · '),
                    ),
                    onTap: () => Navigator.pop(ctx, item),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );

    if (selected == null) return;
    await _service.addItem(widget.listId, selected.id);
    await _load();
  }

  Future<void> _editUnitPoints(CollectionItem item) async {
    final current = unitPointsFromItem(item);
    final ctrl = TextEditingController(
      text: current == null ? '' : '$current',
    );
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Points — ${item.title}'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            labelText: 'Points (datasheet)',
            hintText: '85',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Enregistrer'),
          ),
        ],
      ),
    );
    final raw = ctrl.text.trim();
    ctrl.dispose();
    if (saved != true || !mounted) return;

    final meta = Map<String, dynamic>.from(item.metadata ?? {});
    final parsed = int.tryParse(raw);
    if (parsed == null || parsed <= 0) {
      meta.remove(kUnitPoints);
    } else {
      meta[kUnitPoints] = parsed;
    }
    try {
      await Supabase.instance.client
          .from('collection_items')
          .update({'metadata': meta})
          .eq('id', item.id);
      InventoryService.patchRow(item.id, (row) => row['metadata'] = meta);
      CollectionRefresh.instance.bump();
      await _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Enregistrement impossible : $e')),
      );
    }
  }

  Future<void> _editLimit() async {
    final list = _bundle?.list;
    if (list == null) return;
    final current = armyPointsLimitFromList(list);
    final ctrl = TextEditingController(
      text: current == null ? '' : '$current',
    );
    final factionCtrl = TextEditingController(
      text: armyFactionFromList(list) ?? '',
    );
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Paramètres liste'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: factionCtrl,
              decoration: const InputDecoration(labelText: 'Faction'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: ctrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Limite de points'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Enregistrer'),
          ),
        ],
      ),
    );
    final limitRaw = ctrl.text.trim();
    final faction = factionCtrl.text.trim();
    ctrl.dispose();
    factionCtrl.dispose();
    if (saved != true || !mounted) return;

    final meta = Map<String, dynamic>.from(list.metadata);
    final limit = int.tryParse(limitRaw);
    if (limit == null || limit <= 0) {
      meta.remove(kArmyPointsLimit);
    } else {
      meta[kArmyPointsLimit] = limit;
    }
    if (faction.isEmpty) {
      meta.remove(kArmyFaction);
    } else {
      meta[kArmyFaction] = faction;
    }
    await _service.update(list.copyWith(metadata: meta));
    await _load();
  }

  Future<void> _removeUnit(CollectionItem item) async {
    await _service.removeItem(widget.listId, item.id);
    await _load();
  }

  Future<void> _deleteList() async {
    final list = _bundle?.list;
    if (list == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Supprimer la liste ?'),
        content: Text(
          '« ${list.name} » sera supprimée (les miniatures restent en collection).',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Annuler'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('Supprimer'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await _service.delete(list.id);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final bundle = _bundle;
    final list = bundle?.list;
    final system = list == null ? null : armySystemFromList(list);
    final total = bundle == null ? 0 : armyTotalPoints(bundle.items);
    final limit = list == null ? null : armyPointsLimitFromList(list);
    final over =
        limit != null && limit > 0 && total > limit;

    return Scaffold(
      appBar: AppAppBar(
        title: list?.name ?? 'Liste d’armée',
        actions: [
          IconButton(
            icon: const Icon(Icons.tune),
            tooltip: 'Paramètres',
            onPressed: list == null ? null : _editLimit,
          ),
          IconButton(
            icon: const Icon(Icons.delete_outline),
            tooltip: 'Supprimer',
            onPressed: _deleteList,
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _addUnits,
        backgroundColor: _accent,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: const Text('Unité'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : bundle == null
              ? const Center(child: Text('Liste introuvable'))
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(12, 12, 12, 88),
                    children: [
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: (system?.color ?? _accent)
                              .withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: (system?.color ?? _accent)
                                .withValues(alpha: 0.3),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              [
                                system?.label ?? '',
                                if (armyFactionFromList(list!) != null)
                                  armyFactionFromList(list)!,
                              ].where((s) => s.isNotEmpty).join(' · '),
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                color: system?.color ?? _accent,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              armyPointsLabel(list, bundle.items),
                              style: TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.w800,
                                color: over
                                    ? Colors.red.shade700
                                    : scheme.onSurface,
                              ),
                            ),
                            if (over)
                              Text(
                                'Au-dessus de la limite',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Colors.red.shade700,
                                ),
                              ),
                            Text(
                              '${bundle.itemCount} unité${bundle.itemCount > 1 ? 's' : ''}'
                              ' · tape une ligne pour la fiche, l’euro/pts pour éditer',
                              style: TextStyle(
                                fontSize: 12,
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      if (bundle.items.isEmpty)
                        Padding(
                          padding: const EdgeInsets.all(32),
                          child: Text(
                            'Liste vide.\nAjoute des unités avec le bouton +',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: scheme.onSurfaceVariant),
                          ),
                        )
                      else
                        ...bundle.items.map((item) {
                          final pts = unitPointsFromItem(item);
                          final paint = PaintStatus.fromDbValue(
                            item.metadata?['paint_status']?.toString(),
                          );
                          return Card(
                            child: ListTile(
                              leading: item.imageUrl != null &&
                                      item.imageUrl!.isNotEmpty
                                  ? ClipRRect(
                                      borderRadius: BorderRadius.circular(6),
                                      child: CollectionCoverImage(
                                        url: item.imageUrl!,
                                        width: 44,
                                        height: 44,
                                        fit: BoxFit.cover,
                                      ),
                                    )
                                  : Icon(CollectionCategory.miniature.icon),
                              title: Text(
                                item.title,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                              subtitle: Text(
                                [
                                  paint.shortLabel,
                                  if (item.metadata?['faction'] != null)
                                    item.metadata!['faction'].toString(),
                                ].join(' · '),
                              ),
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  TextButton(
                                    onPressed: () => _editUnitPoints(item),
                                    child: Text(
                                      pts == null ? 'Pts ?' : '$pts pts',
                                      style: TextStyle(
                                        fontWeight: FontWeight.w800,
                                        color: pts == null
                                            ? scheme.error
                                            : _accent,
                                      ),
                                    ),
                                  ),
                                  IconButton(
                                    icon: const Icon(Icons.remove_circle_outline),
                                    onPressed: () => _removeUnit(item),
                                  ),
                                ],
                              ),
                              onTap: () async {
                                await Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) =>
                                        ItemDetailScreen(item: item),
                                  ),
                                );
                                await _load();
                              },
                            ),
                          );
                        }),
                    ],
                  ),
                ),
    );
  }
}
