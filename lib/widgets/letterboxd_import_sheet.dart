import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/letterboxd_import_service.dart';

Future<void> showLetterboxdImportSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (ctx) => const _LetterboxdImportSheet(),
  );
}

class _LetterboxdImportSheet extends StatefulWidget {
  const _LetterboxdImportSheet();

  @override
  State<_LetterboxdImportSheet> createState() => _LetterboxdImportSheetState();
}

class _LetterboxdImportSheetState extends State<_LetterboxdImportSheet> {
  bool _busy = false;
  String? _status;
  LetterboxdImportResult? _result;

  Future<void> _openExportPage() async {
    final uri = Uri.parse('https://letterboxd.com/settings/data/');
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  Future<void> _pickAndImport({required bool wishlist}) async {
    final file = await openFile(
      acceptedTypeGroups: [
        const XTypeGroup(
          label: 'CSV Letterboxd',
          extensions: ['csv'],
        ),
      ],
    );
    if (file == null || !mounted) return;
    setState(() {
      _busy = true;
      _status = 'Lecture de ${file.name}…';
      _result = null;
    });
    try {
      final raw = await file.readAsString();
      final rows = LetterboxdImportService.parseCsv(
        raw,
        asWishlist: wishlist,
      );
      if (rows.isEmpty) {
        setState(() {
          _busy = false;
          _status =
              'Aucune ligne valide. Utilise diary.csv, watched.csv ou watchlist.csv '
              '(extraits du ZIP d’export).';
        });
        return;
      }
      setState(() => _status = '${rows.length} films — import TMDB…');
      final result = await LetterboxdImportService.importRows(rows);
      if (!mounted) return;
      setState(() {
        _busy = false;
        _result = result;
        _status = 'Terminé : ${result.summary}.';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _status = 'Erreur : $e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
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
              'Import Letterboxd',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
            ),
            const SizedBox(height: 8),
            Text(
              'L’export n’existe pas dans l’app Letterboxd : ouvre letterboxd.com '
              'sur un ordinateur (navigateur desktop), Settings → Data → '
              'Export your data. Dézippe le fichier, puis choisis diary.csv / '
              'watched.csv (collection) ou watchlist.csv (wishlist). '
              'Matching via TMDB (max 80 films / passe — relance pour la suite).',
              style: TextStyle(
                fontSize: 13,
                height: 1.35,
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: _busy ? null : _openExportPage,
                icon: const Icon(Icons.open_in_new_rounded, size: 18),
                label: const Text('Ouvrir la page d’export Letterboxd'),
              ),
            ),
            const SizedBox(height: 8),
            FilledButton.icon(
              onPressed: _busy ? null : () => _pickAndImport(wishlist: false),
              icon: const Icon(Icons.movie_filter_rounded),
              label: const Text('Importer watched / diary (collection)'),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: _busy ? null : () => _pickAndImport(wishlist: true),
              icon: const Icon(Icons.favorite_outline_rounded),
              label: const Text('Importer watchlist (wishlist)'),
            ),
            if (_busy) ...[
              const SizedBox(height: 16),
              const LinearProgressIndicator(),
            ],
            if (_status != null) ...[
              const SizedBox(height: 12),
              Text(_status!, style: const TextStyle(fontWeight: FontWeight.w600)),
            ],
            if (_result != null && _result!.errors.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                _result!.errors.join('\n'),
                style: TextStyle(fontSize: 12, color: scheme.error),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
