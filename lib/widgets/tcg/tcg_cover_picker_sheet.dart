import 'package:flutter/material.dart';

import '../../models/card_subcategory.dart';
import '../../models/collection_item.dart';
import '../bgg_network_image.dart';

/// Choix de la carte de couverture.
///
/// Renvoie l'id choisi, `''` pour le mode automatique, `null` si annulé.
Future<String?> showTcgCoverPicker(
  BuildContext context, {
  required CardSubcategory subcategory,
  required List<CollectionItem> items,
  String? pinnedId,
}) {
  final seen = <String>{};
  final cards = [
    for (final item in items)
      if (item.cardSubcategory == subcategory &&
          !item.isSold &&
          (item.imageUrl?.trim().isNotEmpty ?? false) &&
          seen.add(item.imageUrl!.trim()))
        item,
  ];
  return showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    constraints: const BoxConstraints(maxWidth: 720),
    builder: (ctx) => SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(ctx).height * 0.75,
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Couverture ${subcategory.label}',
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 16,
                ),
              ),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                child: ChoiceChip(
                  key: const ValueKey('cover_pin_auto'),
                  label: const Text('Automatique'),
                  selected: pinnedId == null,
                  mouseCursor: SystemMouseCursors.click,
                  onSelected: (_) => Navigator.pop(ctx, ''),
                ),
              ),
              const SizedBox(height: 10),
              if (cards.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 16),
                  child: Text('Aucune carte illustrée dans ce classeur.'),
                )
              else
                Flexible(
                  child: GridView.builder(
                    shrinkWrap: true,
                    gridDelegate:
                        const SliverGridDelegateWithMaxCrossAxisExtent(
                      maxCrossAxisExtent: 110,
                      mainAxisSpacing: 8,
                      crossAxisSpacing: 8,
                      childAspectRatio: 63 / 88,
                    ),
                    itemCount: cards.length,
                    itemBuilder: (context, i) {
                      final item = cards[i];
                      final selected = item.id == pinnedId;
                      return Tooltip(
                        message: item.title,
                        child: InkWell(
                          key: ValueKey('cover_pin_${item.id}'),
                          mouseCursor: SystemMouseCursors.click,
                          onTap: () => Navigator.pop(ctx, item.id),
                          child: DecoratedBox(
                            position: DecorationPosition.foreground,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(6),
                              border: selected
                                  ? Border.all(color: Colors.amber, width: 3)
                                  : null,
                            ),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(6),
                              child: BggNetworkImage(
                                url: item.imageUrl!,
                                fit: BoxFit.cover,
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
            ],
          ),
        ),
      ),
    ),
  );
}
