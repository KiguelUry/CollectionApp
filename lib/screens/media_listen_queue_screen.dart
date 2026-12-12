import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/collection_category.dart';
import '../models/collection_item.dart';
import '../models/media_listen_status.dart';
import '../services/collection_refresh.dart';
import '../services/inventory_service.dart';
import '../utils/media_catalog_clean.dart';
import '../utils/media_listen.dart';
import '../widgets/app_app_bar.dart';
import '../widgets/collection_cover_image.dart';
import 'item_detail_screen.dart';

/// File « À écouter » pour vinyles / CD / K7.
class MediaListenQueueScreen extends StatefulWidget {
  const MediaListenQueueScreen({super.key});

  @override
  State<MediaListenQueueScreen> createState() => _MediaListenQueueScreenState();
}

class _MediaListenQueueScreenState extends State<MediaListenQueueScreen> {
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
                i.category == CollectionCategory.media &&
                !i.isWishlist &&
                !i.isSold &&
                mediaListenStatusOf(i.metadata) != MediaListenStatus.heard,
          )
          .toList()
        ..sort((a, b) {
          final sa = mediaListenStatusOf(a.metadata).index;
          final sb = mediaListenStatusOf(b.metadata).index;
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

  Future<void> _setStatus(CollectionItem item, MediaListenStatus status) async {
    if (_saving.contains(item.id)) return;
    setState(() => _saving.add(item.id));
    try {
      final meta = mediaListenSetStatus(item.metadata, status);
      await Supabase.instance.client
          .from('collection_items')
          .update({'metadata': meta})
          .eq('id', item.id);
      InventoryService.invalidateCache();
      CollectionRefresh.instance.bump();
      if (!mounted) return;
      if (status == MediaListenStatus.heard) {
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
    final accent = Colors.teal.shade700;
    return Scaffold(
      appBar: const AppAppBar(title: 'À écouter', showBackButton: true),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _reload,
              child: _items.isEmpty
                  ? ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      children: [
                        const SizedBox(height: 80),
                        Icon(Icons.headphones_rounded, size: 48, color: accent),
                        const SizedBox(height: 12),
                        Text(
                          'Rien en attente — marque des albums « À écouter » '
                          'depuis la fiche.',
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
                        final status = mediaListenStatusOf(item.metadata);
                        final artist = cleanDiscogsArtistName(
                          item.metadata?['artist']?.toString() ?? '',
                        );
                        final busy = _saving.contains(item.id);
                        return ListTile(
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                            side: BorderSide(color: scheme.outlineVariant),
                          ),
                          leading: SizedBox(
                            width: 52,
                            height: 52,
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(8),
                              child: item.imageUrl != null
                                  ? CollectionCoverImage(
                                      url: item.imageUrl!,
                                      fit: BoxFit.cover,
                                    )
                                  : Icon(Icons.album, color: accent),
                            ),
                          ),
                          title: Text(item.title, maxLines: 1),
                          subtitle: Text(
                            [
                              if (artist.isNotEmpty) artist,
                              status.label,
                            ].join(' · '),
                            maxLines: 1,
                          ),
                          trailing: busy
                              ? const SizedBox(
                                  width: 24,
                                  height: 24,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : PopupMenuButton<MediaListenStatus>(
                                  onSelected: (s) => _setStatus(item, s),
                                  itemBuilder: (_) => [
                                    for (final s in MediaListenStatus.values)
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
                        );
                      },
                    ),
            ),
    );
  }
}
