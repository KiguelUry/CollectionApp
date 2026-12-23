import 'package:flutter/material.dart';

import '../../models/collection_item.dart';
import '../collection_cover_image.dart';
import 'vinyl_hook_frame.dart';

/// Choix d'un vinyle de la collection (dialogue sur PC, feuille sur mobile).
Future<CollectionItem?> showVinylWallPicker(
  BuildContext context, {
  required List<CollectionItem> vinyls,
  required Set<String> hungIds,
}) {
  final size = MediaQuery.sizeOf(context);
  if (size.width >= 700) {
    return showDialog<CollectionItem>(
      context: context,
      builder: (_) => Dialog(
        clipBehavior: Clip.antiAlias,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760, maxHeight: 640),
          child: _VinylWallPicker(
            vinyls: vinyls,
            hungIds: hungIds,
            autofocus: true,
          ),
        ),
      ),
    );
  }
  return showModalBottomSheet<CollectionItem>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    builder: (ctx) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
      child: FractionallySizedBox(
        heightFactor: 0.85,
        child: _VinylWallPicker(vinyls: vinyls, hungIds: hungIds),
      ),
    ),
  );
}

/// Recherche insensible à la casse et aux accents français.
String foldVinylSearch(String raw) {
  var s = raw.toLowerCase();
  const groups = {
    'a': 'àâäáã',
    'c': 'ç',
    'e': 'éèêë',
    'i': 'îïí',
    'n': 'ñ',
    'o': 'ôöóõ',
    'u': 'ùûüú',
  };
  for (final e in groups.entries) {
    s = s.replaceAll(RegExp('[${e.value}]'), e.key);
  }
  return s.trim();
}

class _VinylWallPicker extends StatefulWidget {
  const _VinylWallPicker({
    required this.vinyls,
    required this.hungIds,
    this.autofocus = false,
  });

  final List<CollectionItem> vinyls;
  final Set<String> hungIds;
  final bool autofocus;

  @override
  State<_VinylWallPicker> createState() => _VinylWallPickerState();
}

class _VinylWallPickerState extends State<_VinylWallPicker> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final words = foldVinylSearch(_query).split(RegExp(r'\s+'));
    final results = widget.vinyls.where((i) {
      final hay = foldVinylSearch('${vinylArtist(i)} ${i.title}');
      return words.every(hay.contains);
    }).toList();

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Quel vinyle accrocher ?',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                ),
              ),
              IconButton(
                tooltip: 'Fermer',
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.close_rounded),
              ),
            ],
          ),
          const SizedBox(height: 8),
          TextField(
            autofocus: widget.autofocus,
            onChanged: (v) => setState(() => _query = v),
            decoration: const InputDecoration(
              hintText: 'Artiste ou album…',
              prefixIcon: Icon(Icons.search_rounded),
              isDense: true,
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 10),
          Expanded(
            child: results.isEmpty
                ? Center(
                    child: Text(
                      widget.vinyls.isEmpty
                          ? 'Aucun vinyle dans votre collection.'
                          : 'Aucun vinyle ne correspond.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: scheme.onSurfaceVariant),
                    ),
                  )
                : GridView.builder(
                    gridDelegate:
                        const SliverGridDelegateWithMaxCrossAxisExtent(
                      maxCrossAxisExtent: 140,
                      childAspectRatio: 0.72,
                      crossAxisSpacing: 10,
                      mainAxisSpacing: 10,
                    ),
                    itemCount: results.length,
                    itemBuilder: (context, i) => _PickerTile(
                      item: results[i],
                      hung: widget.hungIds.contains(results[i].id),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

class _PickerTile extends StatelessWidget {
  const _PickerTile({required this.item, required this.hung});

  final CollectionItem item;
  final bool hung;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final url = item.imageUrl?.trim() ?? '';
    final artist = vinylArtist(item);
    final noCover = ColoredBox(
      color: scheme.surfaceContainerHighest,
      child: Icon(Icons.album, color: scheme.onSurfaceVariant, size: 36),
    );

    return InkWell(
      key: ValueKey('vinyl-pick-${item.id}'),
      borderRadius: BorderRadius.circular(10),
      mouseCursor:
          hung ? SystemMouseCursors.basic : SystemMouseCursors.click,
      onTap: hung ? null : () => Navigator.pop(context, item),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AspectRatio(
            aspectRatio: 1,
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (url.isEmpty)
                  noCover
                else
                  CollectionCoverImage(
                    url: url,
                    compact: true,
                    placeholder: noCover,
                  ),
                if (hung)
                  const ColoredBox(
                    color: Color(0x99000000),
                    child: Center(
                      child: Text(
                        'Déjà au mur',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 4),
          Text(
            item.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
          ),
          if (artist.isNotEmpty)
            Text(
              artist,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 10, color: scheme.onSurfaceVariant),
            ),
        ],
      ),
    );
  }
}
