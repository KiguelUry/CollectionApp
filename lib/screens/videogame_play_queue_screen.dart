import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/collection_category.dart';
import '../models/collection_item.dart';
import '../models/videogame_platform.dart';
import '../services/collection_refresh.dart';
import '../services/inventory_service.dart';
import '../utils/videogame_metadata.dart';
import '../widgets/app_app_bar.dart';
import '../widgets/collection_cover_image.dart';
import 'item_detail_screen.dart';

/// File « À jouer / En cours » — backlog JV.
class VideogamePlayQueueScreen extends StatefulWidget {
  const VideogamePlayQueueScreen({super.key});

  @override
  State<VideogamePlayQueueScreen> createState() =>
      _VideogamePlayQueueScreenState();
}

class _VideogamePlayQueueScreenState extends State<VideogamePlayQueueScreen> {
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
                i.category == CollectionCategory.videogame &&
                !i.isWishlist &&
                !i.isSold,
          )
          .where((i) {
            final s = videogamePlayStatus(i.metadata);
            return s == VideogamePlayStatus.backlog ||
                s == VideogamePlayStatus.playing;
          })
          .toList()
        ..sort((a, b) {
          final sa = videogamePlayStatus(a.metadata).index;
          final sb = videogamePlayStatus(b.metadata).index;
          // playing first, then backlog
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

  Future<void> _setStatus(
    CollectionItem item,
    VideogamePlayStatus status,
  ) async {
    if (_saving.contains(item.id)) return;
    setState(() => _saving.add(item.id));
    try {
      final meta = Map<String, dynamic>.from(item.metadata ?? {});
      meta['play_status'] = status.id;
      if (status == VideogamePlayStatus.completed) {
        meta['completion_percent'] = 100;
      }
      await Supabase.instance.client
          .from('collection_items')
          .update({'metadata': meta})
          .eq('id', item.id);
      InventoryService.invalidateCache();
      CollectionRefresh.instance.bump();
      if (!mounted) return;
      if (status == VideogamePlayStatus.completed ||
          status == VideogamePlayStatus.abandoned) {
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
    final accent = CollectionCategory.videogame.color;
    return Scaffold(
      appBar: const AppAppBar(title: 'À jouer'),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _reload,
              child: _items.isEmpty
                  ? ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      children: [
                        const SizedBox(height: 80),
                        Icon(Icons.sports_esports_outlined,
                            size: 48, color: accent),
                        const SizedBox(height: 12),
                        Text(
                          'Rien en file — backlog vide ou tout est terminé.',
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
                        final status = videogamePlayStatus(item.metadata);
                        final busy = _saving.contains(item.id);
                        final playtime = videogamePlaytimeLabel(item.metadata);
                        final platforms = videogamePlatformsLabel(item.metadata);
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
                                  : Icon(Icons.sports_esports, color: accent),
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
                                status.label,
                                if (platforms.isNotEmpty) platforms,
                                if (playtime != 'Pas encore chronométré')
                                  playtime,
                              ].join(' · '),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                            trailing: busy
                                ? const SizedBox(
                                    width: 22,
                                    height: 22,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : PopupMenuButton<VideogamePlayStatus>(
                                    tooltip: 'Statut',
                                    onSelected: (s) => _setStatus(item, s),
                                    itemBuilder: (_) => [
                                      for (final s in VideogamePlayStatus.values)
                                        PopupMenuItem(
                                          value: s,
                                          child: Text(s.label),
                                        ),
                                    ],
                                  ),
                            onTap: () async {
                              await Navigator.push(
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
