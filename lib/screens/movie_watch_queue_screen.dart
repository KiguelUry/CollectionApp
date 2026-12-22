import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/collection_category.dart';
import '../models/collection_item.dart';
import '../models/movie_watch_status.dart';
import '../services/collection_refresh.dart';
import '../services/inventory_service.dart';
import '../theme/paloma_surface.dart';
import '../utils/supabase_ready.dart';
import '../widgets/app_app_bar.dart';
import '../widgets/centered_scroll_page.dart';
import '../widgets/collection_cover_image.dart';
import 'item_detail_screen.dart';

/// File « À voir / À revoir » pour films physiques.
class MovieWatchQueueScreen extends StatefulWidget {
  const MovieWatchQueueScreen({super.key});

  @override
  State<MovieWatchQueueScreen> createState() => _MovieWatchQueueScreenState();
}

class _MovieWatchQueueScreenState extends State<MovieWatchQueueScreen> {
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
    if (!supabaseClientReady) {
      if (mounted) setState(() => _loading = false);
      return;
    }
    try {
      final all = await InventoryService().fetchOwnedItems();
      final queue = all
          .where(
            (i) =>
                i.category == CollectionCategory.movie &&
                !i.isWishlist &&
                !i.isSold &&
                MovieWatchStatus.fromDbValue(
                      i.metadata?['watch_status']?.toString(),
                    ) !=
                    MovieWatchStatus.watched,
          )
          .toList()
        ..sort((a, b) {
          final sa = MovieWatchStatus.fromDbValue(
            a.metadata?['watch_status']?.toString(),
          ).index;
          final sb = MovieWatchStatus.fromDbValue(
            b.metadata?['watch_status']?.toString(),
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

  Future<void> _setStatus(CollectionItem item, MovieWatchStatus status) async {
    if (_saving.contains(item.id)) return;
    setState(() => _saving.add(item.id));
    try {
      final meta = Map<String, dynamic>.from(item.metadata ?? {});
      meta['watch_status'] = status.dbValue;
      await Supabase.instance.client
          .from('collection_items')
          .update({'metadata': meta})
          .eq('id', item.id);
      InventoryService.invalidateCache();
      CollectionRefresh.instance.bump();
      if (!mounted) return;
      if (status == MovieWatchStatus.watched) {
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
    final accent = CollectionCategory.movie.color;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      backgroundColor: dark ? PalomaSurface.scaffold : null,
      appBar: const AppAppBar(title: 'À voir'),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _reload,
              child: _items.isEmpty
                  ? CenteredScrollPage(
                      children: [
                        const SizedBox(height: 80),
                        Icon(Icons.movie_outlined, size: 48, color: accent),
                        const SizedBox(height: 12),
                        Text(
                          'Rien en attente — tout est vu, ou ajoute un film.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: scheme.onSurfaceVariant),
                        ),
                      ],
                    )
                  : CenteredScrollPage(
                      padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
                      children: [
                        for (final item in _items)
                          _queueCard(item: item, accent: accent, dark: dark),
                      ],
                    ),
            ),
    );
  }

  Widget _queueCard({
    required CollectionItem item,
    required Color accent,
    required bool dark,
  }) {
    final status = MovieWatchStatus.fromDbValue(
      item.metadata?['watch_status']?.toString(),
    );
    final busy = _saving.contains(item.id);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Container(
        decoration: PalomaSurface.card(
          color: dark ? PalomaSurface.fill : Theme.of(context).cardColor,
        ),
        child: ListTile(
          leading: SizedBox(
            width: 44,
            height: 64,
            child: item.imageUrl != null
                ? CollectionCoverImage(
                    url: item.imageUrl!,
                    fit: BoxFit.cover,
                  )
                : Icon(Icons.movie_outlined, color: accent),
          ),
          title: Text(
            item.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          subtitle: Text(status.label),
          trailing: busy
              ? const SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : PopupMenuButton<MovieWatchStatus>(
                  onSelected: (s) => _setStatus(item, s),
                  itemBuilder: (_) => [
                    for (final s in MovieWatchStatus.values)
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
      ),
    );
  }
}
