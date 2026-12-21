import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/category_metadata.dart';
import '../models/collection_item.dart';
import '../models/discogs_grade.dart';
import '../services/collection_refresh.dart';
import '../services/inventory_service.dart';

Future<void> showMediaDiscColorSheet(
  BuildContext context, {
  required CollectionItem item,
  bool readOnly = false,
}) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (ctx) => _MediaFieldSheet(
      title: 'Couleur du disque',
      initial: item.metadata?['disc_color']?.toString() ?? '',
      hint: 'ex. Noir, Rouge translucent, Splatter…',
      readOnly: readOnly,
      onSave: (value) => _patchMeta(item, {'disc_color': value}),
    ),
  );
}

Future<void> showMediaPressingSheet(
  BuildContext context, {
  required CollectionItem item,
  bool readOnly = false,
}) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (ctx) {
      var pressing = PressingType.fromDbValue(
        item.metadata?['pressing']?.toString(),
      );
      var limited = item.metadata?['limited_edition'] == true;
      return StatefulBuilder(
        builder: (context, setLocal) {
          return Padding(
            padding: EdgeInsets.fromLTRB(
              16,
              8,
              16,
              16 + MediaQuery.paddingOf(context).bottom,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Pressage & édition',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<PressingType>(
                  initialValue: pressing,
                  decoration: const InputDecoration(labelText: 'Pressage'),
                  items: [
                    for (final p in PressingType.values)
                      DropdownMenuItem(value: p, child: Text(p.longLabel)),
                  ],
                  onChanged: readOnly
                      ? null
                      : (v) => setLocal(() => pressing = v ?? pressing),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Édition limitée'),
                  value: limited,
                  onChanged: readOnly
                      ? null
                      : (v) => setLocal(() => limited = v),
                ),
                if (!readOnly)
                  FilledButton(
                    onPressed: () async {
                      await _patchMeta(item, {
                        'pressing': pressing.dbValue,
                        'limited_edition': limited,
                      });
                      if (context.mounted) Navigator.pop(context);
                    },
                    child: const Text('Enregistrer'),
                  ),
              ],
            ),
          );
        },
      );
    },
  );
}

/// État sillon (média) + pochette — grades Discogs.
Future<void> showMediaConditionSheet(
  BuildContext context, {
  required CollectionItem item,
  bool readOnly = false,
}) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (ctx) {
      var media = DiscogsGrade.fromDbValue(
        item.metadata?['media_condition']?.toString(),
      );
      var sleeve = DiscogsGrade.fromDbValue(
        item.metadata?['sleeve_condition']?.toString(),
      );
      return StatefulBuilder(
        builder: (context, setLocal) {
          return Padding(
            padding: EdgeInsets.fromLTRB(
              16,
              8,
              16,
              16 + MediaQuery.paddingOf(context).bottom,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'État du pressage',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Grades Discogs — sillon (média) et pochette.',
                  style: TextStyle(
                    fontSize: 12,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<DiscogsGrade>(
                  initialValue: media,
                  decoration: const InputDecoration(labelText: 'Média / sillon'),
                  items: [
                    for (final g in DiscogsGrade.values)
                      DropdownMenuItem(value: g, child: Text(g.label)),
                  ],
                  onChanged: readOnly
                      ? null
                      : (v) => setLocal(() => media = v ?? media),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<DiscogsGrade>(
                  initialValue: sleeve,
                  decoration: const InputDecoration(labelText: 'Pochette'),
                  items: [
                    for (final g in DiscogsGrade.values)
                      DropdownMenuItem(value: g, child: Text(g.label)),
                  ],
                  onChanged: readOnly
                      ? null
                      : (v) => setLocal(() => sleeve = v ?? sleeve),
                ),
                if (!readOnly) ...[
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: () async {
                      await _patchMeta(item, {
                        'media_condition': media.dbValue,
                        'sleeve_condition': sleeve.dbValue,
                      });
                      if (context.mounted) Navigator.pop(context);
                    },
                    child: const Text('Enregistrer'),
                  ),
                ],
              ],
            ),
          );
        },
      );
    },
  );
}

Future<void> _patchMeta(
  CollectionItem item,
  Map<String, dynamic> patch,
) async {
  final row = await Supabase.instance.client
      .from('collection_items')
      .select('metadata')
      .eq('id', item.id)
      .maybeSingle();
  var meta = Map<String, dynamic>.from(item.metadata ?? {});
  if (row?['metadata'] is Map) {
    meta = Map<String, dynamic>.from(row!['metadata'] as Map);
  }
  for (final e in patch.entries) {
    final v = e.value;
    if (v is String && v.trim().isEmpty) {
      meta.remove(e.key);
    } else {
      meta[e.key] = v;
    }
  }
  await Supabase.instance.client
      .from('collection_items')
      .update({'metadata': meta}).eq('id', item.id);
  InventoryService.patchRow(item.id, (r) => r['metadata'] = meta);
  CollectionRefresh.instance.touch();
}

class _MediaFieldSheet extends StatefulWidget {
  final String title;
  final String initial;
  final String hint;
  final bool readOnly;
  final Future<void> Function(String value) onSave;

  const _MediaFieldSheet({
    required this.title,
    required this.initial,
    required this.hint,
    required this.readOnly,
    required this.onSave,
  });

  @override
  State<_MediaFieldSheet> createState() => _MediaFieldSheetState();
}

class _MediaFieldSheetState extends State<_MediaFieldSheet> {
  late final TextEditingController _controller =
      TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        8,
        16,
        16 + MediaQuery.paddingOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            widget.title,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _controller,
            readOnly: widget.readOnly,
            decoration: InputDecoration(hintText: widget.hint),
          ),
          if (!widget.readOnly) ...[
            const SizedBox(height: 12),
            FilledButton(
              onPressed: () async {
                await widget.onSave(_controller.text.trim());
                if (context.mounted) Navigator.pop(context);
              },
              child: const Text('Enregistrer'),
            ),
          ],
        ],
      ),
    );
  }
}
