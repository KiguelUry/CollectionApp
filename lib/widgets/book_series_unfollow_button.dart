import 'package:flutter/material.dart';

/// Bouton secondaire visible quand une série suivie n'a aucun tome possédé.
class BookSeriesUnfollowButton extends StatelessWidget {
  final VoidCallback? onPressed;

  const BookSeriesUnfollowButton({super.key, this.onPressed});

  static const label = 'Retirer de la wishlist';

  @override
  Widget build(BuildContext context) {
    return OutlinedButton.icon(
      onPressed: onPressed,
      icon: const Icon(Icons.bookmark_remove_outlined, size: 18),
      label: const Text(label),
      style: OutlinedButton.styleFrom(
        visualDensity: VisualDensity.compact,
        foregroundColor: Theme.of(context).colorScheme.onSurfaceVariant,
      ),
    );
  }
}

Future<bool> confirmRemoveSeriesFromWishlist(
  BuildContext context, {
  required String seriesName,
}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Retirer de la wishlist ?'),
      content: Text(
        '« $seriesName » n\'a aucun tome possédé. '
        'Elle sera retirée de Suivies · à découvrir.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('Annuler'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, true),
          child: const Text(BookSeriesUnfollowButton.label),
        ),
      ],
    ),
  );
  return ok == true;
}
