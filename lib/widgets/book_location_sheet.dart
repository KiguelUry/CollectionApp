import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../constants/book_accent.dart';
import '../models/collection_item.dart';
import '../services/collection_refresh.dart';
import '../services/inventory_service.dart';
import '../utils/holder_label_utils.dart';
import '../utils/whereabouts_persistence.dart';

/// Feuille de rangement dédiée aux livres (pièce / bibliothèque / lieu).
Future<void> showBookLocationSheet(
  BuildContext context, {
  required List<CollectionItem> ownedVolumes,
  String? seriesName,
}) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (ctx) => _BookLocationSheet(
      ownedVolumes: ownedVolumes,
      seriesName: seriesName,
    ),
  );
}

class _BookLocationSheet extends StatefulWidget {
  final List<CollectionItem> ownedVolumes;
  final String? seriesName;

  const _BookLocationSheet({
    required this.ownedVolumes,
    this.seriesName,
  });

  @override
  State<_BookLocationSheet> createState() => _BookLocationSheetState();
}

class _BookLocationSheetState extends State<_BookLocationSheet> {
  late final TextEditingController _place;
  bool _applyAll = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final first = widget.ownedVolumes.isEmpty
        ? null
        : widget.ownedVolumes.first.locationLabel?.trim();
    _place = TextEditingController(text: first ?? '');
  }

  @override
  void dispose() {
    _place.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() => _saving = true);
    final raw = _place.text.trim();
    final label = raw.isEmpty
        ? ''
        : formatManualHolderLabel(raw, kind: ManualHolderKind.place);
    final targets = _applyAll || widget.ownedVolumes.length == 1
        ? widget.ownedVolumes
        : widget.ownedVolumes.take(1).toList();
    try {
      for (final item in targets) {
        if (item.id.startsWith('local-')) continue;
        final next = item.copyWith(
          metadata: {
            ...?item.metadata,
            if (label.isEmpty) 'holder_label': null else 'holder_label': label,
          },
        );
        final fields = buildWhereaboutsDbFields(next);
        final meta = Map<String, dynamic>.from(
          fields['metadata'] as Map? ?? next.metadata ?? {},
        );
        if (label.isEmpty) meta.remove('holder_label');
        await Supabase.instance.client.from('collection_items').update({
          'location_user_id': fields['location_user_id'],
          'metadata': meta,
        }).eq('id', item.id);
        InventoryService.patchRow(item.id, (row) {
          row['location_user_id'] = fields['location_user_id'];
          row['metadata'] = meta;
        });
      }
      CollectionRefresh.instance.touch();
      if (!mounted) return;
      Navigator.pop(context);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Impossible d’enregistrer le lieu.')),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final title = widget.seriesName?.trim();
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          8,
          20,
          16 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Où est rangé ce livre ?',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
            ),
            if (title != null && title.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ],
            const SizedBox(height: 14),
            TextField(
              controller: _place,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Pièce, bibliothèque ou lieu',
                hintText: 'Ex. Bibliothèque du salon',
                prefixIcon: Icon(Icons.menu_book_outlined),
              ),
            ),
            if (widget.ownedVolumes.length > 1) ...[
              const SizedBox(height: 8),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Appliquer à tous les tomes possédés'),
                value: _applyAll,
                activeThumbColor: BookAccent.primary,
                onChanged: (v) => setState(() => _applyAll = v),
              ),
            ],
            const SizedBox(height: 12),
            FilledButton(
              onPressed: _saving ? null : _save,
              style: FilledButton.styleFrom(
                backgroundColor: BookAccent.primary,
              ),
              child: Text(_saving ? 'Enregistrement…' : 'Enregistrer le lieu'),
            ),
          ],
        ),
      ),
    );
  }
}
