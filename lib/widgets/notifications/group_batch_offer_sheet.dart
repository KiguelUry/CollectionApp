import 'package:flutter/material.dart';

import '../../models/app_notification.dart';

class GroupBatchOfferItem {
  const GroupBatchOfferItem({
    required this.sourceId,
    required this.title,
    this.imageUrl,
  });

  final String sourceId;
  final String title;
  final String? imageUrl;

  static List<GroupBatchOfferItem> fromNotification(AppNotification n) {
    final raw = n.payload['items'];
    if (raw is! List) return const [];
    final out = <GroupBatchOfferItem>[];
    for (final e in raw) {
      if (e is! Map) continue;
      final m = Map<String, dynamic>.from(e);
      final id = (m['source_item_id'] ?? m['id'])?.toString() ?? '';
      if (id.isEmpty) continue;
      out.add(
        GroupBatchOfferItem(
          sourceId: id,
          title: m['title']?.toString() ?? 'Sans titre',
          imageUrl: m['image_url']?.toString(),
        ),
      );
    }
    return out;
  }
}

/// Bottom sheet : cases pré-cochées + Tout garder / Garder la sélection.
Future<List<String>?> showGroupBatchOfferSheet({
  required BuildContext context,
  required AppNotification notification,
}) {
  final items = GroupBatchOfferItem.fromNotification(notification);
  if (items.isEmpty) return Future.value(const <String>[]);

  return showModalBottomSheet<List<String>>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => _GroupBatchOfferSheet(items: items),
  );
}

class _GroupBatchOfferSheet extends StatefulWidget {
  const _GroupBatchOfferSheet({required this.items});

  final List<GroupBatchOfferItem> items;

  @override
  State<_GroupBatchOfferSheet> createState() => _GroupBatchOfferSheetState();
}

class _GroupBatchOfferSheetState extends State<_GroupBatchOfferSheet> {
  late final Set<String> _selected = {
    for (final i in widget.items) i.sourceId,
  };

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Garder chez moi',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
          ),
          const SizedBox(height: 4),
          Text(
            'Choisis les objets à ajouter dans ta collection perso.',
            style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
          ),
          const SizedBox(height: 12),
          ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(context).height * 0.45,
            ),
            child: ListView.separated(
              shrinkWrap: true,
              itemCount: widget.items.length,
              separatorBuilder: (_, _) => const Divider(height: 1),
              itemBuilder: (_, i) {
                final item = widget.items[i];
                final checked = _selected.contains(item.sourceId);
                return CheckboxListTile(
                  key: ValueKey('batch_offer_${item.sourceId}'),
                  value: checked,
                  onChanged: (v) {
                    setState(() {
                      if (v == true) {
                        _selected.add(item.sourceId);
                      } else {
                        _selected.remove(item.sourceId);
                      }
                    });
                  },
                  secondary: item.imageUrl != null &&
                          item.imageUrl!.startsWith('http')
                      ? ClipRRect(
                          borderRadius: BorderRadius.circular(6),
                          child: Image.network(
                            item.imageUrl!,
                            width: 40,
                            height: 40,
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) =>
                                const Icon(Icons.casino_rounded),
                          ),
                        )
                      : const Icon(Icons.casino_rounded),
                  title: Text(item.title, maxLines: 2, overflow: TextOverflow.ellipsis),
                );
              },
            ),
          ),
          const SizedBox(height: 12),
          FilledButton(
            key: const ValueKey('batch_offer_keep_all'),
            onPressed: () => Navigator.pop(
              context,
              [for (final i in widget.items) i.sourceId],
            ),
            child: const Text('Tout garder chez moi'),
          ),
          const SizedBox(height: 8),
          FilledButton.tonal(
            key: const ValueKey('batch_offer_keep_selected'),
            onPressed: _selected.isEmpty
                ? null
                : () => Navigator.pop(context, _selected.toList()),
            child: Text('Garder la sélection (${_selected.length})'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Annuler'),
          ),
        ],
      ),
    );
  }
}
