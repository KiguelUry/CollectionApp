import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/collection_category.dart';
import '../models/collection_item.dart';
import '../services/collection_refresh.dart';
import '../services/inventory_service.dart';
import '../utils/lego_build_progress.dart';
import '../widgets/app_app_bar.dart';
import '../widgets/collection_cover_image.dart';
import 'item_detail_screen.dart';

/// Sets / maquettes pas encore à 100 % — progression éditable.
class LegoBuildQueueScreen extends StatefulWidget {
  const LegoBuildQueueScreen({super.key});

  @override
  State<LegoBuildQueueScreen> createState() => _LegoBuildQueueScreenState();
}

class _LegoBuildQueueScreenState extends State<LegoBuildQueueScreen> {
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
                i.category == CollectionCategory.lego &&
                !i.isWishlist &&
                !i.isSold &&
                legoNeedsBuilding(i.metadata),
          )
          .toList()
        ..sort((a, b) {
          final pa = legoBuildProgress(a.metadata) ?? 0;
          final pb = legoBuildProgress(b.metadata) ?? 0;
          final byProgress = pb.compareTo(pa);
          if (byProgress != 0) return byProgress;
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

  Future<void> _setProgress(CollectionItem item, int progress) async {
    if (_saving.contains(item.id)) return;
    setState(() => _saving.add(item.id));
    try {
      final meta = Map<String, dynamic>.from(item.metadata ?? {});
      meta.addAll(legoBuildMetadataPatch(progress));
      await Supabase.instance.client
          .from('collection_items')
          .update({'metadata': meta})
          .eq('id', item.id);
      InventoryService.invalidateCache();
      CollectionRefresh.instance.bump();
      if (!mounted) return;
      if (progress >= 100) {
        setState(() => _items = _items.where((e) => e.id != item.id).toList());
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('« ${item.title} » monté ✓')),
        );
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
    return Scaffold(
      appBar: const AppAppBar(title: 'À monter'),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _reload,
              child: _items.isEmpty
                  ? ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      children: [
                        const SizedBox(height: 80),
                        Icon(
                          Icons.extension_outlined,
                          size: 48,
                          color: scheme.onSurfaceVariant,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'Tout est monté — ou ajoute un set pour commencer.',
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
                        final progress = legoBuildProgress(item.metadata) ?? 0;
                        final busy = _saving.contains(item.id);
                        return Card(
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                ListTile(
                                  contentPadding: EdgeInsets.zero,
                                  leading: SizedBox(
                                    width: 48,
                                    height: 48,
                                    child: item.imageUrl != null
                                        ? CollectionCoverImage(
                                            url: item.imageUrl!,
                                            fit: BoxFit.cover,
                                          )
                                        : Icon(
                                            Icons.extension,
                                            color: Colors.red.shade700,
                                          ),
                                  ),
                                  title: Text(
                                    item.title,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  subtitle: Text(legoBuildLabel(item.metadata)),
                                  trailing: busy
                                      ? const SizedBox(
                                          width: 22,
                                          height: 22,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                          ),
                                        )
                                      : IconButton(
                                          tooltip: 'Marquer monté',
                                          icon: const Icon(
                                            Icons.check_circle_outline,
                                          ),
                                          onPressed: () =>
                                              _setProgress(item, 100),
                                        ),
                                  onTap: () {
                                    Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) =>
                                            ItemDetailScreen(item: item),
                                      ),
                                    );
                                  },
                                ),
                                Slider(
                                  value: progress.toDouble(),
                                  max: 100,
                                  divisions: 20,
                                  label: '$progress %',
                                  onChanged: busy
                                      ? null
                                      : (v) {
                                          setState(() {
                                            final meta = Map<String, dynamic>
                                                .from(item.metadata ?? {});
                                            meta.addAll(
                                              legoBuildMetadataPatch(v.round()),
                                            );
                                            _items[i] =
                                                item.copyWith(metadata: meta);
                                          });
                                        },
                                  onChangeEnd: busy
                                      ? null
                                      : (v) => _setProgress(item, v.round()),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
            ),
    );
  }
}
