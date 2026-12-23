import 'package:flutter/material.dart';
import '../models/category_metadata.dart';
import '../models/collection_category.dart';
import '../models/collection_group.dart';
import '../models/card_physical_lang.dart';
import '../models/collection_item.dart';
import '../models/discogs_grade.dart';
import '../models/media_format_ui.dart';
import '../utils/display_text.dart';
import '../screens/item_detail_screen.dart';
import '../services/boardgame_expansion_service.dart';
import '../utils/boardgame_display.dart';
import '../utils/boardgame_collection_visibility.dart';
import '../utils/boardgame_expansions.dart';
import '../utils/friend_item_overlap.dart';
import '../utils/lego_build_progress.dart';
import '../utils/collection_grid_layout.dart';
import '../utils/media_catalog_clean.dart';
import '../models/movie_watch_status.dart';
import '../models/paint_status.dart';
import '../models/sneaker_wear.dart';
import '../models/videogame_platform.dart';
import '../utils/videogame_metadata.dart';
import '../utils/holder_label_utils.dart';
import '../utils/item_copy_units.dart';
import '../utils/item_group_count.dart';
import '../utils/tile_rating_display.dart';
import '../utils/wishlist_market_metadata.dart';
import '../utils/tcg_card_display.dart';
import 'boardgame_tile_inventory_sheets.dart';
import 'boardgame_tile_sheets.dart';
import 'bgg_network_image.dart';
import 'favorite_heart_button.dart';
import 'item_title_text.dart';
import 'media_tile_meta_sheets.dart';
import 'wishlist/wishlist_budget_sheet.dart';
import 'wishlist/wishlist_tile_meta_icons.dart';
import '../utils/app_page_route.dart';

/// Tuile grille pour un objet de collection (grisée si vendu).
class CollectionItemTile extends StatelessWidget {
  final CollectionItem item;
  final CollectionCategory category;
  final int totalQuantity;
  /// Exemplaires réellement possédés en collection (wishlist incluse).
  final int? ownedQuantity;
  final bool showDuplicateBadge;
  final bool showGroupBadge;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final VoidCallback? onSecondaryTap;
  final FriendOverlapKind? overlapKind;
  final bool coverFirst;
  final Map<String, String>? groupNamesById;
  /// Groupes pour le changement rapide de localisation (jeux de société).
  final List<CollectionGroup>? boardgameQuickEditGroups;
  /// Nombre d'objets par groupe (tri activité décroissante).
  final Map<String, int> groupActivityCounts;
  /// Groupe affiché (ex. écran détail groupe) — force le badge ≥ 1.
  final String? contextGroupId;
  /// Si défini, un tap sur l’icône « Ext » d’une extension remonte au jeu de base dans la grille.
  final Future<void> Function(CollectionItem base)? onExpansionBaseFocus;
  /// Grille / liste : couverture légère (URL + cache mémoire).
  final bool compactCover;
  /// Affiche le cœur favori (ex. face à la poubelle).
  final bool showFavoriteHeart;
  final bool favoriteReadOnly;
  /// Vue collection d'un ami : prêt anonymisé, badges overlap adaptés.
  final bool friendView;
  /// Tap sur le badge format (Vinyle / CD / K7).
  final VoidCallback? onMediaFormatTap;
  /// Puce « ami qui l’a » (wishlist JV / Films). `null` = rien à afficher.
  final String? friendOwnerBadge;
  final VoidCallback? onFriendOwnerBadgeTap;

  const CollectionItemTile({
    super.key,
    required this.item,
    required this.category,
    this.totalQuantity = 1,
    this.ownedQuantity,
    this.showDuplicateBadge = false,
    this.showGroupBadge = true,
    this.onTap,
    this.onLongPress,
    this.onSecondaryTap,
    this.overlapKind,
    this.coverFirst = false,
    this.groupNamesById,
    this.boardgameQuickEditGroups,
    this.groupActivityCounts = const {},
    this.contextGroupId,
    this.compactCover = false,
    this.onExpansionBaseFocus,
    this.showFavoriteHeart = true,
    this.favoriteReadOnly = false,
    this.friendView = false,
    this.onMediaFormatTap,
    this.friendOwnerBadge,
    this.onFriendOwnerBadgeTap,
  });

  bool get _isGrayed =>
      item.isSold || (!item.isWishlist && item.quantity <= 0);

  bool get _isCard => category == CollectionCategory.card;

  bool get _isBoardgame => category == CollectionCategory.boardgame;

  bool get _isMedia => category == CollectionCategory.media;

  int get _ownedQty =>
      ownedQuantity ?? (item.isWishlist ? 0 : totalQuantity);

  MediaFormat get _mediaFormat => MediaFormat.fromDbValue(
        item.metadata?['format']?.toString(),
      );

  String? get _mediaArtist {
    final cleaned = cleanDiscogsArtistName(
      item.metadata?['artist']?.toString() ?? '',
    );
    return cleaned.isEmpty ? null : cleaned;
  }

  static const _metaRowHeight = 20.0;

  bool get _hasMetaIcons {
    if (_isBoardgame) return true;
    final qty = showDuplicateBadge && _ownedQty > 1;
    final group = showGroupBadge &&
        groupMembershipCount(item, contextGroupId: contextGroupId) > 0 &&
        !item.isSold;
    final expansions = _isBoardgame && ownedExpansionCount(item) > 0;
    final rating = _isBoardgame && _bggRatingLabel != null;
    final location = _isBoardgame && _locationChipLabel != null;
    return qty || group || expansions || rating || location;
  }

  @override
  Widget build(BuildContext context) {
    if (_isCard) {
      return _buildCardTile(context);
    }

    if (_isBoardgame || _isMedia) {
      final image = _isMedia
          ? AspectRatio(aspectRatio: 1, child: _buildImageStack(context))
          : _buildBoardgameImageStack(context);
      final footer = !coverFirst
          ? (_isMedia
              ? Padding(
                  padding: const EdgeInsets.only(top: 5),
                  child: _buildMediaFooter(context),
                )
              : _buildBoardgameFooter(context))
          : null;

      if (onTap == null && onLongPress == null) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            image,
            ?footer,
          ],
        );
      }

      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: onTap,
            onLongPress: onLongPress,
            child: image,
          ),
          ?footer,
        ],
      );
    }

    final child = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(child: _buildImageStack(context)),
        if (!coverFirst)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ItemTitleText(
                        title: item.title,
                        maxLines: 2,
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 11,
                          color: _isGrayed ? Colors.grey : null,
                        ),
                      ),
                      if (_subtitleLine != null)
                        Text(
                          _subtitleLine!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: Colors.grey.shade600,
                            fontSize: 10,
                          ),
                        ),
                      if (_whereLine != null)
                        Text(
                          _whereLine!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: Colors.grey.shade700,
                            fontSize: 9,
                          ),
                        ),
                      if (item.isWishlist)
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: WishlistTileMetaIcons(
                            item: item,
                            readOnly: boardgameQuickEditGroups == null,
                          ),
                        )
                      else if (_metaIconsRow(context) != null)
                        _metaIconsRow(context)!,
                      if (item.isWishlist &&
                          friendOwnerBadge != null &&
                          friendOwnerBadge!.trim().isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 3),
                          child: _friendOwnerChip(),
                        ),
                    ],
                  ),
          )
        else
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: ItemTitleText(
              title: item.title,
              maxLines: 2,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontWeight: FontWeight.w600,
                fontSize: 10,
                color: _isGrayed ? Colors.grey : null,
              ),
            ),
          ),
      ],
    );

    if (onTap == null && onLongPress == null) return child;

    return InkWell(
      onTap: onTap,
      onLongPress: onLongPress,
      child: child,
    );
  }

  Widget _buildBoardgameFooter(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 5),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            cleanDisplayText(item.title),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 11,
              height: 1.15,
              color: _isGrayed ? Colors.grey : null,
            ),
          ),
          if (_boardgameStatsLine != null)
            Text(
              _boardgameStatsLine!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: Colors.grey.shade600,
                fontSize: 10,
                height: 1.15,
              ),
            ),
          const SizedBox(height: 2),
          if (item.isWishlist)
            SizedBox(
              width: double.infinity,
              child: WishlistTileMetaIcons(
                item: item,
                readOnly: boardgameQuickEditGroups == null,
              ),
            )
          else
            _buildBoardgameMetaChips(context),
        ],
      ),
    );
  }

  Widget _buildBoardgameImageStack(BuildContext context) {
    return AspectRatio(
      aspectRatio: 1,
      child: _buildImageStack(context),
    );
  }

  Widget _buildImageStack(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        if (_isBoardgame)
          Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(coverFirst ? 16 : 12),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(
                    alpha: coverFirst ? 0.14 : 0.08,
                  ),
                  blurRadius: coverFirst ? 12 : 6,
                  offset: Offset(0, coverFirst ? 5 : 3),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(coverFirst ? 16 : 12),
              child: _buildImage(),
            ),
          )
        else
          Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(coverFirst ? 16 : 12),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(
                    alpha: coverFirst ? 0.14 : 0.08,
                  ),
                  blurRadius: coverFirst ? 12 : 6,
                  offset: Offset(0, coverFirst ? 5 : 3),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(coverFirst ? 16 : 12),
              child: _buildImage(),
            ),
          ),
        if (showFavoriteHeart)
          Positioned(
            top: 4,
            left: 4,
            child: FavoriteHeartButton(
              item: item,
              readOnly: favoriteReadOnly,
              size: 15,
            ),
          ),
        ?_overlapBadge,
        if (item.isOnLoan && !item.isSold)
          Positioned(
            top: showFavoriteHeart ? 34 : 4,
            left: 4,
            right: 4,
            child: Align(
              alignment: Alignment.centerLeft,
              child: _badge(_loanBadgeLabel, Colors.blue.shade700),
            ),
          ),
        if (item.isForSale && !item.isSold)
          Positioned(
            top: showFavoriteHeart ? 34 : 4,
            left: item.isOnLoan
                ? 52
                : (showFavoriteHeart ? 4 : 4),
            child: _badge('Vente', Colors.orange.shade800),
          ),
        if (item.isSold)
          Positioned(
            bottom: 4,
            left: 4,
            right: 4,
            child: _badge('Vendu', Colors.grey.shade700),
          ),
        if (category == CollectionCategory.lego &&
            !item.isWishlist &&
            !item.isSold)
          Positioned(
            bottom: 4,
            left: 4,
            child: _legoBuildBadge(),
          ),
        if (category == CollectionCategory.miniature &&
            !item.isWishlist &&
            !item.isSold)
          Positioned(
            bottom: 4,
            left: 4,
            child: _miniaturePaintBadge(),
          ),
        if (category == CollectionCategory.sneaker &&
            !item.isWishlist &&
            !item.isSold)
          Positioned(
            bottom: 4,
            left: 4,
            child: _sneakerWearBadge(),
          ),
        if (category == CollectionCategory.spirit &&
            !item.isWishlist &&
            !item.isSold &&
            item.metadata?['opened'] == true)
          Positioned(
            bottom: 4,
            left: 4,
            child: _badge('Ouverte', Colors.brown.shade700),
          ),
        if (category == CollectionCategory.movie &&
            !item.isWishlist &&
            !item.isSold)
          Positioned(
            bottom: 4,
            left: 4,
            child: _movieWatchBadge(),
          ),
        if (category == CollectionCategory.videogame &&
            !item.isWishlist &&
            !item.isSold)
          Positioned(
            bottom: 4,
            left: 4,
            child: _videogamePlayBadge(),
          ),
        if (_isMedia)
          Positioned(
            bottom: 4,
            left: 4,
            child: MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
              onTap: onMediaFormatTap,
              behavior: HitTestBehavior.opaque,
              child: _mediaFormatBadge(),
            ),
            ),
          ),
      ],
    );
  }

  String get _mediaSeenAtLabel {
    final sightings = priceSightingsFromMetadata(item.metadata);
    if (sightings.isEmpty) return 'Vu à…';
    final lowest = lowestPriceSighting(sightings);
    if (lowest == null) return 'Vu à…';
    if (sightings.length == 1) {
      return formatEuroChip(lowest.priceEur, compact: false);
    }
    return 'dès ${formatEuroChip(lowest.priceEur, compact: false)}';
  }

  Widget _buildMediaFooter(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final artist = _mediaArtist;
    final readOnly = boardgameQuickEditGroups == null;
    final discColor = item.metadata?['disc_color']?.toString().trim();
    final pressing = PressingType.fromDbValue(
      item.metadata?['pressing']?.toString(),
    );
    final limited = item.metadata?['limited_edition'] == true;
    final mediaGrade = DiscogsGrade.fromDbValue(
      item.metadata?['media_condition']?.toString(),
    );
    final sleeveGrade = DiscogsGrade.fromDbValue(
      item.metadata?['sleeve_condition']?.toString(),
    );
    final gradeEmpty = mediaGrade == DiscogsGrade.unknown &&
        sleeveGrade == DiscogsGrade.unknown;
    final gradeLabel = gradeEmpty
        ? 'État'
        : '${mediaGrade.shortLabel}/${sleeveGrade.shortLabel}';
    final ratingLabel =
        item.rating != null ? item.rating!.toStringAsFixed(1) : '—';
    final place = _whereLine ?? (item.isOnLoan ? 'Prêté' : 'Lieu');
    final colorLabel =
        (discColor != null && discColor.isNotEmpty) ? discColor : 'Couleur';
    final pressingRaw = item.metadata?['pressing']?.toString().trim() ?? '';
    final pressingLabel = limited
        ? 'Éd. lim.'
        : (pressingRaw.isEmpty ? 'Pressage' : pressing.label);
    final seenLabel =
        _mediaSeenAtLabel == 'Vu à…' ? '€ —' : _mediaSeenAtLabel;

    Widget chip({
      required Key key,
      IconData? icon,
      required String label,
      required Color color,
      VoidCallback? onTap,
      int flex = 1,
    }) {
      return Expanded(
        flex: flex,
        child: _mediaChip(
          key: key,
          icon: icon,
          label: label,
          color: color,
          onTap: onTap,
        ),
      );
    }

    Widget gradeChip() => chip(
          key: const ValueKey('media_chip_grade'),
          icon: Icons.grading_rounded,
          label: gradeLabel,
          color: Colors.lightBlue.shade400,
          onTap: () => showMediaConditionSheet(
            context,
            item: item,
            readOnly: readOnly,
          ),
        );

    Widget pressingChip() => chip(
          key: const ValueKey('media_chip_pressing'),
          icon: Icons.album,
          label: pressingLabel,
          color: Colors.teal.shade400,
          onTap: () => showMediaPressingSheet(
            context,
            item: item,
            readOnly: readOnly,
          ),
        );

    Widget colorChip() => chip(
          key: const ValueKey('media_chip_color'),
          icon: Icons.palette_outlined,
          label: colorLabel,
          color: Colors.deepPurple.shade300,
          onTap: () => showMediaDiscColorSheet(
            context,
            item: item,
            readOnly: readOnly,
          ),
        );

    final narrow = MediaQuery.sizeOf(context).width < 600;
    Widget placeChip({int flex = 1}) => chip(
          key: const ValueKey('media_chip_place'),
          icon: item.isOnLoan
              ? Icons.handshake_outlined
              : Icons.place_outlined,
          label: place,
          color: item.isOnLoan
              ? Colors.blue.shade400
              : Colors.deepOrange.shade300,
          flex: flex,
          onTap: () => showBoardgameTileLocationSheet(
            context,
            item: item,
            groups: boardgameQuickEditGroups ?? const [],
            readOnly: readOnly,
          ),
        );
    Widget ratingChip() => _mediaChip(
          key: const ValueKey('media_chip_rating'),
          icon: Icons.star_rounded,
          label: ratingLabel,
          color: Colors.amber.shade400,
          onTap: () => showBoardgameTileRatingSheet(
            context,
            item: item,
            readOnly: readOnly,
          ),
        );
    Widget seenChip() => chip(
          key: const ValueKey('media_chip_seen'),
          icon: Icons.euro_rounded,
          label: seenLabel,
          color: Colors.teal.shade400,
          onTap: () => showWishlistBudgetSheet(
            context,
            item: item,
            readOnly: readOnly,
            onItemUpdated: (_) {},
          ),
        );

    return SizedBox(
      height: CollectionGridLayout.mediaMaxFooterHeight - 5,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ItemTitleText(
            title: item.title,
            maxLines: 1,
            style: TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 12,
              height: 1.15,
              color: _isGrayed ? Colors.grey : null,
            ),
          ),
          if (artist != null) ...[
            const SizedBox(height: 2),
            Text(
              artist,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                height: 1.15,
                color: _isGrayed
                    ? Colors.grey
                    : scheme.onSurface.withValues(alpha: 0.88),
              ),
            ),
          ],
          const SizedBox(height: 4),
          if (narrow) ...[
            SizedBox(
              height: _metaRowHeight,
              child: Row(
                children: [
                  if (item.isWishlist) seenChip() else pressingChip(),
                  const SizedBox(width: 4),
                  gradeChip(),
                ],
              ),
            ),
            const SizedBox(height: 2),
            SizedBox(
              height: _metaRowHeight,
              child: Row(
                children: [
                  if (item.isWishlist)
                    pressingChip()
                  else
                    colorChip(),
                  const SizedBox(width: 4),
                  Expanded(child: ratingChip()),
                ],
              ),
            ),
            const SizedBox(height: 2),
            SizedBox(
              height: _metaRowHeight,
              child: Row(children: [placeChip()]),
            ),
          ] else ...[
            SizedBox(
              height: _metaRowHeight,
              child: Row(
                children: [
                  placeChip(flex: 3),
                  const SizedBox(width: 4),
                  SizedBox(width: 52, child: ratingChip()),
                ],
              ),
            ),
            const SizedBox(height: 2),
            SizedBox(
              height: _metaRowHeight,
              child: Row(
                children: [
                  if (item.isWishlist) ...[
                    seenChip(),
                    const SizedBox(width: 4),
                    gradeChip(),
                    const SizedBox(width: 4),
                    pressingChip(),
                  ] else ...[
                    pressingChip(),
                    const SizedBox(width: 4),
                    gradeChip(),
                    const SizedBox(width: 4),
                    colorChip(),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _mediaFormatBadge() {
    final fmt = _mediaFormat;
    final tappable = onMediaFormatTap != null;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: fmt.color,
        borderRadius: BorderRadius.circular(8),
        border: tappable
            ? Border.all(color: Colors.white.withValues(alpha: 0.55))
            : null,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(fmt.icon, size: 11, color: Colors.white),
          const SizedBox(width: 3),
          Text(
            fmt.label,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 9,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }

  Widget _mediaChip({
    Key? key,
    IconData? icon,
    required String label,
    required Color color,
    VoidCallback? onTap,
  }) {
    final child = ClipRect(
      child: Container(
        key: key,
        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(5),
          border: Border.all(color: color.withValues(alpha: 0.35)),
        ),
        child: Row(
          children: [
            if (icon != null) ...[
              Icon(icon, size: 13, color: color),
              const SizedBox(width: 2),
            ],
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.1,
                  height: 1.15,
                  color: color,
                ),
              ),
            ),
          ],
        ),
      ),
    );
    if (onTap == null) return child;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: child,
      ),
    );
  }

  Widget _buildCardTile(BuildContext context) {
    return _TcgCardTileChrome(
      item: item,
      ownedQty: _ownedQty,
      showDuplicateBadge: showDuplicateBadge,
      showFavoriteHeart: showFavoriteHeart,
      favoriteReadOnly: favoriteReadOnly,
      isGrayed: _isGrayed,
      overlapBadge: _cardOverlapBadge,
      image: _buildImage(),
      onTap: onTap,
      onLongPress: onLongPress,
      onSecondaryTap: onSecondaryTap,
      wishlistQuickEdit: item.isWishlist,
      wishlistReadOnly: boardgameQuickEditGroups == null,
    );
  }

  Widget? get _cardOverlapBadge {
    final kind = overlapKind;
    if (kind == null || kind == FriendOverlapKind.none) return null;
    final String label;
    final Color color;
    if (kind == FriendOverlapKind.inCollection) {
      if (item.isWishlist) {
        label = 'Je l\'ai';
        color = Colors.teal.shade700;
      } else {
        label = 'En commun';
        color = Colors.green.shade700;
      }
    } else {
      label = 'Wishlist';
      color = Colors.amber.shade800;
    }
    return Positioned(
      top: showDuplicateBadge && _ownedQty > 1 ? 28 : 4,
      right: 4,
      child: _badge(label, color),
    );
  }

  String? get _boardgameStatsLine {
    if (!_isBoardgame) return null;
    final parts = <String>[];
    final players = formatPlayerCount(item.minPlayers, item.maxPlayers);
    if (players != null) parts.add(players);
    final time = formatPlayingTime(item.playingTime);
    if (time != null) parts.add(time);
    return parts.isEmpty ? null : parts.join(' · ');
  }

  String? get _subtitleLine {
    if (category == CollectionCategory.boardgame) {
      final expansionOf = boardgameExpansionOfLabel(item);
      if (expansionOf != null) {
        return 'Extension de $expansionOf';
      }
      final parts = <String>[];
      final players = formatPlayerCount(item.minPlayers, item.maxPlayers);
      if (players != null) parts.add(players);
      final time = formatPlayingTime(item.playingTime);
      if (time != null) parts.add(time);
      return parts.isEmpty ? null : parts.join(' · ');
    }
    return item.listSubtitle;
  }

  String? get _locationChipLabel {
    if (!_isBoardgame) return null;
    if (item.isOnLoan) {
      return friendView ? 'Prêté' : 'Prêté à ${item.loaneeDisplayName}';
    }
    final label = item.locationLabel?.trim();
    if (label != null && label.isNotEmpty) {
      final plain = holderLabelStorageValue(label).trim();
      if (plain.isNotEmpty) return plain;
    }
    final custom = item.metadata?['holder_label']?.toString().trim();
    if (custom != null && custom.isNotEmpty) {
      return holderLabelStorageValue(custom);
    }
    return null;
  }

  TileRatingChip get _ratingChip {
    if (!_isBoardgame) return TileRatingChip.empty;
    return resolveTileRating(
      personalOnFive: personalRatingOnFive(
        item.rating,
        metadata: item.metadata,
      ),
      communityOnFive: bggRatingOnFive(item.metadata?['bgg_avg_rating']),
    );
  }

  String? get _bggRatingLabel {
    final chip = _ratingChip;
    if (chip.label == TileRatingChip.empty.label) return null;
    return chip.label.replaceFirst('★ ', '');
  }

  Color get _ratingChipColor => _ratingChip.color;

  String? get _whereLine {
    if (item.locationLabel == null || item.locationLabel!.trim().isEmpty) {
      return null;
    }
    return item.locationLabel;
  }

  int get _groupCount =>
      groupMembershipCount(item, contextGroupId: contextGroupId);

  Future<void> _showQuantitySheet(BuildContext context) {
    return showBoardgameTileQuantitySheet(
      context,
      item: item,
      ownedQuantity: _ownedQty,
      readOnly: boardgameQuickEditGroups == null,
    );
  }

  Future<void> _showGroupSheet(BuildContext context) {
    return showBoardgameTileGroupSheet(
      context,
      item: item,
      groups: boardgameQuickEditGroups ?? const [],
      groupActivityCounts: groupActivityCounts,
      readOnly: boardgameQuickEditGroups == null,
    );
  }

  String get _valueChipLabel {
    final seen = priceSightingsChipLabel(item.metadata);
    if (seen != null) return seen;
    final avg = marketPriceAvgFromMetadata(item.metadata);
    if (avg != null && avg > 0) {
      return '~${formatEuroChip(avg, compact: false)}';
    }
    final second = marketSecondhandPriceFromMetadata(item.metadata);
    if (second != null && second > 0) {
      return '~${formatEuroChip(second, compact: false)}';
    }
    final paid = copyPurchasePricesFromRow(
      quantity: item.quantity,
      purchasePrice: item.purchasePrice,
      metadata: item.metadata,
    ).whereType<double>().fold<double>(0, (a, b) => a + b);
    return paid > 0 ? formatEuroChip(paid, compact: false) : '—';
  }

  Future<void> _showValueSheet(BuildContext context) {
    return showBoardgameTileValueSheet(
      context,
      item: item,
      readOnly: boardgameQuickEditGroups == null,
    );
  }

  Future<void> _showExpansionSheet(BuildContext context) {
    return showBoardgameTileExpansionSheet(
      context,
      item: item,
      readOnly: boardgameQuickEditGroups == null,
    );
  }

  Future<void> _openExpansionContext(BuildContext context) async {
    if (!_isOwnedExpansionTile) return _showExpansionSheet(context);
    final service = BoardgameExpansionService();
    CollectionItem? base;
    final parentId = item.parentGameId;
    if (parentId != null && parentId.isNotEmpty) {
      base = await service.findBaseByItemId(parentId);
    }
    base ??= await service.findBaseByBggId(
      item.metadata?['base_game_bgg_id']?.toString() ??
          item.metadata?['expansion_of_bgg_id']?.toString() ??
          '',
    );
    if (!context.mounted || base == null) return;
    if (onExpansionBaseFocus != null) {
      await onExpansionBaseFocus!(base);
      return;
    }
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => ItemDetailScreen(item: base!)),
    );
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Extension liée à « ${base.title} »')),
    );
  }

  Future<void> _showRatingSheet(BuildContext context) {
    return showBoardgameTileRatingSheet(
      context,
      item: item,
      readOnly: boardgameQuickEditGroups == null,
    );
  }

  Future<void> _showLocationSheet(BuildContext context) {
    return showBoardgameTileLocationSheet(
      context,
      item: item,
      groups: boardgameQuickEditGroups ?? const [],
      readOnly: boardgameQuickEditGroups == null,
    );
  }

  bool get _isOwnedExpansionTile =>
      !item.isWishlist &&
      _isBoardgame &&
      (item.isExpansion ||
          (item.parentGameId != null && item.parentGameId!.isNotEmpty) ||
          item.metadata?['bgg_is_expansion'] == true);

  /// GSM (`width < 600`) : 2 + 2 + 1. Desktop : 3 + 2.
  Widget _buildBoardgameMetaChips(BuildContext context) {
    final narrow = MediaQuery.sizeOf(context).width < 600;
    final expansionCount = ownedExpansionCount(item);
    final location = _locationChipLabel;
    final rating = _bggRatingLabel;

    Widget quantityChip() => MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
          onTap: () => _showQuantitySheet(context),
          behavior: HitTestBehavior.opaque,
          child: _metaChip(
            icon: Icons.layers_outlined,
            suffix: '$_ownedQty',
            color: Colors.lightBlue.shade600,
          ),
        ),
        );

    Widget valueChip() => MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
          onTap: () => _showValueSheet(context),
          behavior: HitTestBehavior.opaque,
          child: _metaChip(
            suffix: _valueChipLabel,
            color: Colors.teal.shade500,
            textOnly: true,
          ),
        ),
        );

    Widget expansionChip() => MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
          onTap: () => _openExpansionContext(context),
          behavior: HitTestBehavior.opaque,
          child: _metaChip(
            icon: _isOwnedExpansionTile
                ? Icons.subdirectory_arrow_right
                : Icons.extension_outlined,
            suffix: _isOwnedExpansionTile ? 'Ext' : '$expansionCount',
            color: _isOwnedExpansionTile
                ? Colors.blueGrey.shade500
                : Colors.green.shade600,
          ),
        ),
        );

    Widget ratingChip() => MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
          onTap: () => _showRatingSheet(context),
          behavior: HitTestBehavior.opaque,
          child: _metaChip(
            icon: Icons.star_rounded,
            suffix: rating ?? '—',
            color: _ratingChipColor,
            shrinkSuffix: true,
          ),
        ),
        );

    Widget locationChip() => MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
          onTap: () => _showLocationSheet(context),
          behavior: HitTestBehavior.opaque,
          child: _metaChip(
            icon: item.isOnLoan
                ? Icons.handshake_outlined
                : Icons.place_outlined,
            suffix: location ?? '—',
            color: item.isOnLoan
                ? Colors.blue.shade600
                : Colors.deepOrange.shade400,
          ),
        ),
        );

    if (narrow) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            height: _metaRowHeight,
            child: Row(
              children: [
                Expanded(child: quantityChip()),
                const SizedBox(width: 4),
                Expanded(child: valueChip()),
              ],
            ),
          ),
          const SizedBox(height: 2),
          SizedBox(
            height: _metaRowHeight,
            child: Row(
              children: [
                Expanded(child: expansionChip()),
                const SizedBox(width: 4),
                Expanded(child: ratingChip()),
              ],
            ),
          ),
          const SizedBox(height: 2),
          SizedBox(height: _metaRowHeight, child: locationChip()),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          height: _metaRowHeight,
          child: Row(
            children: [
              Expanded(child: quantityChip()),
              const SizedBox(width: 4),
              Expanded(child: valueChip()),
              const SizedBox(width: 4),
              Expanded(child: expansionChip()),
            ],
          ),
        ),
        const SizedBox(height: 2),
        SizedBox(
          height: _metaRowHeight,
          child: Row(
            children: [
              Expanded(flex: 3, child: locationChip()),
              const SizedBox(width: 4),
              Expanded(flex: 2, child: ratingChip()),
            ],
          ),
        ),
      ],
    );
  }

  Widget? _metaIconsRow(BuildContext context) {
    if (!_hasMetaIcons) return null;

    final qty = showDuplicateBadge && _ownedQty > 1;
    final group = showGroupBadge &&
        groupMembershipCount(item, contextGroupId: contextGroupId) > 0 &&
        !item.isSold;
    final expansions = _isBoardgame && ownedExpansionCount(item) > 0;
    final rating = _bggRatingLabel;
    final location = _locationChipLabel;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (qty)
          _metaChip(
            icon: Icons.layers_outlined,
            suffix: '$_ownedQty',
            color: Colors.lightBlue.shade600,
          ),
        if (qty && (group || expansions || rating != null || location != null))
          const SizedBox(width: 4),
        if (group)
          MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
            onTap: () => _showGroupSheet(context),
            behavior: HitTestBehavior.opaque,
            child: _metaChip(
              icon: _groupCount > 1 ? Icons.groups : Icons.group_outlined,
              suffix: _groupCount > 1 ? '$_groupCount' : null,
              color: Colors.teal.shade500,
            ),
          ),
          ),
        if (group && (expansions || rating != null || location != null))
          const SizedBox(width: 4),
        if (expansions)
          MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
            onTap: () => _openExpansionContext(context),
            behavior: HitTestBehavior.opaque,
            child: _metaChip(
              icon: _isOwnedExpansionTile
                  ? Icons.subdirectory_arrow_right
                  : Icons.extension_outlined,
              suffix: _isOwnedExpansionTile ? 'Ext' : '${ownedExpansionCount(item)}',
              color: _isOwnedExpansionTile
                  ? Colors.blueGrey.shade500
                  : Colors.green.shade600,
            ),
          ),
          ),
        if (expansions && (rating != null || location != null))
          const SizedBox(width: 4),
        if (rating != null)
          _metaChip(
            icon: Icons.star_rounded,
            suffix: rating,
            color: _ratingChipColor,
          ),
        if (rating != null && location != null) const SizedBox(width: 4),
        if (location != null)
          _metaChip(
            icon: Icons.place_outlined,
            suffix: location,
            color: Colors.deepOrange.shade400,
          ),
      ],
    );
  }

  TextStyle _chipTextStyle(Color color) => TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.1,
        height: 1.15,
        color: color,
      );

  Widget _fittedChipText(String text, Color color) {
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Text(
        text,
        maxLines: 1,
        style: _chipTextStyle(color),
      ),
    );
  }

  Widget _metaChip({
    IconData? icon,
    String? suffix,
    required Color color,
    bool shrinkSuffix = false,
    bool textOnly = false,
  }) {
    return ClipRect(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(5),
          border: Border.all(color: color.withValues(alpha: 0.35)),
        ),
        child: textOnly
            ? _fittedChipText(suffix ?? '', color)
            : Row(
                children: [
                  if (icon != null) Icon(icon, size: 13, color: color),
                  if (suffix != null) ...[
                    const SizedBox(width: 2),
                    Expanded(child: _fittedChipText(suffix, color)),
                  ],
                ],
              ),
      ),
    );
  }

  Widget _buildImage() {
    Widget image;
    if (item.imageUrl != null) {
      final isBook = category == CollectionCategory.book;
      final isCard = category == CollectionCategory.card;
      final isBoardgame = category == CollectionCategory.boardgame;
      final useLarge = !compactCover && !isBook && !isCard;
      image = LayoutBuilder(
        builder: (context, constraints) {
          final side = constraints.maxWidth.isFinite && constraints.maxWidth > 0
              ? constraints.maxWidth
              : constraints.maxHeight.isFinite && constraints.maxHeight > 0
                  ? constraints.maxHeight
                  : null;
          final cardW = isCard && constraints.maxWidth.isFinite
              ? constraints.maxWidth
              : side;
          final cardH = isCard && constraints.maxHeight.isFinite
              ? constraints.maxHeight
              : side;
          return Hero(
            tag: collectionCoverHeroTag(item.id),
            child: BggNetworkImage(
              key: ValueKey(item.id),
              url: item.imageUrl!,
              width: cardW,
              height: cardH,
              fit: isCard ? BoxFit.contain : BoxFit.cover,
              bookCover: isBook,
              boxedCover: isBoardgame,
              largeSource: useLarge,
              compact: compactCover || side != null,
            ),
          );
        },
      );
    } else {
      image = ColoredBox(
        color: _isCard ? Colors.transparent : Colors.grey.shade200,
        child: Icon(category.icon, color: Colors.grey),
      );
    }

    if (_isGrayed) {
      image = ColorFiltered(
        colorFilter: const ColorFilter.matrix(<double>[
          0.2126, 0.7152, 0.0722, 0, 0,
          0.2126, 0.7152, 0.0722, 0, 0,
          0.2126, 0.7152, 0.0722, 0, 0,
          0, 0, 0, 0.45, 0,
        ]),
        child: image,
      );
    }

    return image;
  }

  Positioned? get _overlapBadge {
    final kind = overlapKind;
    if (kind == null || kind == FriendOverlapKind.none) return null;
    final String label;
    final Color color;
    if (kind == FriendOverlapKind.inCollection) {
      // Wishlist ami + je possède → « Je l'ai », pas « En commun ».
      if (item.isWishlist) {
        label = 'Je l\'ai';
        color = Colors.teal.shade700;
      } else {
        label = 'En commun';
        color = Colors.green.shade700;
      }
    } else {
      label = 'Wishlist';
      color = Colors.amber.shade800;
    }
    // À droite pour ne pas masquer / confondre avec le cœur favori (lecture seule).
    return Positioned(
      top: 4,
      right: 4,
      child: _badge(label, color),
    );
  }

  Widget _legoBuildBadge() {
    final progress = legoBuildProgress(item.metadata) ?? 0;
    if (progress >= 100) {
      return _badge('Monté', Colors.green.shade700);
    }
    if (progress <= 0) {
      return _badge('À monter', Colors.amber.shade800);
    }
    return _badge('$progress %', Colors.deepOrange.shade700);
  }

  Widget _miniaturePaintBadge() {
    final status = PaintStatus.fromDbValue(
      item.metadata?['paint_status']?.toString(),
    );
    final color = switch (status) {
      PaintStatus.finished => Colors.green.shade700,
      PaintStatus.painting => Colors.deepOrange.shade700,
      PaintStatus.primed => Colors.blueGrey.shade600,
      PaintStatus.assembled => Colors.amber.shade800,
      PaintStatus.unassembled => Colors.brown.shade600,
    };
    return _badge(status.shortLabel, color);
  }

  Widget _sneakerWearBadge() {
    final wear = SneakerWear.fromDbValue(item.metadata?['wear']?.toString());
    final color = switch (wear) {
      SneakerWear.deadstock => Colors.green.shade700,
      SneakerWear.vnds => Colors.teal.shade700,
      SneakerWear.worn => Colors.orange.shade800,
    };
    return _badge(wear.shortLabel, color);
  }

  Widget _movieWatchBadge() {
    final status = MovieWatchStatus.fromDbValue(
      item.metadata?['watch_status']?.toString(),
    );
    final color = switch (status) {
      MovieWatchStatus.watched => Colors.green.shade700,
      MovieWatchStatus.rewatch => Colors.deepPurple.shade400,
      MovieWatchStatus.toWatch => Colors.pink.shade700,
    };
    return _badge(status.shortLabel, color);
  }

  Widget _videogamePlayBadge() {
    final status = videogamePlayStatus(item.metadata);
    final hours = videogameHoursPlayed(item.metadata);
    if (hours != null && hours > 0 && status == VideogamePlayStatus.playing) {
      final label = hours == hours.roundToDouble()
          ? '${hours.round()} h'
          : '${hours.toStringAsFixed(1)} h';
      return _badge(label, Colors.green.shade800);
    }
    final color = switch (status) {
      VideogamePlayStatus.completed => Colors.green.shade700,
      VideogamePlayStatus.playing => Colors.lightGreen.shade700,
      VideogamePlayStatus.abandoned => Colors.blueGrey.shade600,
      VideogamePlayStatus.backlog => Colors.amber.shade800,
    };
    return _badge(status.label, color);
  }

  String get _loanBadgeLabel {
    final named = category == CollectionCategory.videogame ||
        category == CollectionCategory.movie;
    if (!named || friendView) return 'Prêté';
    return 'Prêté à ${item.loaneeDisplayName}';
  }

  Widget _friendOwnerChip() {
    return Material(
      color: Colors.black.withValues(alpha: 0.28),
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        onTap: onFriendOwnerBadgeTap,
        borderRadius: BorderRadius.circular(10),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          child: Text(
            friendOwnerBadge!,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    );
  }

  Widget _badge(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        textAlign: TextAlign.center,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 9,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }
}

class _TcgCardTileChrome extends StatefulWidget {
  const _TcgCardTileChrome({
    required this.item,
    required this.ownedQty,
    required this.showDuplicateBadge,
    required this.showFavoriteHeart,
    required this.favoriteReadOnly,
    required this.isGrayed,
    required this.image,
    required this.wishlistQuickEdit,
    required this.wishlistReadOnly,
    this.overlapBadge,
    this.onTap,
    this.onLongPress,
    this.onSecondaryTap,
  });

  final CollectionItem item;
  final int ownedQty;
  final bool showDuplicateBadge;
  final bool showFavoriteHeart;
  final bool favoriteReadOnly;
  final bool isGrayed;
  final Widget image;
  final Widget? overlapBadge;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final VoidCallback? onSecondaryTap;
  final bool wishlistQuickEdit;
  final bool wishlistReadOnly;

  @override
  State<_TcgCardTileChrome> createState() => _TcgCardTileChromeState();
}

class _TcgCardTileChromeState extends State<_TcgCardTileChrome> {
  static const _fill = Color(0xFF16161B);
  static const _fillHover = Color(0xFF1C1C22);
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final secondary = tcgCardTileSecondaryLine(widget.item);
    final chips = _chips(context);

    final body = AnimatedContainer(
      key: const ValueKey('tcg_card_shell'),
      duration: const Duration(milliseconds: 140),
      curve: Curves.easeOut,
      decoration: BoxDecoration(
        color: _hover ? _fillHover : _fill,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: _hover
              ? Colors.white.withValues(alpha: 0.22)
              : Colors.white.withValues(alpha: 0.08),
          width: _hover ? 1.3 : 1,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 8, 4),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Align(
                    alignment: Alignment.center,
                    child: AspectRatio(
                      aspectRatio: CollectionGridLayout.tcgCardArtAspect,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: widget.image,
                      ),
                    ),
                  ),
                  if (widget.showFavoriteHeart)
                    Positioned(
                      top: 4,
                      left: 4,
                      child: FavoriteHeartButton(
                        item: widget.item,
                        readOnly: widget.favoriteReadOnly,
                        size: 14,
                      ),
                    ),
                  if (tcgCardFoilLabel(widget.item) != null)
                    Positioned(
                      left: 4,
                      bottom: 4,
                      child: Container(
                        key: const ValueKey('tcg_foil_pill'),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.62),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          tcgCardFoilLabel(widget.item)!,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 9,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  if ((widget.item.metadata?['card_lang']?.toString() ?? '')
                      .trim()
                      .isNotEmpty)
                    Positioned(
                      right: 4,
                      bottom: 4,
                      child: Container(
                        key: const ValueKey('tcg_lang_pill'),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 5,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.62),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          CardPhysicalLang.shortLabel(
                            widget.item.metadata?['card_lang']?.toString(),
                          ),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 9,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  if (widget.showDuplicateBadge && widget.ownedQty > 1)
                    Positioned(
                      top: 4,
                      right: 4,
                      child: Container(
                        key: const ValueKey('tcg_qty_badge'),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.55),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          '×${widget.ownedQty}',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ?widget.overlapBadge,
                ],
              ),
            ),
          ),
          Padding(
            key: const ValueKey('tcg_card_footer'),
            padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                ItemTitleText(
                  title: widget.item.title,
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: 12,
                    height: 1.15,
                    fontWeight: FontWeight.w700,
                    color: widget.isGrayed
                        ? Colors.white54
                        : Colors.white.withValues(alpha: 0.94),
                  ),
                ),
                if (secondary != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    secondary,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 10.5,
                      height: 1.15,
                      color: Colors.white.withValues(alpha: 0.55),
                    ),
                  ),
                ],
                if (chips.isNotEmpty) ...[
                  const SizedBox(height: 5),
                  SizedBox(
                    height: 18,
                    child: Row(
                      children: [
                        for (var i = 0; i < chips.length; i++) ...[
                          if (i > 0) const SizedBox(width: 4),
                          Expanded(child: chips[i]),
                        ],
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );

    final interactive = MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: widget.onTap,
          onLongPress: widget.onLongPress,
          onSecondaryTap: widget.onSecondaryTap,
          borderRadius: BorderRadius.circular(12),
          child: body,
        ),
      ),
    );

    if (widget.onTap == null &&
        widget.onLongPress == null &&
        widget.onSecondaryTap == null) {
      return MouseRegion(
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: body,
      );
    }
    return interactive;
  }

  List<Widget> _chips(BuildContext context) {
    final out = <Widget>[];
    final condition = tcgCardConditionLabel(widget.item);
    final grade = tcgCardGradeLabel(widget.item);
    final value = tcgCardValueLabel(widget.item);

    if (condition != null) {
      out.add(_metaChip(condition));
    }
    if (grade != null) {
      out.add(_metaChip(grade));
    }
    if (value != null) {
      out.add(
        _metaChip(
          value,
          onTap: widget.wishlistQuickEdit
              ? () => showWishlistBudgetSheet(
                    context,
                    item: widget.item,
                    readOnly: widget.wishlistReadOnly,
                    onItemUpdated: (_) {
                      if (mounted) setState(() {});
                    },
                  )
              : null,
        ),
      );
    }
    return out.take(3).toList();
  }

  Widget _metaChip(String label, {VoidCallback? onTap}) {
    final child = Container(
      alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(horizontal: 4),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          label,
          maxLines: 1,
          style: TextStyle(
            fontSize: 9.5,
            fontWeight: FontWeight.w600,
            color: Colors.white.withValues(alpha: 0.78),
          ),
        ),
      ),
    );
    if (onTap == null) return child;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: child,
      ),
    );
  }
}
