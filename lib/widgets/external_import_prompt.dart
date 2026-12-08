import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/collection_category.dart';
import 'collection_import_sheets.dart';
import 'letterboxd_import_sheet.dart';

/// Invitation discrète à l’import externe (1ère ouverture catégorie vide).
class ExternalImportPrompt {
  static String _key(CollectionCategory category) =>
      'external_import_prompt_v1_${category.dbValue}';

  /// Évite les doubles dialogs si `_onItemRows` fire cache + réseau.
  static final Set<String> _inflight = {};

  static Future<bool> wasShown(CollectionCategory category) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_key(category)) == true;
  }

  static Future<void> markShown(CollectionCategory category) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_key(category), true);
  }

  static Future<void> maybeShow(
    BuildContext context, {
    required CollectionCategory category,
    required bool collectionIsEmpty,
  }) async {
    if (!context.mounted || !collectionIsEmpty) return;

    final config = switch (category) {
      CollectionCategory.movie => (
          title: 'Importer Letterboxd ?',
          body:
              'Tu as déjà une liste Letterboxd ? Importe le ZIP d’export '
              '(desktop). Les films déjà présents ne seront pas doublés.',
          cta: 'Oui, importer',
          open: showLetterboxdImportSheet,
        ),
      CollectionCategory.media => (
          title: 'Importer Discogs ?',
          body:
              'Collection Discogs publique ? Importe-la via ton pseudo. '
              'Les albums déjà présents sont ignorés.',
          cta: 'Oui, importer',
          open: showDiscogsImportSheet,
        ),
      CollectionCategory.videogame => (
          title: 'Importer Steam ?',
          body:
              'Bibliothèque Steam publique (ou CSV) : importe tes jeux PC. '
              'Les titres déjà présents sont ignorés.',
          cta: 'Oui, importer',
          open: showSteamImportSheet,
        ),
      CollectionCategory.book => (
          title: 'Importer AniList (mangas) ?',
          body:
              'Listes manga AniList ? Importe via ton pseudo. '
              'Les séries déjà présentes sont ignorées.',
          cta: 'Oui, importer',
          open: showAnilistImportSheet,
        ),
      _ => null,
    };
    if (config == null) return;

    final gate = category.dbValue;
    if (_inflight.contains(gate)) return;
    _inflight.add(gate);

    try {
      if (await wasShown(category)) return;
      // Persister avant le dialog : « Plus tard » ne doit plus jamais revenir,
      // même si un 2ᵉ chargement arrive pendant l’affichage.
      await markShown(category);
      if (!context.mounted) return;

      final choice = await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(config.title),
          content: Text(config.body),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, 'later'),
              child: const Text('Plus tard'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, 'import'),
              child: Text(config.cta),
            ),
          ],
        ),
      );

      if (!context.mounted || choice != 'import') return;
      await config.open(context);
    } finally {
      _inflight.remove(gate);
    }
  }
}
