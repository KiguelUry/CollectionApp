import 'package:flutter/material.dart';

import '../utils/book_series_resync.dart';

/// Bouton recherche : Ajouter / ✓ Ajouté / Mettre à jour (+N tome).
class BookSeriesSearchUpdateButton extends StatelessWidget {
  final BookSeriesSearchUpdateAction action;
  final bool busy;
  final VoidCallback? onAdd;
  final VoidCallback? onUpdate;

  const BookSeriesSearchUpdateButton({
    super.key,
    required this.action,
    this.busy = false,
    this.onAdd,
    this.onUpdate,
  });

  @override
  Widget build(BuildContext context) {
    final canUpdate = action.canUpdate;
    return FilledButton(
      key: const ValueKey('book_series_search_action'),
      onPressed: busy
          ? null
          : (canUpdate
              ? onUpdate
              : (action.alreadyTracked ? null : onAdd)),
      child: busy
          ? const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : Text(action.buttonLabel),
    );
  }
}
