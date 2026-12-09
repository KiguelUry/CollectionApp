import 'package:flutter/material.dart';

import '../services/owned_catalog_index.dart';

/// Pastille « Je l'ai » / « Wishlist » à côté d’un titre catalogue.
class CatalogPresenceBadge extends StatelessWidget {
  final CatalogPresence presence;
  final bool compact;

  const CatalogPresenceBadge({
    super.key,
    required this.presence,
    this.compact = true,
  });

  @override
  Widget build(BuildContext context) {
    if (presence == CatalogPresence.none) return const SizedBox.shrink();
    final owned = presence == CatalogPresence.owned;
    final color = owned ? Colors.teal.shade700 : Colors.amber.shade800;
    final label = owned ? 'Je l\'ai' : 'Wishlist';
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 6 : 8,
        vertical: compact ? 2 : 3,
      ),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: Colors.white,
          fontSize: compact ? 10 : 11,
          fontWeight: FontWeight.w700,
          height: 1.1,
        ),
      ),
    );
  }
}
