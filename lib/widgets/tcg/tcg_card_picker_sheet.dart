import 'package:flutter/material.dart';

import '../../models/card_subcategory.dart';
import '../../models/collection_item.dart';
import '../../utils/tcg_hub_home.dart';
import '../bgg_network_image.dart';

/// Choix de plusieurs cartes, dans l'ordre (couverture, vitrine).
///
/// Renvoie les ids choisis, une liste vide pour le mode automatique,
/// `null` si la feuille est fermée sans valider.
Future<List<String>?> showTcgCardPicker(
  BuildContext context, {
  required String title,
  required String hint,
  required Iterable<CollectionItem> items,
  required int max,
  List<String> initialIds = const [],
}) {
  return showModalBottomSheet<List<String>>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    constraints: const BoxConstraints(maxWidth: 920),
    builder: (_) => _Picker(
      title: title,
      hint: hint,
      cards: _pickableCards(items, initialIds),
      max: max,
      initialIds: initialIds,
    ),
  );
}

/// Une tuile par visuel ; la copie déjà choisie reste celle affichée.
List<CollectionItem> _pickableCards(
  Iterable<CollectionItem> items,
  List<String> initialIds,
) {
  final byImage = <String, CollectionItem>{};
  for (final item in items) {
    final url = item.imageUrl?.trim() ?? '';
    if (url.isEmpty || item.isSold) continue;
    if (!byImage.containsKey(url) || initialIds.contains(item.id)) {
      byImage[url] = item;
    }
  }
  return byImage.values.toList();
}

class _Picker extends StatefulWidget {
  final String title;
  final String hint;
  final List<CollectionItem> cards;
  final int max;
  final List<String> initialIds;

  const _Picker({
    required this.title,
    required this.hint,
    required this.cards,
    required this.max,
    required this.initialIds,
  });

  @override
  State<_Picker> createState() => _PickerState();
}

class _PickerState extends State<_Picker> {
  late final List<String> _selected = [
    for (final id in widget.initialIds)
      if (widget.cards.any((c) => c.id == id)) id,
  ];
  String _query = '';
  CardSubcategory? _universe;
  bool _full = false;

  void _toggle(String id) {
    setState(() {
      _full = false;
      if (_selected.remove(id)) return;
      if (_selected.length >= widget.max) {
        _full = true;
        return;
      }
      _selected.add(id);
    });
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final universes = [
      for (final sub in CardSubcategory.hubOrder)
        if (widget.cards.any((c) => c.cardSubcategory == sub)) sub,
    ];
    final visible = [
      for (final card in widget.cards)
        if ((_universe == null || card.cardSubcategory == _universe) &&
            tcgCardMatches(card, _query))
          card,
    ];

    return SafeArea(
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.8,
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            16,
            0,
            16,
            12 + MediaQuery.viewInsetsOf(context).bottom,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                widget.title,
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 18,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                _full
                    ? '${widget.max} cartes maximum : retires-en une d’abord.'
                    : widget.hint,
                style: TextStyle(
                  color: _full ? scheme.error : scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                key: const ValueKey('picker_search'),
                decoration: const InputDecoration(
                  isDense: true,
                  prefixIcon: Icon(Icons.search, size: 20),
                  hintText: 'Filtrer par nom, set ou numéro…',
                ),
                onChanged: (v) => setState(() => _query = v),
              ),
              if (universes.length > 1) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final sub in [null, ...universes])
                      ChoiceChip(
                        label: Text(sub?.label ?? 'Tout'),
                        selected: _universe == sub,
                        visualDensity: VisualDensity.compact,
                        mouseCursor: SystemMouseCursors.click,
                        onSelected: (_) => setState(() => _universe = sub),
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 10),
              Expanded(
                child: visible.isEmpty
                    ? const Center(child: Text('Aucune carte illustrée ici.'))
                    : GridView.builder(
                        gridDelegate:
                            const SliverGridDelegateWithMaxCrossAxisExtent(
                          maxCrossAxisExtent: 130,
                          mainAxisSpacing: 8,
                          crossAxisSpacing: 8,
                          childAspectRatio: 63 / 88,
                        ),
                        itemCount: visible.length,
                        itemBuilder: (context, i) => _tile(visible[i]),
                      ),
              ),
              const SizedBox(height: 10),
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 8,
                children: [
                  TextButton.icon(
                    key: const ValueKey('picker_auto'),
                    style: const ButtonStyle(
                      mouseCursor: WidgetStatePropertyAll(
                        SystemMouseCursors.click,
                      ),
                    ),
                    onPressed: () => Navigator.pop(context, <String>[]),
                    icon: const Icon(Icons.auto_awesome, size: 18),
                    label: const Text('Choix automatique'),
                  ),
                  FilledButton(
                    key: const ValueKey('picker_save'),
                    style: const ButtonStyle(
                      mouseCursor: WidgetStatePropertyAll(
                        SystemMouseCursors.click,
                      ),
                    ),
                    onPressed: () =>
                        Navigator.pop(context, List<String>.of(_selected)),
                    child: Text(
                      'Enregistrer (${_selected.length}/${widget.max})',
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _tile(CollectionItem item) {
    final rank = _selected.indexOf(item.id);
    return Tooltip(
      message: item.title,
      child: InkWell(
        key: ValueKey('picker_card_${item.id}'),
        mouseCursor: SystemMouseCursors.click,
        onTap: () => _toggle(item.id),
        child: Stack(
          fit: StackFit.expand,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: BggNetworkImage(url: item.imageUrl!, fit: BoxFit.cover),
            ),
            if (rank >= 0) ...[
              IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: Colors.amber, width: 3),
                  ),
                ),
              ),
              Positioned(
                right: 4,
                top: 4,
                child: CircleAvatar(
                  radius: 12,
                  backgroundColor: Colors.amber,
                  child: Text(
                    '${rank + 1}',
                    style: const TextStyle(
                      color: Colors.black,
                      fontWeight: FontWeight.w900,
                      fontSize: 12,
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
