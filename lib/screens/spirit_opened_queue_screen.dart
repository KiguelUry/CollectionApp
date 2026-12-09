import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/collection_category.dart';
import '../models/collection_item.dart';
import '../models/spirit_kind.dart';
import '../services/collection_refresh.dart';
import '../services/inventory_service.dart';
import '../widgets/app_app_bar.dart';
import 'item_detail_screen.dart';

/// File des bouteilles ouvertes — carnet rapide (notes + note /5).
class SpiritOpenedQueueScreen extends StatefulWidget {
  const SpiritOpenedQueueScreen({super.key});

  @override
  State<SpiritOpenedQueueScreen> createState() =>
      _SpiritOpenedQueueScreenState();
}

class _SpiritOpenedQueueScreenState extends State<SpiritOpenedQueueScreen> {
  List<CollectionItem> _items = [];
  bool _loading = true;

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
                i.category == CollectionCategory.spirit &&
                !i.isWishlist &&
                !i.isSold &&
                i.metadata?['opened'] == true,
          )
          .toList()
        ..sort((a, b) {
          final sa = (a.metadata?['tasting_score'] as num?)?.toInt() ?? 0;
          final sb = (b.metadata?['tasting_score'] as num?)?.toInt() ?? 0;
          if (sa != sb) return sb.compareTo(sa);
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

  Future<void> _patchMeta(
    CollectionItem item,
    Map<String, dynamic> patch,
  ) async {
    final meta = Map<String, dynamic>.from(item.metadata ?? {})..addAll(patch);
    try {
      await Supabase.instance.client
          .from('collection_items')
          .update({'metadata': meta})
          .eq('id', item.id);
      InventoryService.invalidateCache();
      CollectionRefresh.instance.bump();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Enregistrement impossible : $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final accent = CollectionCategory.spirit.color;
    return Scaffold(
      appBar: AppAppBar(
        title: 'Bouteilles ouvertes',
        backgroundColor: accent,
        foregroundColor: Colors.white,
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _items.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      'Aucune bouteille marquée ouverte.\n'
                      'Sur une fiche spiritueux, active « Bouteille ouverte » '
                      'et ajoute une note de dégustation.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.grey.shade700),
                    ),
                  ),
                )
              : RefreshIndicator(
                  onRefresh: _reload,
                  child: ListView.separated(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    itemCount: _items.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (context, i) {
                      final item = _items[i];
                      final kind = SpiritKind.fromDbValue(item.subcategory);
                      final notes =
                          item.metadata?['tasting_notes']?.toString() ?? '';
                      final score =
                          (item.metadata?['tasting_score'] as num?)?.toInt();
                      return ListTile(
                        leading: CircleAvatar(
                          backgroundColor: kind.color.withValues(alpha: 0.15),
                          child: Icon(kind.icon, color: kind.color),
                        ),
                        title: Text(item.title),
                        subtitle: Text(
                          [
                            kind.label,
                            if (score != null && score > 0) '$score/5',
                            if (notes.isNotEmpty)
                              notes.length > 60
                                  ? '${notes.substring(0, 60)}…'
                                  : notes,
                          ].join(' · '),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        trailing: PopupMenuButton<String>(
                          onSelected: (v) async {
                            if (v == 'close') {
                              await _patchMeta(item, {'opened': false});
                            } else if (v == 'score') {
                              final next = ((score ?? 0) % 5) + 1;
                              await _patchMeta(item, {'tasting_score': next});
                            }
                          },
                          itemBuilder: (_) => const [
                            PopupMenuItem(
                              value: 'score',
                              child: Text('Noter (+1 cyclique)'),
                            ),
                            PopupMenuItem(
                              value: 'close',
                              child: Text('Marquer terminée / fermée'),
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
