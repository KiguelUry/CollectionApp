import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/category_metadata.dart';
import '../models/collection_category.dart';
import '../models/collection_item.dart';
import '../services/collection_refresh.dart';
import '../services/profile_service.dart';
import '../services/tmdb_service.dart';
import '../utils/catalog_hit_metadata.dart';
import '../widgets/add_item_options_dialog.dart';

/// Ajout rapide d'un film depuis découverte / recherche TMDB.
Future<bool> quickAddMovieFromHit(
  BuildContext context,
  Map<String, String> hit, {
  MoviePhysicalFormat? preferredFormat,
}) async {
  var meta = metadataFromCatalogHit(hit, CollectionCategory.movie);
  var format =
      preferredFormat ??
      MoviePhysicalFormat.fromDbValue(hit['physical_format']);

  final tmdbId = hit['tmdb_id']?.trim();
  if (tmdbId != null &&
      tmdbId.isNotEmpty &&
      (meta['director'] == null || meta['director'].toString().isEmpty)) {
    final director = await TmdbService.fetchDirector(tmdbId);
    if (director != null && director.isNotEmpty) {
      meta = {...meta, 'director': director};
    }
  }
  if (!context.mounted) return false;

  final picked = await showModalBottomSheet<MoviePhysicalFormat>(
    context: context,
    showDragHandle: true,
    builder: (ctx) {
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Support physique',
                style: Theme.of(
                  ctx,
                ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final f in MoviePhysicalFormat.values)
                    ChoiceChip(
                      label: Text(f.label),
                      selected: f == format,
                      onSelected: (_) => Navigator.pop(ctx, f),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              TextButton(
                onPressed: () => Navigator.pop(ctx, format),
                child: const Text('Continuer'),
              ),
            ],
          ),
        ),
      );
    },
  );
  if (!context.mounted) return false;
  if (picked != null) format = picked;
  meta = {...meta, 'physical_format': format.dbValue};

  var added = false;
  await showDialog(
    context: context,
    builder: (dialogContext) => AddItemOptionsDialog(
      itemTitle: hit['title'] ?? 'Film',
      itemImageUrl: hit['image_url']?.isNotEmpty == true
          ? hit['image_url']
          : null,
      onConfirm: (options) async {
        final client = Supabase.instance.client;
        final userId = client.auth.currentUser!.id;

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
          category: CollectionCategory.movie,
          metadata: meta.isEmpty ? null : meta,
          imageUrl: hit['image_url']?.isNotEmpty == true
              ? hit['image_url']
              : null,
          isWishlist: options.isWishlist,
          quantity: options.quantity,
          locationId: options.locationId,
          groupId: options.groupId,
        );

        try {
          await client
              .from('collection_items')
              .insert(
                item.toInsertJson(
                  isWishlist: options.isWishlist,
                  locationUserId: options.isWishlist
                      ? null
                      : (options.locationUserId ?? userId),
                  addedBy: userId,
                ),
              );
          added = true;
          CollectionRefresh.instance.bump(category: 'movie');
          if (dialogContext.mounted) Navigator.pop(dialogContext);
        } catch (e) {
          if (context.mounted) {
            ScaffoldMessenger.of(
              context,
            ).showSnackBar(SnackBar(content: Text('Échec ajout: $e')));
          }
        }
      },
    ),
  );
  return added;
}
