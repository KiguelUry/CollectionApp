import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/collection_category.dart';
import '../models/collection_item.dart';
import '../models/paint_status.dart';
import '../services/collection_refresh.dart';
import '../services/inventory_service.dart';
import '../widgets/app_app_bar.dart';
import '../widgets/collection_cover_image.dart';
import 'item_detail_screen.dart';

/// File « à peindre / à monter » pour Warhammer & miniatures.
class MiniaturePaintQueueScreen extends StatefulWidget {
  const MiniaturePaintQueueScreen({super.key});

  @override
  State<MiniaturePaintQueueScreen> createState() =>
      _MiniaturePaintQueueScreenState();
}

class _MiniaturePaintQueueScreenState extends State<MiniaturePaintQueueScreen> {
  bool _loading = true;
  List<CollectionItem> _items = [];
  final _saving = <String>{};

  @override
  void initState() {
    super.initState();
    CollectionRefresh.instance.addListener(_reload);
    _reload();
  }

  @override
  void dispose() {
    CollectionRefresh.instance.removeListener(_reload);
    super.dispose();
  }

  Future<void> _reload() async {
    setState(() => _loading = true);
    try {
      final all = await InventoryService().fetchOwnedItems();
      final queue = all
          .where(
            (i) =>
                i.category == CollectionCategory.miniature &&
                !i.isWishlist &&
                !i.isSold &&
                PaintStatus.fromDbValue(
                      i.metadata?['paint_status']?.toString(),
                    ) !=
                    PaintStatus.finished,
          )
          .toList()
        ..sort((a, b) {
          final sa = PaintStatus.fromDbValue(
            a.metadata?['paint_status']?.toString(),
          ).index;
          final sb = PaintStatus.fromDbValue(
            b.metadata?['paint_status']?.toString(),
          ).index;
          final byStatus = sb.compareTo(sa);
          if (byStatus != 0) return byStatus;
          return a.title.toLowerCase().compareTo(b.title.toLowerCase());
        });
      if (!mounted) return;
      setState(() {
        _items = queue;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _setStatus(CollectionItem item, PaintStatus status) async {
    if (_saving.contains(item.id)) return;
    setState(() => _saving.add(item.id));
    try {
      final meta = Map<String, dynamic>.from(item.metadata ?? {});
      meta['paint_status'] = status.dbValue;
      await Supabase.instance.client
          .from('collection_items')
          .update({'metadata': meta})
          .eq('id', item.id);
      InventoryService.invalidateCache();
      CollectionRefresh.instance.bump();
      if (!mounted) return;
      if (status == PaintStatus.finished) {
        setState(() => _items = _items.where((e) => e.id != item.id).toList());
      } else {
        setState(() {
          _items = [
            for (final e in _items)
              if (e.id == item.id) e.copyWith(metadata: meta) else e,
          ];
        });
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Impossible d’enregistrer : $e')),
      );
    } finally {
      if (mounted) setState(() => _saving.remove(item.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final accent = CollectionCategory.miniature.color;
    return Scaffold(
      appBar: const AppAppBar(title: 'À peindre'),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _reload,
              child: _items.isEmpty
                  ? ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      children: [
                        const SizedBox(height: 80),
                        Icon(Icons.brush_outlined, size: 48, color: accent),
                        const SizedBox(height: 12),
                        Text(
                          'Tout est peint — ou ajoute un kit pour commencer.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: scheme.onSurfaceVariant),
                        ),
                      ],
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
                      itemCount: _items.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 8),
                      itemBuilder: (ctx, i) {
                        final item = _items[i];
                        final status = PaintStatus.fromDbValue(
                          item.metadata?['paint_status']?.toString(),
                        );
                        final busy = _saving.contains(item.id);
                        final faction =
                            item.metadata?['faction']?.toString().trim();
                        return Card(
                          child: ListTile(
                            leading: SizedBox(
                              width: 48,
                              height: 48,
                              child: item.imageUrl != null
                                  ? CollectionCoverImage(
                                      url: item.imageUrl!,
                                      fit: BoxFit.cover,
                                    )
                                  : Icon(Icons.sports_martial_arts_outlined,
                                      color: accent),
                            ),
                            title: Text(
                              item.title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style:
                                  const TextStyle(fontWeight: FontWeight.w700),
                            ),
                            subtitle: Text(
                              [
                                status.shortLabel,
                                if (faction != null && faction.isNotEmpty)
                                  faction,
                              ].join(' · '),
                            ),
                            trailing: busy
                                ? const SizedBox(
                                    width: 22,
                                    height: 22,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : PopupMenuButton<PaintStatus>(
                                    tooltip: 'Statut',
                                    onSelected: (s) => _setStatus(item, s),
                                    itemBuilder: (_) => [
                                      for (final s in PaintStatus.values)
                                        PopupMenuItem(
                                          value: s,
                                          child: Text(s.label),
                                        ),
                                    ],
                                    child: Chip(
                                      label: Text(status.shortLabel),
                                      visualDensity: VisualDensity.compact,
                                    ),
                                  ),
                            onTap: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => ItemDetailScreen(item: item),
                                ),
                              );
                            },
                          ),
                        );
                      },
                    ),
            ),
    );
  }
}
