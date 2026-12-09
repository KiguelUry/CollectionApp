import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/collection_category.dart';
import '../models/collection_item.dart';
import '../models/sneaker_wear.dart';
import '../services/collection_refresh.dart';
import '../services/inventory_service.dart';
import '../widgets/app_app_bar.dart';
import '../widgets/collection_cover_image.dart';
import 'item_detail_screen.dart';

/// File « rotation » — paires portées / VNDS à suivre.
class SneakerRotationQueueScreen extends StatefulWidget {
  const SneakerRotationQueueScreen({super.key});

  @override
  State<SneakerRotationQueueScreen> createState() =>
      _SneakerRotationQueueScreenState();
}

class _SneakerRotationQueueScreenState
    extends State<SneakerRotationQueueScreen> {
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
                i.category == CollectionCategory.sneaker &&
                !i.isWishlist &&
                !i.isSold,
          )
          .where((i) {
            final w = SneakerWear.fromDbValue(i.metadata?['wear']?.toString());
            return w == SneakerWear.worn || w == SneakerWear.vnds;
          })
          .toList()
        ..sort((a, b) {
          final wa = SneakerWear.fromDbValue(a.metadata?['wear']?.toString());
          final wb = SneakerWear.fromDbValue(b.metadata?['wear']?.toString());
          final byWear = wa.index.compareTo(wb.index);
          if (byWear != 0) return byWear;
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

  Future<void> _setWear(CollectionItem item, SneakerWear wear) async {
    if (_saving.contains(item.id)) return;
    setState(() => _saving.add(item.id));
    try {
      final meta = Map<String, dynamic>.from(item.metadata ?? {});
      meta['wear'] = wear.dbValue;
      await Supabase.instance.client
          .from('collection_items')
          .update({'metadata': meta})
          .eq('id', item.id);
      InventoryService.invalidateCache();
      CollectionRefresh.instance.bump();
      if (!mounted) return;
      if (wear == SneakerWear.deadstock) {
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
    final accent = CollectionCategory.sneaker.color;
    return Scaffold(
      appBar: const AppAppBar(title: 'Rotation'),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _reload,
              child: _items.isEmpty
                  ? ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      children: [
                        const SizedBox(height: 80),
                        Icon(Icons.directions_walk_outlined,
                            size: 48, color: accent),
                        const SizedBox(height: 12),
                        Text(
                          'Aucune paire en rotation (VNDS / portée).\n'
                          'Marque l’usure sur une fiche sneaker.',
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
                        final wear = SneakerWear.fromDbValue(
                          item.metadata?['wear']?.toString(),
                        );
                        final busy = _saving.contains(item.id);
                        final brand = item.metadata?['brand']?.toString();
                        final size = item.metadata?['size_eu']?.toString();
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
                                  : Icon(Icons.directions_run, color: accent),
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
                                wear.shortLabel,
                                if (brand != null && brand.isNotEmpty) brand,
                                if (size != null && size.isNotEmpty)
                                  'EU $size',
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
                                : PopupMenuButton<SneakerWear>(
                                    onSelected: (w) => _setWear(item, w),
                                    itemBuilder: (_) => [
                                      for (final w in SneakerWear.values)
                                        PopupMenuItem(
                                          value: w,
                                          child: Text(w.label),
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
                            },
                          ),
                        );
                      },
                    ),
            ),
    );
  }
}
