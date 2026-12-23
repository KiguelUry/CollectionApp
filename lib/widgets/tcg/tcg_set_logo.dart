import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../models/card_subcategory.dart';
import '../../models/tcg_set_info.dart';
import '../../utils/http_user_agent.dart';
import '../../utils/tcg_set_image_url.dart';
import '../../utils/web_image_proxy.dart';

/// Logo extension / bloc (PNG, WebP ou SVG Scryfall) avec URLs de secours.
class TcgSetLogo extends StatefulWidget {
  final List<String> urls;
  final Color fallbackColor;
  final String? fallbackLabel;

  const TcgSetLogo({
    super.key,
    required this.urls,
    required this.fallbackColor,
    this.fallbackLabel,
  });

  factory TcgSetLogo.forSet({
    Key? key,
    required CardSubcategory subcategory,
    required TcgSetInfo set,
    required Color fallbackColor,
    String? fallbackLabel,
  }) {
    return TcgSetLogo(
      key: key,
      urls: tcgSetLogoCandidates(
        subcategory: subcategory,
        imageUrl: set.imageUrl,
        setId: set.id,
        setCode: set.code,
        seriesId: inferTcgdexSeriesId(set.id),
      ),
      fallbackColor: fallbackColor,
      fallbackLabel: fallbackLabel,
    );
  }

  factory TcgSetLogo.forBlock({
    Key? key,
    required CardSubcategory subcategory,
    required TcgSeriesBlock block,
    required Color fallbackColor,
    String? fallbackLabel,
  }) {
    return TcgSetLogo(
      key: key,
      urls: tcgBlockLogoCandidates(subcategory: subcategory, block: block),
      fallbackColor: fallbackColor,
      fallbackLabel: fallbackLabel,
    );
  }

  @override
  State<TcgSetLogo> createState() => _TcgSetLogoState();
}

class _TcgSetLogoState extends State<TcgSetLogo> {
  int _index = 0;

  List<String> get _urls => widget.urls;

  @override
  void didUpdateWidget(covariant TcgSetLogo oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!listEquals(oldWidget.urls, widget.urls)) _index = 0;
  }

  void _tryNext() {
    if (!mounted || _index + 1 >= _urls.length) return;
    setState(() => _index++);
  }

  @override
  Widget build(BuildContext context) {
    if (_urls.isEmpty) return _fallback();

    final raw = _urls[_index.clamp(0, _urls.length - 1)];
    final u = raw.toLowerCase().endsWith('.svg')
        ? raw
        : (proxyImageUrl(raw, width: 240).isEmpty
              ? raw
              : proxyImageUrl(raw, width: 240));

    if (u.toLowerCase().endsWith('.svg')) {
      final dark = Theme.of(context).brightness == Brightness.dark;
      return DecoratedBox(
        decoration: BoxDecoration(
          color: dark ? const Color(0xFFF3F0E8) : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Padding(
          padding: EdgeInsets.all(dark ? 4 : 0),
          child: _SvgLogo(
            key: ValueKey('svg-$u'),
            url: u,
            headers: tcgHttpHeaders,
            onFailed: _tryNext,
            fallback: _fallback(),
            tint: dark ? const Color(0xFF1A1A20) : null,
          ),
        ),
      );
    }

    return CachedNetworkImage(
      imageUrl: u,
      key: ValueKey('img-$u'),
      fit: BoxFit.contain,
      httpHeaders: tcgHttpHeaders,
      fadeInDuration: const Duration(milliseconds: 120),
      errorWidget: (_, _, _) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _tryNext());
        return _fallback();
      },
      placeholder: (_, _) => _fallback(),
    );
  }

  Widget _fallback() {
    final label = widget.fallbackLabel?.trim();
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        color: const Color(0xFF1A1A20),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
      ),
      child: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.style_outlined,
                color: widget.fallbackColor.withValues(alpha: 0.9),
                size: 28,
              ),
              if (label != null && label.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  label,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                    height: 1.15,
                    color: Colors.white,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _SvgLogo extends StatelessWidget {
  final String url;
  final Map<String, String> headers;
  final VoidCallback onFailed;
  final Widget fallback;
  final Color? tint;

  const _SvgLogo({
    super.key,
    required this.url,
    required this.headers,
    required this.onFailed,
    required this.fallback,
    this.tint,
  });

  @override
  Widget build(BuildContext context) {
    return SvgPicture.network(
      url,
      fit: BoxFit.contain,
      headers: headers,
      colorFilter: tint == null
          ? null
          : ColorFilter.mode(tint!, BlendMode.srcIn),
      placeholderBuilder: (_) => fallback,
      // Si le SVG échoue, essayer l'URL suivante (PNG Scryfall, etc.).
      errorBuilder: (_, _, _) {
        WidgetsBinding.instance.addPostFrameCallback((_) => onFailed());
        return fallback;
      },
    );
  }
}
