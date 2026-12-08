import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../models/collection_item.dart';
import '../../services/collection_refresh.dart';
import '../../services/inventory_service.dart';
import '../../utils/picked_image_bytes.dart';
import '../../utils/wishlist_market_metadata.dart';

/// Panel inline : liste / ajout / suppression des « Vu à… ».
class WishlistSightingsPanel extends StatefulWidget {
  final CollectionItem item;
  final bool readOnly;
  final ValueChanged<CollectionItem>? onItemUpdated;

  const WishlistSightingsPanel({
    super.key,
    required this.item,
    this.readOnly = false,
    this.onItemUpdated,
  });

  @override
  State<WishlistSightingsPanel> createState() => _WishlistSightingsPanelState();
}

class _WishlistSightingsPanelState extends State<WishlistSightingsPanel> {
  late CollectionItem _item;

  @override
  void initState() {
    super.initState();
    _item = widget.item;
  }

  @override
  void didUpdateWidget(covariant WishlistSightingsPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.item.id != widget.item.id ||
        oldWidget.item.metadata != widget.item.metadata) {
      _item = widget.item;
    }
  }

  Future<void> _persist(Map<String, dynamic> meta) async {
    await Supabase.instance.client.from('collection_items').update({
      'metadata': meta,
    }).eq('id', _item.id);
    InventoryService.patchRow(_item.id, (row) => row['metadata'] = meta);
    CollectionRefresh.instance.touch();
    final next = _item.copyWith(metadata: meta);
    setState(() => _item = next);
    widget.onItemUpdated?.call(next);
  }

  Future<void> addSighting() => _addSighting();

  Future<void> _addSighting() async {
    if (widget.readOnly || _item.id.isEmpty) return;
    final priceCtrl = TextEditingController();
    final placeCtrl = TextEditingController();
    final urlCtrl = TextEditingController();
    String? photoUrl;
    String condition = 'occasion';

    try {
      final saved = await showDialog<bool>(
        context: context,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setLocal) => AlertDialog(
            title: const Text('Vu à…'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    controller: priceCtrl,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    autofocus: true,
                    decoration: const InputDecoration(
                      labelText: 'Prix (€)',
                      hintText: '24.90',
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: placeCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Où ?',
                      hintText: 'Philibert, Vinted, Fnac…',
                    ),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      for (final p in const [
                        'Vinted',
                        'Philibert',
                        'Fnac',
                        'Leboncoin',
                        'Magasin',
                        'Ami',
                      ])
                        ActionChip(
                          label: Text(p, style: const TextStyle(fontSize: 12)),
                          onPressed: () => setLocal(() => placeCtrl.text = p),
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    initialValue: condition,
                    decoration: const InputDecoration(
                      labelText: 'État',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                    items: const [
                      DropdownMenuItem(value: 'neuf', child: Text('Neuf')),
                      DropdownMenuItem(
                        value: 'scelle',
                        child: Text('Scellé'),
                      ),
                      DropdownMenuItem(
                        value: 'occasion',
                        child: Text('Occasion'),
                      ),
                      DropdownMenuItem(
                        value: 'abime',
                        child: Text('Abîmé'),
                      ),
                    ],
                    onChanged: (v) {
                      if (v != null) setLocal(() => condition = v);
                    },
                  ),
                  TextField(
                    controller: urlCtrl,
                    decoration: const InputDecoration(
                      labelText: 'URL annonce (optionnel)',
                    ),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: () async {
                      try {
                        final picked = await ImagePicker().pickImage(
                          source: ImageSource.gallery,
                          maxWidth: 1600,
                        );
                        if (picked == null) return;
                        final bytes = await readPickedImageBytes(picked);
                        final userId =
                            Supabase.instance.client.auth.currentUser?.id;
                        if (userId == null) return;
                        final path =
                            '$userId/price_sightings/${_item.id}_${DateTime.now().millisecondsSinceEpoch}.jpg';
                        await Supabase.instance.client.storage
                            .from('avatars')
                            .uploadBinary(
                              path,
                              bytes,
                              fileOptions: const FileOptions(
                                contentType: 'image/jpeg',
                              ),
                            );
                        photoUrl = Supabase.instance.client.storage
                            .from('avatars')
                            .getPublicUrl(path);
                        setLocal(() {});
                      } catch (_) {}
                    },
                    icon: Icon(
                      photoUrl == null
                          ? Icons.add_photo_alternate_outlined
                          : Icons.check_circle,
                    ),
                    label: Text(
                      photoUrl == null
                          ? 'Photo / capture d\'annonce'
                          : 'Photo ajoutée',
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Annuler'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Enregistrer'),
              ),
            ],
          ),
        ),
      );

      if (saved != true || !mounted) return;
      final price = double.tryParse(
        priceCtrl.text.replaceAll(',', '.').replaceAll('EUR', '').trim(),
      );
      final place = placeCtrl.text.trim();
      final url = urlCtrl.text.trim();
      if (price == null || price <= 0 || place.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Prix et lieu sont obligatoires')),
        );
        return;
      }

      final sightings = [
        PriceSighting(
          id: '${DateTime.now().millisecondsSinceEpoch}',
          priceEur: price,
          place: place,
          url: url.isEmpty ? null : url,
          photoUrl: photoUrl,
          seenAt: DateTime.now(),
          condition: condition,
        ),
        ...priceSightingsFromMetadata(_item.metadata),
      ];
      try {
        await _persist(metadataWithPriceSightings(_item.metadata, sightings));
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Erreur : $e')),
          );
        }
      }
    } finally {
      priceCtrl.dispose();
      placeCtrl.dispose();
      urlCtrl.dispose();
    }
  }

  Future<void> _removeSighting(PriceSighting sighting) async {
    final next = priceSightingsFromMetadata(_item.metadata)
        .where((s) => s.id != sighting.id)
        .toList();
    await _persist(metadataWithPriceSightings(_item.metadata, next));
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final sightings = priceSightingsFromMetadata(_item.metadata);
    final lowest = lowestPriceSighting(sightings);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (lowest != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              '${sightings.length} noté${sightings.length > 1 ? 's' : ''}'
              ' · plus bas ${formatEuroChip(lowest.priceEur, compact: false)}'
              ' (${lowest.place})',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: scheme.primary,
              ),
            ),
          ),
        if (sightings.isEmpty)
          Text(
            'Aucune observation — ajoute un prix vu en magasin ou en ligne.',
            style: TextStyle(
              color: scheme.onSurfaceVariant,
              fontSize: 13,
            ),
          )
        else
          ...sightings.map(
            (s) => Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: ListTile(
                dense: true,
                tileColor:
                    scheme.surfaceContainerHighest.withValues(alpha: 0.45),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 2,
                ),
                leading: s.photoUrl == null
                    ? Icon(Icons.euro, color: scheme.primary)
                    : ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: Image.network(
                          s.photoUrl!,
                          width: 40,
                          height: 40,
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) =>
                              Icon(Icons.euro, color: scheme.primary),
                        ),
                      ),
                title: Text(
                  '${formatEuroChip(s.priceEur, compact: false)} · ${s.place}',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                subtitle: Text(
                  [
                    if (s.conditionLabel.isNotEmpty) s.conditionLabel,
                    if (s.url != null) s.url!,
                  ].join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (s.url != null)
                      IconButton(
                        icon: const Icon(Icons.open_in_new, size: 20),
                        onPressed: () => launchUrl(Uri.parse(s.url!)),
                      ),
                    if (!widget.readOnly)
                      IconButton(
                        icon: const Icon(Icons.delete_outline, size: 20),
                        onPressed: () => _removeSighting(s),
                      ),
                  ],
                ),
              ),
            ),
          ),
        if (!widget.readOnly) ...[
          const SizedBox(height: 4),
          FilledButton.tonalIcon(
            onPressed: _addSighting,
            icon: const Icon(Icons.add, size: 18),
            label: const Text('+ Vu à … €'),
          ),
        ],
      ],
    );
  }
}

/// Bottom sheet léger centré sur les observations (puce € wishlist).
Future<void> showWishlistSightingsSheet(
  BuildContext context, {
  required CollectionItem item,
  bool readOnly = false,
  ValueChanged<CollectionItem>? onItemUpdated,
}) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (ctx) {
      return SafeArea(
        child: Padding(
          padding: EdgeInsets.only(
            left: 20,
            right: 20,
            bottom: MediaQuery.viewInsetsOf(ctx).bottom + 20,
          ),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Vu à…',
                  style: Theme.of(ctx).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                ),
                const SizedBox(height: 4),
                Text(
                  item.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Theme.of(ctx).colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 12),
                WishlistSightingsPanel(
                  item: item,
                  readOnly: readOnly,
                  onItemUpdated: onItemUpdated,
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}
