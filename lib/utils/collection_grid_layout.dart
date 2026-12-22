import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../models/collection_category.dart';

/// Grilles plus denses sur web PC ; mobile natif (Android/iOS) inchangé.
abstract final class CollectionGridLayout {
  static bool isWebDesktop(BuildContext context) {
    if (!kIsWeb) return false;
    return MediaQuery.sizeOf(context).width >= 720;
  }

  /// `mobile` = colonnes sur app native et web étroit.
  /// Dense (mobile=3) → plus de colonnes web (tuiles type « inspect »).
  static int columns(BuildContext context, {required int mobile}) {
    if (!kIsWeb) return mobile;
    final w = MediaQuery.sizeOf(context).width;
    final dense = mobile >= 3;
    if (w < 600) return mobile;
    if (w < 900) return mobile + (dense ? 4 : 3);
    if (w < 1200) return mobile + (dense ? 6 : 4);
    if (w < 1600) return mobile + (dense ? 7 : 5);
    return mobile + (dense ? 8 : 6);
  }

  static int crossAxisCount(BuildContext context, {int mobile = 3}) =>
      columns(context, mobile: mobile);

  /// Vinyles / CD : 2 colonnes sous 640 px pour garder les puces lisibles.
  static int mediaMobileColumns(BuildContext context, int preferred) {
    final cols = preferred.clamp(2, 3);
    if (MediaQuery.sizeOf(context).width < 640) return 2;
    return cols;
  }

  /// Cartes TCG : 2 colonnes sous 640 px pour le nom et les puces.
  static int tcgMobileColumns(BuildContext context, int preferred) {
    final cols = preferred.clamp(2, 3);
    if (MediaQuery.sizeOf(context).width < 640) return 2;
    return cols;
  }

  static int hubColumns(BuildContext context) =>
      hubColumnsForWidth(MediaQuery.sizeOf(context).width);

  /// Colonnes du hub d’accueil selon la largeur réelle, web ou desktop natif.
  /// Mobile : 2. Tablette : 3. Desktop dans le conteneur 1280 : 4 max.
  static int hubColumnsForWidth(double width) {
    if (width < 600) return 2;
    if (width < 960) return 3;
    return 4;
  }

  static int tcgCardColumns(BuildContext context) =>
      columns(context, mobile: 3);

  static int tcgSetColumns(BuildContext context) => columns(context, mobile: 2);

  static double? maxContentWidth(BuildContext context) {
    if (!isWebDesktop(context)) return null;
    final w = MediaQuery.sizeOf(context).width;
    return w.clamp(1280.0, 1680.0);
  }

  /// Grille des séries livres (Collection et Wishlist) : même densité PC / mobile.
  static const SliverGridDelegate bookSeriesDelegate =
      SliverGridDelegateWithMaxCrossAxisExtent(
    maxCrossAxisExtent: 210,
    mainAxisSpacing: 10,
    crossAxisSpacing: 10,
    childAspectRatio: 0.58,
  );

  static const double gridCrossSpacing = 12;

  /// Espacement vertical entre tuiles (même colonne).
  static const double gridMainSpacing = 7;

  /// Hauteur max du pied de tuile (titre + stats + 2 rangées d'icônes).
  static const double boardgameMaxFooterHeight = 94;

  /// Pied media : titre + artiste + 2 rangées de puces fixes.
  static const double mediaMaxFooterHeight = 113;

  /// Artwork TCG (63×88) + pied nom / set / puces.
  static const double tcgCardArtAspect = 63 / 88;
  static const double tcgCardMaxFooterHeight = 72;

  static double _boardgameCellWidth(
    BuildContext context, {
    required int mobileColumns,
    double gridPadding = 24,
    double crossSpacing = 12,
  }) {
    final cols = columns(context, mobile: mobileColumns);
    final w = MediaQuery.sizeOf(context).width;
    return (w - gridPadding - crossSpacing * (cols - 1)) / cols;
  }

  static double aspectRatio(
    CollectionCategory category,
    BuildContext context, {
    int mobileColumns = 3,
    double gridPadding = 24,
    double crossSpacing = 12,
  }) {
    if (category == CollectionCategory.boardgame) {
      final cellW = _boardgameCellWidth(
        context,
        mobileColumns: mobileColumns,
        gridPadding: gridPadding,
        crossSpacing: crossSpacing,
      );
      return cellW / (cellW + boardgameMaxFooterHeight);
    }
    if (category == CollectionCategory.media) {
      final cellW = _boardgameCellWidth(
        context,
        mobileColumns: mobileColumns,
        gridPadding: gridPadding,
        crossSpacing: crossSpacing,
      );
      return cellW / (cellW + mediaMaxFooterHeight);
    }
    if (category == CollectionCategory.card) {
      final cellW = _boardgameCellWidth(
        context,
        mobileColumns: mobileColumns,
        gridPadding: gridPadding,
        crossSpacing: crossSpacing,
      );
      return cellW / (cellW / tcgCardArtAspect + tcgCardMaxFooterHeight);
    }
    return 0.85;
  }

  /// Délégué de grille adapté à la catégorie : pour les jeux / media, la hauteur
  /// d'une case = largeur réelle (couverture carrée) + pied fixe.
  static SliverGridDelegate collectionDelegate(
    BuildContext context,
    CollectionCategory category, {
    int mobileColumns = 3,
  }) {
    final cols = columns(context, mobile: mobileColumns);
    if (category == CollectionCategory.boardgame) {
      return SquarePlusFooterGridDelegate(
        crossAxisCount: cols,
        footerHeight: boardgameMaxFooterHeight,
        crossAxisSpacing: gridCrossSpacing,
        mainAxisSpacing: gridMainSpacing,
      );
    }
    if (category == CollectionCategory.media) {
      return SquarePlusFooterGridDelegate(
        crossAxisCount: cols,
        footerHeight: mediaMaxFooterHeight,
        crossAxisSpacing: gridCrossSpacing,
        mainAxisSpacing: gridMainSpacing,
      );
    }
    if (category == CollectionCategory.card) {
      return TcgCardPlusFooterGridDelegate(
        crossAxisCount: cols,
        footerHeight: tcgCardMaxFooterHeight,
        artAspect: tcgCardArtAspect,
        crossAxisSpacing: gridCrossSpacing,
        mainAxisSpacing: gridMainSpacing,
      );
    }
    return SliverGridDelegateWithFixedCrossAxisCount(
      crossAxisCount: cols,
      crossAxisSpacing: gridCrossSpacing,
      mainAxisSpacing: gridMainSpacing,
      childAspectRatio: aspectRatio(category, context,
          mobileColumns: mobileColumns),
    );
  }

  static SliverGridDelegateWithFixedCrossAxisCount gridDelegate(
    BuildContext context, {
    required int mobileColumns,
    required double childAspectRatio,
    double spacing = 12,
  }) {
    return SliverGridDelegateWithFixedCrossAxisCount(
      crossAxisCount: columns(context, mobile: mobileColumns),
      crossAxisSpacing: spacing,
      mainAxisSpacing: spacing,
      childAspectRatio: childAspectRatio,
    );
  }

  static Widget constrainOnWebDesktop({
    required BuildContext context,
    required Widget child,
  }) {
    final maxW = maxContentWidth(context);
    if (maxW == null) return child;
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxW),
        child: child,
      ),
    );
  }
}

/// Grille à colonnes fixes dont chaque case = carré (largeur réelle) + pied.
class SquarePlusFooterGridDelegate extends SliverGridDelegate {
  const SquarePlusFooterGridDelegate({
    required this.crossAxisCount,
    required this.footerHeight,
    this.crossAxisSpacing = 0,
    this.mainAxisSpacing = 0,
  });

  final int crossAxisCount;
  final double footerHeight;
  final double crossAxisSpacing;
  final double mainAxisSpacing;

  @override
  SliverGridLayout getLayout(SliverConstraints constraints) {
    final usable = constraints.crossAxisExtent -
        crossAxisSpacing * (crossAxisCount - 1);
    final cellWidth = usable / crossAxisCount;
    final cellHeight = cellWidth + footerHeight;
    return SliverGridRegularTileLayout(
      crossAxisCount: crossAxisCount,
      mainAxisStride: cellHeight + mainAxisSpacing,
      crossAxisStride: cellWidth + crossAxisSpacing,
      childMainAxisExtent: cellHeight,
      childCrossAxisExtent: cellWidth,
      reverseCrossAxis: axisDirectionIsReversed(constraints.crossAxisDirection),
    );
  }

  @override
  bool shouldRelayout(SquarePlusFooterGridDelegate oldDelegate) =>
      oldDelegate.crossAxisCount != crossAxisCount ||
      oldDelegate.footerHeight != footerHeight ||
      oldDelegate.crossAxisSpacing != crossAxisSpacing ||
      oldDelegate.mainAxisSpacing != mainAxisSpacing;
}

/// Grille TCG : artwork au ratio 63:88 + pied fixe.
class TcgCardPlusFooterGridDelegate extends SliverGridDelegate {
  const TcgCardPlusFooterGridDelegate({
    required this.crossAxisCount,
    required this.footerHeight,
    required this.artAspect,
    this.crossAxisSpacing = 0,
    this.mainAxisSpacing = 0,
  });

  final int crossAxisCount;
  final double footerHeight;
  final double artAspect;
  final double crossAxisSpacing;
  final double mainAxisSpacing;

  @override
  SliverGridLayout getLayout(SliverConstraints constraints) {
    final usable = constraints.crossAxisExtent -
        crossAxisSpacing * (crossAxisCount - 1);
    final cellWidth = usable / crossAxisCount;
    final cellHeight = cellWidth / artAspect + footerHeight;
    return SliverGridRegularTileLayout(
      crossAxisCount: crossAxisCount,
      mainAxisStride: cellHeight + mainAxisSpacing,
      crossAxisStride: cellWidth + crossAxisSpacing,
      childMainAxisExtent: cellHeight,
      childCrossAxisExtent: cellWidth,
      reverseCrossAxis: axisDirectionIsReversed(constraints.crossAxisDirection),
    );
  }

  @override
  bool shouldRelayout(TcgCardPlusFooterGridDelegate oldDelegate) =>
      oldDelegate.crossAxisCount != crossAxisCount ||
      oldDelegate.footerHeight != footerHeight ||
      oldDelegate.artAspect != artAspect ||
      oldDelegate.crossAxisSpacing != crossAxisSpacing ||
      oldDelegate.mainAxisSpacing != mainAxisSpacing;
}
