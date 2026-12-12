import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/category_metadata.dart';
import '../models/collection_category.dart';
import '../models/collection_item.dart';
import '../services/collection_refresh.dart';
import '../services/media_catalog_service.dart';
import '../services/profile_service.dart';
import '../widgets/add_item_options_dialog.dart';

/// Ajout rapide d'un album depuis Découvrir / recherche, sans quitter l'écran.
Future<bool> quickAddMediaFromHit(
  BuildContext context,
  Map<String, String> hit, {
  MediaFormat format = MediaFormat.vinyl,
}) async {
  final resolved = MediaCatalogService.resolvedFormat(hit, format);
  final meta = MediaCatalogService.metadataFromLookup(hit, resolved);
  if (!context.mounted) return false;

  var added = false;
  await showDialog(
    context: context,
    builder: (dialogContext) => AddItemOptionsDialog(
      itemTitle: hit['title'] ?? 'Album',
      itemImageUrl:
          hit['image_url']?.isNotEmpty == true ? hit['image_url'] : null,
      onConfirm: (options) async {
        final client = Supabase.instance.client;
        final userId = client.auth.currentUser?.id;
        if (userId == null) return;

        try {
          await ProfileService().ensureCurrentUserProfile();
        } on PostgrestException catch (e) {
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  ProfileService.isMissingProfileFk(e)
                      ? ProfileService.missingProfileUserMessage()
                      : '$e',
                ),
              ),
            );
          }
          return;
        }

        final item = CollectionItem(
          id: '',
          title: (hit['title'] ?? '').trim(),
          category: CollectionCategory.media,
          metadata: meta.isEmpty ? null : meta,
          imageUrl:
              hit['image_url']?.isNotEmpty == true ? hit['image_url'] : null,
          isWishlist: options.isWishlist,
          quantity: options.quantity,
          locationId: options.locationId,
          groupId: options.groupId,
        );

        try {
          await client.from('collection_items').insert(
                item.toInsertJson(
                  isWishlist: options.isWishlist,
                  locationUserId: options.isWishlist
                      ? null
                      : (options.locationUserId ?? userId),
                  addedBy: userId,
                ),
              );
          added = true;
          CollectionRefresh.instance.touch();
          if (dialogContext.mounted) Navigator.pop(dialogContext);
        } catch (e) {
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('Échec ajout: $e')),
            );
          }
        }
      },
    ),
  );
  return added;
}
