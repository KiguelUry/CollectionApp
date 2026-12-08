import 'package:flutter/material.dart';

import '../models/collection_category.dart';
import '../services/collection_export_service.dart';
import '../utils/network_feedback.dart';

Future<void> showCollectionCsvExportSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (_) => const _CollectionCsvExportSheet(),
  );
}

class _CollectionCsvExportSheet extends StatefulWidget {
  const _CollectionCsvExportSheet();

  @override
  State<_CollectionCsvExportSheet> createState() =>
      _CollectionCsvExportSheetState();
}

class _CollectionCsvExportSheetState extends State<_CollectionCsvExportSheet> {
  final _export = CollectionExportService();
  bool _busy = false;
  CollectionCategory? _category;

  Future<void> _run() async {
    setState(() => _busy = true);
    try {
      final result = await _export.shareCsv(category: _category);
      if (!mounted) return;
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(result.message),
          duration: const Duration(seconds: 5),
        ),
      );
    } catch (e) {
      if (mounted) showNetworkErrorSnackBar(context, e, prefix: 'Export CSV');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final cats = CollectionCategory.defaultActive.toList()
      ..sort((a, b) => a.label.compareTo(b.label));
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          0,
          20,
          MediaQuery.viewInsetsOf(context).bottom + 24,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Exporter en CSV',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
            ),
            const SizedBox(height: 8),
            Text(
              'Backup / assurance / tableur. Inclut les ids catalogue '
              '(BGG, TMDB, Steam, Discogs…) pour retrouver tes objets.',
              style: TextStyle(
                fontSize: 13,
                height: 1.35,
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 14),
            DropdownButtonFormField<CollectionCategory?>(
              initialValue: _category,
              decoration: const InputDecoration(
                labelText: 'Périmètre',
                border: OutlineInputBorder(),
                isDense: true,
              ),
              items: [
                const DropdownMenuItem<CollectionCategory?>(
                  value: null,
                  child: Text('Toute la collection'),
                ),
                for (final c in cats)
                  DropdownMenuItem(
                    value: c,
                    child: Text(c.label),
                  ),
              ],
              onChanged: _busy
                  ? null
                  : (v) => setState(() => _category = v),
            ),
            const SizedBox(height: 14),
            FilledButton.icon(
              onPressed: _busy ? null : _run,
              icon: _busy
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.download_rounded),
              label: Text(
                _category == null
                    ? 'Exporter tout (CSV)'
                    : 'Exporter ${_category!.label} (CSV)',
              ),
            ),
          ],
        ),
      ),
    );
  }
}
