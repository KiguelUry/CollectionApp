import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../utils/picked_image_bytes.dart';
import '../../utils/wishlist_market_metadata.dart';

/// Dialog ajout / édition d’une observation « Vu à… ».
Future<PriceSighting?> showPriceSightingEditor(
  BuildContext context, {
  required String itemId,
  PriceSighting? initial,
}) async {
  final priceCtrl = TextEditingController(
    text: initial == null
        ? ''
        : (initial.priceEur == initial.priceEur.roundToDouble()
            ? '${initial.priceEur.round()}'
            : initial.priceEur.toStringAsFixed(2)),
  );
  final placeCtrl = TextEditingController(text: initial?.place ?? '');
  final urlCtrl = TextEditingController(text: initial?.url ?? '');
  String? photoUrl = initial?.photoUrl;
  var condition = initial?.condition ?? 'occasion';
  if (condition.isEmpty) condition = 'occasion';

  try {
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text(initial == null ? 'Vu à…' : 'Modifier l’observation'),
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
                    DropdownMenuItem(value: 'scelle', child: Text('Scellé')),
                    DropdownMenuItem(
                      value: 'occasion',
                      child: Text('Occasion'),
                    ),
                    DropdownMenuItem(value: 'abime', child: Text('Abîmé')),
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
                          '$userId/price_sightings/${itemId}_${DateTime.now().millisecondsSinceEpoch}.jpg';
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

    if (saved != true) return null;
    final price = double.tryParse(
      priceCtrl.text.replaceAll(',', '.').replaceAll('EUR', '').trim(),
    );
    final place = placeCtrl.text.trim();
    final url = urlCtrl.text.trim();
    if (price == null || price <= 0 || place.isEmpty) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Prix et lieu sont obligatoires')),
        );
      }
      return null;
    }

    return PriceSighting(
      id: initial?.id ?? '${DateTime.now().millisecondsSinceEpoch}',
      priceEur: price,
      place: place,
      url: url.isEmpty ? null : url,
      photoUrl: photoUrl,
      seenAt: initial?.seenAt ?? DateTime.now(),
      condition: condition,
    );
  } finally {
    priceCtrl.dispose();
    placeCtrl.dispose();
    urlCtrl.dispose();
  }
}
