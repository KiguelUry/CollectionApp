import 'package:flutter/material.dart';

import '../constants/book_accent.dart';
import '../constants/rating_colors.dart';
import '../models/book_series.dart';
import '../utils/book_collection_visibility.dart';
import '../utils/book_series_normalizer.dart';
import '../utils/tile_rating_display.dart';
import 'collection_cover_image.dart';
import 'item_title_text.dart';
import 'profile_avatar.dart';

/// Tuile série livres — même langage vertical que les jeux de société.
class BookSeriesTile extends StatelessWidget {
  final BookSeries series;
  final BookSeriesStats stats;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final Color accent;
  final VoidCallback? onDelete;
  final bool isFavorite;
  final VoidCallback? onToggleFavorite;
  final VoidCallback? onOwnedTap;
  final VoidCallback? onReadTap;
  final VoidCallback? onRatingTap;
  final VoidCallback? onLocationTap;
  /// Wishlist : couverture couleur, pied réduit, puce ami éventuelle.
  final bool wishlistMode;
  final String? friendBadgeLabel;
  final String? friendAvatarUrl;
  final String? friendAccentColor;
  final VoidCallback? onFriendBadgeTap;

  const BookSeriesTile({
    super.key,
    required this.series,
    required this.stats,
    required this.onTap,
    this.onLongPress,
    this.accent = BookAccent.primary,
    this.onDelete,
    this.isFavorite = false,
    this.onToggleFavorite,
    this.onOwnedTap,
    this.onReadTap,
    this.onRatingTap,
    this.onLocationTap,
    this.wishlistMode = false,
    this.friendBadgeLabel,
    this.friendAvatarUrl,
    this.friendAccentColor,
    this.onFriendBadgeTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isOneShot = series.isStandalone;
    final subLabel = isOneShot
        ? '${series.subcategory.label} · Œuvre unique'
        : '${series.subcategory.label} · ${bookSeriesVolumeCountLabel(stats.totalSlots)}';
    final ownedColor = stats.isComplete ? Colors.green.shade700 : accent;

    return Material(
      color: scheme.surfaceContainerHighest.withValues(alpha: 0.45),
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress ?? onDelete,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(6, 6, 6, 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                flex: 5,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: Builder(
                        builder: (context) {
                          final cover = series.coverUrl != null &&
                                  series.coverUrl!.trim().isNotEmpty
                              ? CollectionCoverImage(
                                  url: series.coverUrl!,
                                  bookCover: true,
                                  boxedCover: true,
                                  compact: true,
                                  fit: BoxFit.contain,
                                )
                              : const CoverImagePlaceholder(
                                  bookCover: true,
                                );
                          // Collection : série non possédée → couverture grisée.
                          // Wishlist : couverture en couleur.
                          if (wishlistMode || stats.ownedCount > 0) return cover;
                          return ColorFiltered(
                            colorFilter: const ColorFilter.matrix(<double>[
                              0.35, 0.45, 0.05, 0, 0,
                              0.35, 0.45, 0.05, 0, 0,
                              0.35, 0.45, 0.05, 0, 0,
                              0, 0, 0, 0.55, 0,
                            ]),
                            child: cover,
                          );
                        },
                      ),
                    ),
                    if (onToggleFavorite != null)
                      Positioned(
                        top: 4,
                        left: 4,
                        child: Material(
                          color: Colors.black.withValues(alpha: 0.45),
                          borderRadius: BorderRadius.circular(8),
                          child: InkWell(
                            onTap: onToggleFavorite,
                            borderRadius: BorderRadius.circular(8),
                            child: Padding(
                              padding: const EdgeInsets.all(4),
                              child: Icon(
                                isFavorite
                                    ? Icons.favorite
                                    : Icons.favorite_border,
                                size: 15,
                                color: isFavorite
                                    ? Colors.redAccent
                                    : Colors.white,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 6),
              ItemTitleText(
                title: BookSeriesNormalizer.displaySeriesName(series.name),
                maxLines: wishlistMode ? 2 : 1,
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 12,
                  height: 1.15,
                ),
              ),
              Text(
                subLabel,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 10,
                  color: scheme.onSurfaceVariant,
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (!wishlistMode && !isOneShot && stats.totalSlots > 0) ...[
                const SizedBox(height: 4),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: stats.ownedProgress,
                    minHeight: 4,
                    backgroundColor: scheme.surfaceContainerHighest,
                    color: stats.isComplete
                        ? Colors.green.shade600
                        : const Color(0xFF26A69A),
                  ),
                ),
              ],
              const SizedBox(height: 4),
              if (wishlistMode)
                _WishlistFooter(
                  ratingLabel: _wishlistRatingLabel(),
                  friendBadgeLabel: friendBadgeLabel,
                  friendAvatarUrl: friendAvatarUrl,
                  friendAccentColor: friendAccentColor,
                  onFriendBadgeTap: onFriendBadgeTap,
                )
              else if (isOneShot)
                _MetaRow(
                  children: [
                    _MetaChip(
                      icon: Icons.menu_book_outlined,
                      label: stats.ownedCount > 0 ? 'Possédé' : 'Manquant',
                      color: stats.ownedCount > 0
                          ? Colors.green.shade700
                          : Colors.grey,
                      onTap: onOwnedTap,
                    ),
                    _MetaChip(
                      icon: Icons.visibility_outlined,
                      label: stats.readCount > 0 ? 'Lu' : 'À lire',
                      color: stats.readCount > 0
                          ? Colors.amber.shade800
                          : Colors.blueGrey,
                      onTap: onReadTap,
                    ),
                  ],
                )
              else ...[
                _MetaRow(
                  children: [
                    _MetaChip(
                      icon: Icons.menu_book_outlined,
                      label: stats.ownedLabel,
                      color: ownedColor,
                      onTap: onOwnedTap,
                    ),
                    _MetaChip(
                      icon: Icons.visibility_outlined,
                      label: stats.readLabel,
                      color: Colors.amber.shade800,
                      onTap: onReadTap,
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                Builder(
                  builder: (context) {
                    final pref =
                        SeriesRatingDisplayPref.fromMetadata(series.metadata);
                    final personal = series.userRating == null
                        ? null
                        : (series.userRating! > 5
                            ? series.userRating! / 2
                            : series.userRating!);
                    final avg = stats.volumesAverageRating;
                    final community = stats.communityRating;
                    String ratingLabel;
                    Color ratingColor;

                    ({String label, Color color})? resolve(
                      SeriesRatingDisplayPref p,
                    ) {
                      switch (p) {
                        case SeriesRatingDisplayPref.global:
                          if (personal == null) return null;
                          return (
                            label: '★ ${personal.toStringAsFixed(1)}',
                            color: const Color(0xFF38BDF8),
                          );
                        case SeriesRatingDisplayPref.average:
                          if (avg == null) return null;
                          return (
                            label: '★ ${avg.toStringAsFixed(1)} (moy.)',
                            color: const Color(0xFF38BDF8),
                          );
                        case SeriesRatingDisplayPref.community:
                          if (community == null) return null;
                          return (
                            label: '★ ${community.toStringAsFixed(1)}',
                            color: const Color(0xFFF59E0B),
                          );
                        case SeriesRatingDisplayPref.auto:
                          return null;
                      }
                    }

                    final picked = pref == SeriesRatingDisplayPref.auto
                        ? (resolve(SeriesRatingDisplayPref.global) ??
                            resolve(SeriesRatingDisplayPref.average) ??
                            resolve(SeriesRatingDisplayPref.community))
                        : (resolve(pref) ??
                            resolve(SeriesRatingDisplayPref.global) ??
                            resolve(SeriesRatingDisplayPref.average) ??
                            resolve(SeriesRatingDisplayPref.community));
                    if (picked != null) {
                      // L'icône Icons.star du chip suffit — pas de ★ dans le label.
                      ratingLabel =
                          picked.label.replaceFirst(RegExp(r'^★\s*'), '');
                      ratingColor = picked.color;
                    } else {
                      final chip = resolveTileRating(
                        personalOnFive: stats.displayRating,
                        communityOnFive: stats.communityRating,
                      );
                      ratingLabel =
                          chip.label.replaceFirst(RegExp(r'^★\s*'), '');
                      ratingColor = chip.color;
                    }
                    final status = stats.statusChip;
                    final statusColor = switch (status.hint) {
                      ColorHint.complete => const Color(0xFF10B981),
                      ColorHint.holes => const Color(0xFFF59E0B),
                      ColorHint.toRead => const Color(0xFF06B6D4),
                      ColorHint.wishlist => const Color(0xFFA78BFA),
                      ColorHint.discover => Colors.blueGrey,
                    };
                    return _MetaRow(
                      children: [
                        _MetaChip(
                          icon: Icons.star_rounded,
                          label: ratingLabel,
                          color: ratingColor,
                          onTap: onRatingTap,
                        ),
                        _MetaChip(
                          icon: Icons.flag_outlined,
                          label: status.label,
                          color: statusColor,
                          onTap: status.hint == ColorHint.toRead
                              ? (onReadTap ?? onOwnedTap)
                              : onOwnedTap,
                        ),
                      ],
                    );
                  },
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  String? _wishlistRatingLabel() {
    final personal = series.userRating;
    if (personal != null && personal >= 0) {
      final onFive = personal > 5 ? personal / 2 : personal;
      return onFive.toStringAsFixed(1);
    }
    final display = stats.displayRating;
    if (display == null || display < 0) return null;
    final onFive = display > 5 ? display / 2 : display;
    return onFive.toStringAsFixed(1);
  }
}

class _WishlistFooter extends StatelessWidget {
  final String? ratingLabel;
  final String? friendBadgeLabel;
  final String? friendAvatarUrl;
  final String? friendAccentColor;
  final VoidCallback? onFriendBadgeTap;

  const _WishlistFooter({
    required this.ratingLabel,
    required this.friendBadgeLabel,
    required this.friendAvatarUrl,
    required this.friendAccentColor,
    required this.onFriendBadgeTap,
  });

  @override
  Widget build(BuildContext context) {
    if (ratingLabel == null && friendBadgeLabel == null) {
      return const SizedBox.shrink();
    }
    return SizedBox(
      height: 20,
      child: Row(
        children: [
          if (ratingLabel != null) ...[
            const Icon(Icons.star_rounded, size: 13, color: Color(0xFF38BDF8)),
            const SizedBox(width: 2),
            Text(
              ratingLabel!,
              style: const TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w800,
                color: Color(0xFF38BDF8),
              ),
            ),
          ],
          if (ratingLabel != null && friendBadgeLabel != null)
            const SizedBox(width: 6),
          if (friendBadgeLabel != null)
            Expanded(
              child: Align(
                alignment: Alignment.centerLeft,
                child: Material(
                  color: Colors.black.withValues(alpha: 0.28),
                  borderRadius: BorderRadius.circular(10),
                  child: InkWell(
                    onTap: onFriendBadgeTap,
                    borderRadius: BorderRadius.circular(10),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(3, 2, 6, 2),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          ProfileAvatar(
                            avatarUrl: friendAvatarUrl,
                            accentColorHex: friendAccentColor,
                            fallbackInitial: friendBadgeLabel!.isEmpty
                                ? '?'
                                : friendBadgeLabel!.substring(0, 1),
                            radius: 7,
                          ),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              friendBadgeLabel!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _MetaRow extends StatelessWidget {
  final List<Widget> children;

  const _MetaRow({required this.children});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 20,
      child: Row(
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) const SizedBox(width: 4),
            Expanded(child: children[i]),
          ],
        ],
      ),
    );
  }
}

class _MetaChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback? onTap;

  const _MetaChip({
    required this.icon,
    required this.label,
    required this.color,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final child = Container(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        children: [
          Icon(icon, size: 12, color: color),
          const SizedBox(width: 2),
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w700,
                color: color,
                height: 1.1,
              ),
            ),
          ),
        ],
      ),
    );
    if (onTap == null) return child;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(5),
        child: child,
      ),
    );
  }
}
