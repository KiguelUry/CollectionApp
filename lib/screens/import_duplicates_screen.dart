import 'package:flutter/material.dart';

import '../models/collection_category.dart';
import '../models/collection_item.dart';
import '../services/import_duplicate_service.dart';
import '../widgets/app_app_bar.dart';
import '../widgets/bgg_network_image.dart';
import 'item_detail_screen.dart';

Future<void> showImportDuplicatesScreen(
  BuildContext context, {
  CollectionCategory? category,
}) {
  return Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) => ImportDuplicatesScreen(category: category),
    ),
  );
}

class ImportDuplicatesScreen extends StatefulWidget {
  final CollectionCategory? category;

  const ImportDuplicatesScreen({super.key, this.category});

  @override
  State<ImportDuplicatesScreen> createState() => _ImportDuplicatesScreenState();
}

class _ImportDuplicatesScreenState extends State<ImportDuplicatesScreen> {
  bool _loading = true;
  List<DuplicateCandidateGroup> _groups = const [];
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final found = await ImportDuplicateService.findCandidates(
        category: widget.category,
      );
      final filtered =
          found.where((g) => !ImportDuplicateService.isIgnored(g)).toList();
      if (!mounted) return;
      setState(() {
        _groups = filtered;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = '$e';
      });
    }
  }

  Future<void> _keep(DuplicateCandidateGroup group, CollectionItem keeper) async {
    final discard = group.items.where((i) => i.id != keeper.id).toList();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Garder cette fiche ?'),
        content: Text(
          'On conserve « ${keeper.title} »'
          '${discard.length == 1 ? ' et on supprime l’autre' : ' et on supprime les ${discard.length} autres'}'
          '. Les quantités et métadonnées utiles sont fusionnées.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Fusionner'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await ImportDuplicateService.resolveKeep(keeper, discard);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Doublons fusionnés')),
      );
      await _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Erreur : $e')),
      );
    }
  }

  Future<void> _ignore(DuplicateCandidateGroup group) async {
    await ImportDuplicateService.resolveIgnorePair(group.items);
    if (!mounted) return;
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final title = widget.category == null
        ? 'Doublons d’import'
        : 'Doublons · ${widget.category!.label}';
    return Scaffold(
      appBar: AppAppBar(title: title),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(child: Text(_error!))
              : _groups.isEmpty
                  ? const _Empty()
                  : RefreshIndicator(
                      onRefresh: _load,
                      child: ListView.separated(
                        padding: const EdgeInsets.fromLTRB(12, 12, 12, 32),
                        itemCount: _groups.length + 1,
                        separatorBuilder: (_, _) => const SizedBox(height: 10),
                        itemBuilder: (context, index) {
                          if (index == 0) {
                            return Text(
                              '${_groups.length} groupe${_groups.length > 1 ? 's' : ''} suspect${_groups.length > 1 ? 's' : ''} '
                              'dans ta collection perso '
                              '(pas les copies groupe / amis).\n'
                              'Plusieurs fiches pour le même titre — '
                              'pas juste une quantité ×2. '
                              '« Suggéré » = la plus complète. '
                              'Garder = fusionner ; l’autre est supprimée.',
                              style: TextStyle(
                                color: Theme.of(context)
                                    .colorScheme
                                    .onSurfaceVariant,
                                height: 1.35,
                              ),
                            );
                          }
                          return _GroupCard(
                            group: _groups[index - 1],
                            onKeep: (item) => _keep(_groups[index - 1], item),
                            onIgnore: () => _ignore(_groups[index - 1]),
                            onOpen: (item) async {
                              await Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => ItemDetailScreen(item: item),
                                ),
                              );
                              if (mounted) _load();
                            },
                          );
                        },
                      ),
                    ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.verified_outlined, size: 48, color: Colors.grey.shade400),
            const SizedBox(height: 12),
            const Text(
              'Aucun quasi-doublon détecté',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
            ),
            const SizedBox(height: 8),
            Text(
              'On cherche les mêmes ids catalogue (TMDB, Discogs, Steam, BGG…) '
              'ou des titres quasi identiques après import.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.grey.shade600, height: 1.35),
            ),
          ],
        ),
      ),
    );
  }
}

class _GroupCard extends StatelessWidget {
  final DuplicateCandidateGroup group;
  final ValueChanged<CollectionItem> onKeep;
  final VoidCallback onIgnore;
  final ValueChanged<CollectionItem> onOpen;

  const _GroupCard({
    required this.group,
    required this.onKeep,
    required this.onIgnore,
    required this.onOpen,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final suggested = group.suggestedKeeper;
    return Card(
      elevation: 0,
      color: scheme.surfaceContainerHighest.withValues(alpha: 0.55),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    group.reason,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: scheme.primary,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: onIgnore,
                  child: const Text('Pas des doublons'),
                ),
              ],
            ),
            for (final item in group.items)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: SizedBox(
                    width: 48,
                    height: 48,
                    child: item.imageUrl != null && item.imageUrl!.isNotEmpty
                        ? BggNetworkImage(url: item.imageUrl!)
                        : ColoredBox(
                            color: item.category.color.withValues(alpha: 0.15),
                            child: Icon(
                              item.category.icon,
                              color: item.category.color,
                            ),
                          ),
                  ),
                ),
                title: Text(item.title, maxLines: 2, overflow: TextOverflow.ellipsis),
                subtitle: Text(
                  [
                    item.category.label,
                    '×${item.quantity < 1 ? 0 : item.quantity}',
                    if (item.groupName != null && item.groupName!.isNotEmpty)
                      item.groupName!
                    else
                      'Perso',
                    if (item.rating != null)
                      '★ ${item.rating!.toStringAsFixed(1)}',
                    if (item.id == suggested.id) 'suggéré',
                  ].join(' · '),
                ),
                trailing: FilledButton.tonal(
                  onPressed: () => onKeep(item),
                  child: const Text('Garder'),
                ),
                onTap: () => onOpen(item),
              ),
          ],
        ),
      ),
    );
  }
}
