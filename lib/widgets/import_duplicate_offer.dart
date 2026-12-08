import 'package:flutter/material.dart';

import '../models/collection_category.dart';
import '../screens/import_duplicates_screen.dart';
import '../services/import_duplicate_service.dart';

/// Après un import réussi : propose d’ouvrir le nettoyeur de doublons.
Future<void> maybeOfferDuplicateCleanup(
  BuildContext context, {
  required CollectionCategory category,
  required int imported,
}) async {
  if (!context.mounted || imported <= 0) return;
  if (!ImportDuplicateService.importCategories.contains(category)) return;

  final choice = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Vérifier les doublons ?'),
      content: Text(
        '$imported ajouté${imported > 1 ? 's' : ''}. '
        'Les imports créent parfois deux fiches pour le même titre '
        '(matching catalogue). Tu peux fusionner les quasi-doublons maintenant.',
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
