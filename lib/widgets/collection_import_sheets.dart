import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';

import '../models/collection_category.dart';
import '../services/anilist_import_service.dart';
import '../services/discogs_import_service.dart';
import '../services/discogs_service.dart';
import '../services/external_import_result.dart';
import '../services/steam_import_service.dart';
import 'import_duplicate_offer.dart';

Future<void> showDiscogsImportSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (_) => _UsernameImportSheet(
      title: 'Import Discogs',
      hint: 'Pseudo Discogs',
      help:
          'Importe ta collection Discogs (dossier All, max 120 / passe). '
          'La collection doit être publique, ou être la tienne avec le compte lié à l’app.',
      actionLabel: 'Importer la collection',
      onImport: DiscogsImportService.importUsername,
      configured: DiscogsService.isConfigured,
      missingConfig:
          'Import Discogs indisponible pour le moment (service non configuré).',
      cleanupCategory: CollectionCategory.media,
    ),
  );
}

Future<void> showSteamImportSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (_) => const _SteamImportSheet(),
  );
}

Future<void> showAnilistImportSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (_) => _UsernameImportSheet(
      title: 'Import AniList (manga)',
      hint: 'Pseudo AniList',
      help:
          'Importe tes listes manga AniList (hors listes custom). '
          'Crée les séries Collectingo (max 60 / passe — relance pour la suite).',
      actionLabel: 'Importer les mangas',
      onImport: (user) async {
        final entries = await AnilistImportService.fetchUserMangaList(user);
        if (entries.isEmpty) {
          return const ExternalImportResult(
            imported: 0,
            skipped: 0,
            failed: 0,
            errors: ['Liste vide ou pseudo introuvable.'],
          );
        }
        return AnilistImportService.importEntries(entries);
      },
    ),
  );
}

typedef _UsernameImporter = Future<ExternalImportResult> Function(String username);

class _UsernameImportSheet extends StatefulWidget {
  final String title;
  final String hint;
  final String help;
  final String actionLabel;
  final _UsernameImporter onImport;
  final bool configured;
  final String? missingConfig;
  final CollectionCategory? cleanupCategory;

  const _UsernameImportSheet({
    required this.title,
    required this.hint,
    required this.help,
    required this.actionLabel,
    required this.onImport,
    this.configured = true,
    this.missingConfig,
    this.cleanupCategory,
  });

  @override
  State<_UsernameImportSheet> createState() => _UsernameImportSheetState();
}

class _UsernameImportSheetState extends State<_UsernameImportSheet> {
  final _ctrl = TextEditingController();
  bool _busy = false;
  String? _status;
  ExternalImportResult? _result;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _run() async {
    if (!widget.configured) {
      setState(() => _status = widget.missingConfig);
      return;
    }
    final user = _ctrl.text.trim();
    if (user.isEmpty) return;
    setState(() {
      _busy = true;
      _status = 'Import en cours…';
      _result = null;
    });
    try {
      final result = await widget.onImport(user);
      if (!mounted) return;
      setState(() {
        _busy = false;
        _result = result;
        _status = 'Terminé : ${result.summary}';
      });
      final cat = widget.cleanupCategory;
      if (cat != null && result.imported > 0 && mounted) {
        await maybeOfferDuplicateCleanup(
          context,
          category: cat,
          imported: result.imported,
        );
      }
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
              widget.title,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
            ),
            const SizedBox(height: 8),
            Text(
              widget.help,
              style: TextStyle(
                fontSize: 13,
                height: 1.35,
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _ctrl,
              textInputAction: TextInputAction.go,
              onSubmitted: (_) => _run(),
              decoration: InputDecoration(
                labelText: widget.hint,
                border: const OutlineInputBorder(),
                isDense: true,
              ),
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: _busy ? null : _run,
              icon: const Icon(Icons.download_rounded),
              label: Text(widget.actionLabel),
            ),
            if (_busy) ...[
              const SizedBox(height: 14),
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

class _SteamImportSheet extends StatefulWidget {
  const _SteamImportSheet();

  @override
  State<_SteamImportSheet> createState() => _SteamImportSheetState();
}

class _SteamImportSheetState extends State<_SteamImportSheet> {
  final _ctrl = TextEditingController();
  bool _busy = false;
  String? _status;
  ExternalImportResult? _result;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _fromProfile() async {
    final input = _ctrl.text.trim();
    if (input.isEmpty) return;
    setState(() {
      _busy = true;
      _status = 'Lecture bibliothèque Steam…';
      _result = null;
    });
    try {
      final games = await SteamImportService.fetchPublicLibrary(input);
      setState(() => _status = '${games.length} jeux — import…');
      final result = await SteamImportService.importGames(games);
      if (!mounted) return;
      setState(() {
        _busy = false;
        _result = result;
        _status = 'Terminé : ${result.summary}';
      });
      if (result.imported > 0 && mounted) {
        await maybeOfferDuplicateCleanup(
          context,
          category: CollectionCategory.videogame,
          imported: result.imported,
        );
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _status = 'Erreur : $e';
      });
    }
  }

  Future<void> _fromCsv() async {
    final file = await openFile(
      acceptedTypeGroups: const [
        XTypeGroup(label: 'CSV', extensions: ['csv']),
      ],
    );
    if (file == null || !mounted) return;
    setState(() {
      _busy = true;
      _status = 'Lecture CSV…';
      _result = null;
    });
    try {
      final raw = await file.readAsString();
      final games = SteamImportService.parseCsv(raw);
      if (games.isEmpty) {
        setState(() {
          _busy = false;
          _status =
              'CSV vide. Attendu : colonnes Name (ou Title) et éventuellement AppID.';
        });
        return;
      }
      final result = await SteamImportService.importGames(games);
      if (!mounted) return;
      setState(() {
        _busy = false;
        _result = result;
        _status = 'Terminé : ${result.summary}';
      });
      if (result.imported > 0 && mounted) {
        await maybeOfferDuplicateCleanup(
          context,
          category: CollectionCategory.videogame,
          imported: result.imported,
        );
      }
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
              'Import Steam',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
            ),
            const SizedBox(height: 8),
            Text(
              'Profil Steam public (Privacy → Game details = Public). '
              'Pseudo vanity ou SteamID64. Sinon CSV avec colonnes Name / AppID '
              '(max 100 / passe — relance pour la suite).',
              style: TextStyle(
                fontSize: 13,
                height: 1.35,
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _ctrl,
              decoration: const InputDecoration(
                labelText: 'Pseudo ou SteamID64',
                border: OutlineInputBorder(),
                isDense: true,
              ),
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: _busy ? null : _fromProfile,
              icon: const Icon(Icons.sports_esports),
              label: const Text('Importer le profil public'),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: _busy ? null : _fromCsv,
              icon: const Icon(Icons.upload_file_rounded),
              label: const Text('Importer un CSV'),
            ),
            if (_busy) ...[
              const SizedBox(height: 14),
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
