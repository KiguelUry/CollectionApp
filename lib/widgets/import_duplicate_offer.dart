import 'package:flutter/material.dart';

import '../models/collection_category.dart';
import '../screens/import_duplicates_screen.dart';
import '../services/import_duplicate_service.dart';

/// Après un import réussi : propose d’ouvrir le nettoyeur **s’il y a** des candidats.
Future<void> maybeOfferDuplicateCleanup(
  BuildContext context, {
  required CollectionCategory category,
  required int imported,
}) async {
  if (!context.mounted || imported <= 0) return;
  if (!ImportDuplicateService.importCategories.contains(category)) return;

  final candidates = await ImportDuplicateService.findCandidates(
    category: category,
  );
  final pending =
      candidates.where((g) => !ImportDuplicateService.isIgnored(g)).toList();
  if (!context.mounted || pending.isEmpty) return;

  final choice = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Vérifier les doublons ?'),
      content: Text(
        '$imported ajouté${imported > 1 ? 's' : ''}. '
        '${pending.length} groupe${pending.length > 1 ? 's' : ''} suspect'
        '${pending.length > 1 ? 's' : ''} (même id catalogue ou titre proche). '
        'Tu peux fusionner maintenant.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('Plus tard'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, true),
          child: const Text('Vérifier'),
        ),
      ],
    ),
  );
  if (!context.mounted || choice != true) return;
  await showImportDuplicatesScreen(context, category: category);
}
