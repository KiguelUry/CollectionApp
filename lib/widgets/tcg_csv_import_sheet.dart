import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';

import '../models/card_subcategory.dart';
import '../models/collection_category.dart';
import '../models/pokemon_card_lang.dart';
import '../services/card_catalog_service.dart';
import '../services/external_import_result.dart';
import '../services/tcg_csv_import_service.dart';
import 'import_duplicate_offer.dart';

Future<void> showTcgCsvImportSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (_) => const _TcgCsvImportSheet(),
  );
}

class _TcgCsvImportSheet extends StatefulWidget {
  const _TcgCsvImportSheet();

  @override
  State<_TcgCsvImportSheet> createState() => _TcgCsvImportSheetState();
}

class _TcgCsvImportSheetState extends State<_TcgCsvImportSheet> {
  CardSubcategory _sub = CardSubcategory.pokemon;
  String _pokemonLang = PokemonCardLang.fr;
  bool _busy = false;
  String? _status;
  ExternalImportResult? _result;

  List<CardSubcategory> get _catalogSubs => CardSubcategory.values
      .where((s) => s.supportsCatalogSearch)
      .toList();

  Future<void> _pickAndImport() async {
    final file = await openFile(
      acceptedTypeGroups: const [
        XTypeGroup(label: 'CSV', extensions: ['csv']),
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
      final rows = TcgCsvImportService.parseCsv(raw);
      if (rows.isEmpty) {
        setState(() {
          _busy = false;
          _status =
              'CSV vide ou sans colonne Name/Card Name.\n'
              'Attendu : Name, Set Name (opt.), Card Number (opt.), Quantity (opt.).';
        });
        return;
      }
      setState(
        () => _status =
            '${rows.length} ligne(s) — matching ${CardCatalogService.catalogLabel(_sub)}…',
      );
      final result = await TcgCsvImportService.importRows(
        rows,
        subcategory: _sub,
        pokemonLang: _pokemonLang,
      );
      if (!mounted) return;
      setState(() {
        _busy = false;
        _result = result;
        _status = 'Terminé : ${result.summary}';
      });
      if (result.imported > 0 && mounted) {
        await maybeOfferDuplicateCleanup(
          context,
          category: CollectionCategory.card,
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
        padding: EdgeInsets.only(
          left: 20,
          right: 20,
          bottom: MediaQuery.viewInsetsOf(context).bottom + 20,
        ),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Import CSV TCG',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
              ),
              const SizedBox(height: 6),
              Text(
                'Dragon Shield, TCGPlayer ou export générique.\n'
                'Max ${TcgCsvImportService.batchLimit} / passe — relance pour la suite. '
                'Les cartes déjà en collection sont ignorées.',
                style: TextStyle(
                  fontSize: 13,
                  color: scheme.onSurfaceVariant,
                  height: 1.35,
                ),
              ),
              const SizedBox(height: 14),
              DropdownButtonFormField<CardSubcategory>(
                initialValue: _sub,
                decoration: const InputDecoration(
                  labelText: 'Univers',
                  border: OutlineInputBorder(),
                ),
                items: [
                  for (final s in _catalogSubs)
                    DropdownMenuItem(value: s, child: Text(s.label)),
                ],
                onChanged: _busy
                    ? null
                    : (v) {
                        if (v != null) setState(() => _sub = v);
                      },
              ),
              if (_sub == CardSubcategory.pokemon) ...[
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: _pokemonLang,
                  decoration: const InputDecoration(
                    labelText: 'Langue catalogue',
                    border: OutlineInputBorder(),
                  ),
                  items: const [
                    DropdownMenuItem(value: PokemonCardLang.fr, child: Text('FR')),
                    DropdownMenuItem(value: PokemonCardLang.en, child: Text('EN')),
                    DropdownMenuItem(value: PokemonCardLang.ja, child: Text('JA')),
                  ],
                  onChanged: _busy
                      ? null
                      : (v) {
                          if (v != null) setState(() => _pokemonLang = v);
                        },
                ),
              ],
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: _busy ? null : _pickAndImport,
                icon: _busy
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.upload_file_rounded),
                label: Text(_busy ? 'Import…' : 'Choisir un CSV'),
              ),
              if (_status != null) ...[
                const SizedBox(height: 12),
                Text(_status!, style: const TextStyle(fontSize: 13)),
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
      ),
    );
  }
}
