import 'package:flutter/material.dart';

import '../../models/card_subcategory.dart';
import '../../models/tcg_set_info.dart';
import '../bgg_network_image.dart';
import 'tcg_set_logo.dart';

/// Carte de set sombre : logo si dispo, sinon dégradé + code + aperçu.
class TcgSetCoverCard extends StatelessWidget {
  final CardSubcategory subcategory;
  final TcgSetInfo set;
  final String? previewImageUrl;

  const TcgSetCoverCard({
    super.key,
    required this.subcategory,
    required this.set,
    this.previewImageUrl,
  });

  bool get _preferStylized {
    final code = (set.code ?? set.id).toUpperCase();
    if (subcategory == CardSubcategory.onepiece) return true;
    if (subcategory == CardSubcategory.pokemon &&
        (code.contains('TG') || code.endsWith('CC'))) {
      return true;
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final code = (set.code ?? set.id).toUpperCase();
    if (_preferStylized) {
      return _StylizedSetCover(
        subcategory: subcategory,
        code: code,
        previewImageUrl: previewImageUrl,
      );
    }

    final logo = TcgSetLogo.forSet(
      subcategory: subcategory,
      set: set,
      fallbackColor: subcategory.color,
      fallbackLabel: code.length > 6 ? code.substring(0, 6) : code,
    );

    if (subcategory == CardSubcategory.pokemon) {
      return Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: const Color(0xFF1C1C22),
          borderRadius: BorderRadius.circular(12),
        ),
        child: logo,
      );
    }
    return logo;
  }
}

class _StylizedSetCover extends StatelessWidget {
  final CardSubcategory subcategory;
  final String code;
  final String? previewImageUrl;

  const _StylizedSetCover({
    required this.subcategory,
    required this.code,
    this.previewImageUrl,
  });

  @override
  Widget build(BuildContext context) {
    final color = subcategory.color;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            color.withValues(alpha: 0.55),
            const Color(0xFF16161B),
          ],
        ),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (previewImageUrl != null && previewImageUrl!.isNotEmpty)
            Align(
              alignment: Alignment.centerRight,
              child: Opacity(
                opacity: 0.55,
                child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: AspectRatio(
                    aspectRatio: 63 / 88,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: BggNetworkImage(
                        url: previewImageUrl!,
                        fit: BoxFit.cover,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.all(12),
            child: Align(
              alignment: Alignment.bottomLeft,
              child: Text(
                code,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w900,
                  fontSize: 18,
                  letterSpacing: 0.4,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
