import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../models/collection_category.dart';
import '../../models/collection_item.dart';
import '../../services/collection_refresh.dart';
import '../../services/inventory_service.dart';
import '../../utils/display_text.dart';
import '../../utils/wishlist_market_metadata.dart';
import '../detail_bento_tile.dart';
import '../item_market_value_panel.dart';
import 'wishlist_sightings_panel.dart';

/// Sheet « Budget / Prix cible » (même contenu que la fiche wishlist).
Future<void> showWishlistBudgetSheet(
  BuildContext context, {
  required CollectionItem item,
  bool readOnly = false,
  ValueChanged<CollectionItem>? onItemUpdated,
}) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (ctx) => _WishlistBudgetSheet(
      item: item,
      readOnly: readOnly,
      onItemUpdated: onItemUpdated,
    ),
  );
}

class _WishlistBudgetSheet extends StatefulWidget {
  final CollectionItem item;
  final bool readOnly;
  final ValueChanged<CollectionItem>? onItemUpdated;

  const _WishlistBudgetSheet({
    required this.item,
    required this.readOnly,
    this.onItemUpdated,
  });

  @override
  State<_WishlistBudgetSheet> createState() => _WishlistBudgetSheetState();
}

class _WishlistBudgetSheetState extends State<_WishlistBudgetSheet> {
  late CollectionItem _item;
  late final TextEditingController _priceController;
  Timer? _saveDebounce;
  bool _sightingsOpen = true;
  bool _marketOpen = true;

  @override
  void initState() {
    super.initState();
    _item = widget.item;
    _priceController = TextEditingController(
      text: _item.purchasePrice?.toString() ?? '',
    );
  }

  @override
  void dispose() {
    if (_saveDebounce?.isActive ?? false) {
      _saveDebounce!.cancel();
      unawaited(_persistPrice());
    }
    _priceController.dispose();
    super.dispose();
  }

  void _emit(CollectionItem next) {
    setState(() => _item = next);
    widget.onItemUpdated?.call(next);
  }

  void _scheduleSavePrice() {
    setState(() {});
    _saveDebounce?.cancel();
    _saveDebounce = Timer(const Duration(milliseconds: 500), _persistPrice);
  }

  Future<void> _persistPrice() async {
    if (widget.readOnly || _item.id.isEmpty) return;
    final raw = _priceController.text.replaceAll(',', '.').trim();
    final price = raw.isEmpty ? null : double.tryParse(raw);
    try {
      await Supabase.instance.client.from('collection_items').update({
        'purchase_price': price,
      }).eq('id', _item.id);
      InventoryService.patchRow(_item.id, (row) {
        row['purchase_price'] = price;
      });
      CollectionRefresh.instance.touch();
      _emit(
        _item.copyWith(
          purchasePrice: price,
          clearPurchasePrice: price == null,
        ),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Impossible d’enregistrer le prix cible')),
      );
    }
  }

  Future<void> _openShopSearch() async {
    final q = Uri.encodeComponent(
      '${cleanDisplayText(_item.title)} jeu société acheter',
    );
    final uri = Uri.parse('https://www.google.com/search?q=$q');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final avg = marketPriceAvgFromMetadata(_item.metadata);
    final estimateLabel = marketEstimateLabel(_item.metadata) ??
        (avg != null && avg > 0
            ? 'Moyenne ≈ ${formatEuroChip(avg, compact: false)}'
            : null);
    final budget = double.tryParse(
      _priceController.text.replaceAll(',', '.').trim(),
    );
    final inBudget = isWithinBudget(_item.metadata, budget);
    final isBoardgame = _item.category == CollectionCategory.boardgame;
    final height = MediaQuery.sizeOf(context).height * 0.9;

    return SizedBox(
      height: height,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Budget / Prix cible',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                  ),
                ),
                if (inBudget)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.green.shade600,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Text(
                      'Dans ton budget',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
            child: Text(
              _item.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: scheme.onSurfaceVariant),
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
              children: [
                Text(
                  estimateLabel ??
                      (isBoardgame
                          ? 'Pas encore d’estimation — ouvre « Estimations du marché ».'
                          : 'Fixe un prix cible et note les Vu à…'),
                  style: TextStyle(
                    color: estimateLabel != null
                        ? scheme.onSurface
                        : scheme.onSurfaceVariant,
                    fontSize: 13,
                    fontWeight:
                        estimateLabel != null ? FontWeight.w700 : FontWeight.w400,
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _priceController,
                  readOnly: widget.readOnly,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Prix cible (€)',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  onChanged: widget.readOnly ? null : (_) => _scheduleSavePrice(),
                ),
                const SizedBox(height: 10),
                DetailBentoSubTile(
                  icon: Icons.storefront_outlined,
                  title: 'Vu à…',
                  subtitle: priceSightingsSummary(_item.metadata) ??
                      'Noter un prix vu · + ajouter',
                  accent: Colors.teal.shade600,
                  selected: _sightingsOpen,
                  onTap: () =>
                      setState(() => _sightingsOpen = !_sightingsOpen),
                ),
                if (_sightingsOpen) ...[
                  const SizedBox(height: 10),
                  WishlistSightingsPanel(
                    item: _item,
                    readOnly: widget.readOnly,
                    onItemUpdated: _emit,
                  ),
                ],
                if (isBoardgame) ...[
                  const SizedBox(height: 8),
                  DetailBentoSubTile(
                    icon: Icons.query_stats_rounded,
                    title: 'Estimations du marché',
                    subtitle:
                        estimateLabel ?? 'Prix neuf, occasion et boutiques',
                    accent: Colors.teal,
                    selected: _marketOpen,
                    onTap: () => setState(() => _marketOpen = !_marketOpen),
                  ),
                  if (_marketOpen) ...[
                    const SizedBox(height: 10),
                    ItemMarketValuePanel(
                      item: _item,
                      readOnly: widget.readOnly,
                      onItemUpdated: (next) => _emit(
                        _item.copyWith(metadata: next.metadata),
                      ),
                    ),
                  ],
                ],
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: _openShopSearch,
                    icon: const Icon(Icons.storefront_outlined, size: 18),
                    label: const Text('Chercher en boutique'),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
