import 'package:flutter/material.dart';

import '../../models/collection_category.dart';
import '../../models/collection_item.dart';
import '../../services/owned_catalog_index.dart';
import '../../utils/boardgame_display.dart';
import '../../utils/wishlist_market_metadata.dart';
import '../boardgame_tile_inventory_sheets.dart';
import '../boardgame_tile_sheets.dart';
import 'wishlist_sightings_panel.dart';

/// Badges wishlist — JdS : grille 2×2 ; autres catégories : ligne « Vu à ».
class WishlistTileMetaIcons extends StatefulWidget {
  final CollectionItem item;
  final bool readOnly;
  /// Mode compact (cartes) : une seule puce « Vu à ».
  final bool compact;

  const WishlistTileMetaIcons({
    super.key,
    required this.item,
    this.readOnly = false,
    this.compact = false,
  });

  @override
  State<WishlistTileMetaIcons> createState() => _WishlistTileMetaIconsState();
}

class _WishlistTileMetaIconsState extends State<WishlistTileMetaIcons> {
  static const _rowHeight = 20.0;

  bool get _isBoardgame =>
      widget.item.category == CollectionCategory.boardgame;

  /// Budget = « Prix cible » saisi sur la fiche wishlist.
  bool get _inBudget =>
      isWithinBudget(widget.item.metadata, widget.item.purchasePrice);

  List<PriceSighting> get _sightings =>
      priceSightingsFromMetadata(widget.item.metadata);

  String get _valueChipLabel {
    final sightings = _sightings;
    final lowest = lowestPriceSighting(sightings);
    if (lowest != null) {
      final n = sightings.length;
      return n > 1
          ? 'dès ${formatEuroChip(lowest.priceEur, compact: false)}'
          : formatEuroChip(lowest.priceEur, compact: false);
    }
    final market = marketSecondhandPriceFromMetadata(widget.item.metadata);
    final avg = marketPriceAvgFromMetadata(widget.item.metadata);
    if (market == null && avg != null && avg > 0) {
      return '~${formatEuroChip(avg, compact: false)}';
    }
    if (market != null) return '~${formatEuroChip(market, compact: false)}';
    final neu = marketNewPriceMinFromMetadata(widget.item.metadata);
    if (neu != null) return '~${formatEuroChip(neu, compact: false)}';
    return 'Vu à…';
  }

  String get _vuAChipLabel {
    final sightings = _sightings;
    if (sightings.isEmpty) return 'Vu à…';
    final lowest = lowestPriceSighting(sightings)!;
    final n = sightings.length;
    if (n == 1) {
      return formatEuroChip(lowest.priceEur, compact: false);
    }
    return 'dès ${formatEuroChip(lowest.priceEur, compact: false)} · $n';
  }

  String get _fourthChipLabel {
    final owned = OwnedCatalogIndex.lookup(widget.item);
    if (owned != null && owned.count > 0) return owned.chipLabel;
    final year = widget.item.metadata?['year_published'] ??
        widget.item.metadata?['year'] ??
        widget.item.metadata?['bgg_year'];
    final y = int.tryParse('$year');
    if (y != null && y > 1900) return '📅 $y';
    final mins = widget.item.playingTime ??
        int.tryParse('${widget.item.metadata?['playing_time'] ?? ''}');
    final time = formatPlayingTime(mins);
    if (time != null) return '⏱️ $time';
    return '—';
  }

  Color get _fourthChipColor {
    final owned = OwnedCatalogIndex.lookup(widget.item);
    if (owned != null && owned.count > 0) return Colors.blueGrey.shade400;
    return Colors.blueGrey.shade500;
  }

  void _openSightings() {
    showWishlistSightingsSheet(
      context,
      item: widget.item,
      readOnly: widget.readOnly,
      onItemUpdated: (_) {
        if (mounted) setState(() {});
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.compact || !_isBoardgame) {
      return SizedBox(
        height: _rowHeight,
        width: double.infinity,
        child: _chip(
          icon: Icons.storefront_outlined,
          suffix: _inBudget ? '$_vuAChipLabel 👌' : _vuAChipLabel,
          color: _inBudget ? Colors.green.shade700 : Colors.teal.shade500,
          onTap: _openSightings,
        ),
      );
    }

    final extCount = bggExpansionCountFromMetadata(widget.item.metadata) ?? 0;
    final rating =
        formatBggRatingChipLabel(widget.item.metadata?['bgg_avg_rating']);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: _rowHeight,
          width: double.infinity,
          child: Row(
            children: [
              Expanded(
                child: _chip(
                  icon: Icons.extension_outlined,
                  suffix: '$extCount',
                  color: Colors.green.shade600,
                  onTap: () => showBoardgameTileExpansionSheet(
                    context,
                    item: widget.item,
                    readOnly: widget.readOnly,
                  ),
                ),
              ),
              const SizedBox(width: 4),
              Expanded(
                child: _chip(
                  suffix: _inBudget ? '$_valueChipLabel 👌' : _valueChipLabel,
                  color: _inBudget
                      ? Colors.green.shade700
                      : Colors.teal.shade500,
                  textOnly: true,
                  onTap: _openSightings,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 2),
        SizedBox(
          height: _rowHeight,
          width: double.infinity,
          child: Row(
            children: [
              Expanded(
                child: _chip(
                  icon: Icons.star_rounded,
                  suffix: rating ?? '—',
                  color: Colors.amber.shade700,
                  shrinkSuffix: true,
                  onTap: () => showBoardgameTileRatingSheet(
                    context,
                    item: widget.item,
                    readOnly: widget.readOnly,
                  ),
                ),
              ),
              const SizedBox(width: 4),
              Expanded(
                child: _chip(
                  suffix: _fourthChipLabel,
                  color: _fourthChipColor,
                  textOnly: true,
                ),
              ),
            ],
          ),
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

  Widget _chip({
    IconData? icon,
    required String suffix,
    required Color color,
    bool shrinkSuffix = false,
    bool textOnly = false,
    VoidCallback? onTap,
  }) {
    final child = ClipRect(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(5),
          border: Border.all(color: color.withValues(alpha: 0.35)),
        ),
        child: textOnly
            ? _fittedChipText(suffix, color)
            : Row(
                children: [
                  if (icon != null) Icon(icon, size: 13, color: color),
                  const SizedBox(width: 2),
                  Expanded(child: _fittedChipText(suffix, color)),
                ],
              ),
      ),
    );
    if (onTap == null) return child;
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: child,
    );
  }
}
