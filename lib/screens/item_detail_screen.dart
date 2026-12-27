import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/card_physical_lang.dart';
import '../models/book_subcategory.dart';
import '../models/category_metadata.dart';
import '../models/collection_category.dart';
import '../models/collection_group.dart';
import '../models/collection_item.dart';
import '../models/item_condition.dart';
import '../services/boardgame_shelf_sync_service.dart';
import '../services/collection_change_history_service.dart';
import '../services/global_play_history_service.dart';
import '../services/group_service.dart';
import '../services/activity_service.dart';
import '../services/bgg_service.dart';
import '../services/pantheon_memory.dart';
import '../services/profile_service.dart';
import '../utils/pantheon_ranking.dart';
import '../widgets/bgg_photo_strip.dart';
import '../utils/bgg_text.dart';
import '../utils/supabase_embeds.dart';
import '../services/item_group_service.dart';
import '../services/loan_service.dart';
import '../services/collection_refresh.dart';
import '../services/inventory_service.dart';
import '../utils/debounced_save.dart';
import '../utils/boardgame_expansion_reconcile.dart';
import '../widgets/app_app_bar.dart';
import '../widgets/loan_item_dialog.dart';
import '../widgets/collection_cover_image.dart';
import '../widgets/cover_preview_sheet.dart';
import '../widgets/group_badge.dart';
import '../widgets/precision_star_rating_bar.dart';
import '../services/owned_catalog_index.dart';
import '../widgets/assign_book_series_sheet.dart';
import '../widgets/item_tags_editor.dart';
import '../widgets/boardgame_expansions_section.dart';
import '../widgets/bgg_community_rating_panel.dart';
import '../models/boardgame_play_session.dart';
import '../widgets/boardgame/boardgame_item_bento_layout.dart';
import '../widgets/boardgame_detail_bento.dart';
import '../widgets/boardgame_rules_bento.dart';
import '../widgets/collapsible_section.dart';
import '../widgets/detail_bento_tile.dart';
import '../widgets/profile/pantheon_bento.dart';
import '../widgets/compact_whereabouts_dropdown.dart';
import '../widgets/discogs_market_value_card.dart';
import '../widgets/media_listen_panel.dart';
import '../widgets/media_tracklist_panel.dart';
import '../widgets/media_sleeve_header.dart';
import '../models/media_format_ui.dart';
import '../utils/media_catalog_clean.dart';
import '../utils/media_listen.dart';
import '../widgets/friend_item_actions.dart';
import '../widgets/item_customize_sheet.dart';
import '../widgets/friend_ratings_panel.dart';
import '../widgets/item_aspect_ratings_section.dart';
import '../widgets/videogame_platform_picker.dart';
import '../widgets/restaurant_visits_panel.dart';
import '../widgets/temporary_loan_toggle.dart';
import '../widgets/cost_per_play_badge.dart';
import '../widgets/recommend_to_friend_button.dart';
import '../utils/wishlist_market_metadata.dart';
import '../widgets/wishlist/wishlist_friends_bento.dart';
import '../widgets/media_friends_who_have.dart';
import '../utils/physical_loan.dart';
import '../widgets/wishlist/wishlist_sightings_panel.dart';
import '../services/boardgame_expansion_service.dart';
import '../utils/tech_warranty.dart';
import '../utils/lego_build_progress.dart';
import '../models/movie_watch_status.dart';
import '../models/paint_status.dart';
import '../models/sneaker_wear.dart';
import '../utils/boardgame_display.dart';
import '../utils/boardgame_collection_visibility.dart';
import '../utils/boardgame_expansion_flow.dart';
import '../utils/boardgame_expansions.dart';
import '../services/player_alias_service.dart';
import '../utils/friend_item_overlap.dart';
import '../utils/whereabouts_apply.dart';
import '../utils/whereabouts_persistence.dart';
import '../utils/owned_quantity_index.dart';
import '../utils/item_copy_units.dart';
import '../widgets/item_condition_pill.dart';
import '../widgets/item_copy_units_panel.dart';
import '../widgets/item_market_value_panel.dart';
import '../utils/navigate_to_card_set.dart';
import '../utils/wishlist_promote.dart';
import '../utils/item_favorite.dart';
import '../utils/app_page_route.dart';
import '../utils/display_text.dart';
import '../widgets/add_item_options_dialog.dart';
import '../widgets/households_sheet.dart';
import 'group_detail_screen.dart';
import 'package:url_launcher/url_launcher.dart';

class ItemDetailScreen extends StatefulWidget {
  final CollectionItem item;
  final int? ownedQuantity;
  final bool readOnly;
  final String? friendUsername;
  final FriendOverlapKind? friendOverlap;

  const ItemDetailScreen({
    super.key,
    required this.item,
    this.ownedQuantity,
    this.readOnly = false,
    this.friendUsername,
    this.friendOverlap,
  });

  @override
  State<ItemDetailScreen> createState() => _ItemDetailScreenState();
}

class _ItemDetailScreenState extends State<ItemDetailScreen> {
  final _loanService = LoanService();
  final _itemGroupService = ItemGroupService();
  late CollectionItem _item;
  late final TextEditingController _reviewController;
  late final TextEditingController _priceController;
  late final TextEditingController _gamesPlayedController;
  /// Notes valeur / observations (jamais le JSON des règles).
  late final TextEditingController _valueNotesController;
  /// Règles perso encodées — mises à jour uniquement via le bento Règles.
  String _personalRulesEncoded = '';
  late final TextEditingController _merchantController;
  late final TextEditingController _soldToController;
  late final TextEditingController _soldPriceController;
  late final TextEditingController _tradedForController;
  late final TextEditingController _tradedWithController;

  ItemCondition? _condition;
  DateTime? _warrantyEnd;
  List<CollectionGroup> _groups = [];
  Set<String> _selectedGroupIds = {};
  final _saveDebounce = DebouncedSave();
  final _quantityDebounce = DebouncedSave();
  bool _saveInFlight = false;
  bool _saveQueued = false;
  String? _bggDescription;
  String? _bggLongDescription;
  bool _bggDescriptionLoading = false;
  int? _bggBestPlayers;
  double? _bggAvgRating;

  int _ownedDisplayQty = 0;
  String? _expandedBento;
  bool _marketPanelOpen = false;
  bool _sightingsPanelOpen = true;
  bool _bggDescExpanded = false;
  int? _expansionCatalogTotal;
  List<BggGalleryPhoto> _bggPhotos = const [];
  bool _bggPhotosLoading = false;
  List<String>? _pantheonIds;
  int _pantheonCap = 10;
  bool _pantheonReady = false;

  @override
  void initState() {
    super.initState();
    _item = widget.item;
    _ownedDisplayQty =
        widget.ownedQuantity ?? (_item.isWishlist ? 0 : _item.quantity);
    _condition = _item.itemCondition;
    _reviewController = TextEditingController(text: _item.review ?? '');
    _priceController = TextEditingController(
      text: _item.purchasePrice?.toString() ?? '',
    );
    _gamesPlayedController = TextEditingController(
      text: _item.gamesPlayed?.toString() ?? '',
    );
    _personalRulesEncoded = _item.personalRules ?? '';
    _valueNotesController = TextEditingController(
      text: _initialValueNotes(_item),
    );
    _merchantController = TextEditingController(
      text: _item.metadata?['merchant']?.toString() ?? '',
    );
    _soldToController = TextEditingController(
      text: _item.metadata?['sold_to']?.toString() ?? '',
    );
    _soldPriceController = TextEditingController(
      text: _item.metadata?['sold_price']?.toString() ?? '',
    );
    _tradedForController = TextEditingController(
      text: _item.metadata?['traded_for']?.toString() ?? '',
    );
    _tradedWithController = TextEditingController(
      text: _item.metadata?['traded_with']?.toString() ?? '',
    );
    final rawWarranty = _item.metadata?['warranty_end']?.toString();
    if (rawWarranty != null && rawWarranty.isNotEmpty) {
      _warrantyEnd = DateTime.tryParse(rawWarranty);
    }
    _syncGroupSelectionFromItem();
    _loadBggDescription();
    _prefetchPantheon();
    _loadExpansionCatalogTotal();
    PlayerAliasService.instance.ensureLoaded();
    if (!widget.readOnly) {
      _reviewController.addListener(_scheduleSave);
      _priceController.addListener(_scheduleSave);
      _gamesPlayedController.addListener(_scheduleSave);
      _valueNotesController.addListener(_scheduleSave);
      _merchantController.addListener(_scheduleSave);
      _soldToController.addListener(_scheduleSave);
      _soldPriceController.addListener(_scheduleSave);
      _tradedForController.addListener(_scheduleSave);
      _tradedWithController.addListener(_scheduleSave);
      _loadGroups();
      _loadGroupMembership();
      _reloadItem();
      if (widget.ownedQuantity == null && _item.isWishlist) {
        _resolveOwnedQuantity();
      }
    }
  }

  Future<void> _resolveOwnedQuantity() async {
    final uid = Supabase.instance.client.auth.currentUser?.id;
    if (uid == null) return;
    try {
      final rows = await Supabase.instance.client
          .from('collection_items')
          .select(
            'title, category, subcategory, metadata, quantity, is_wishlist, is_sold',
          )
          .eq('category', _item.category.dbValue);
      final items = (rows as List)
          .map((r) => CollectionItem.fromJson(Map<String, dynamic>.from(r)))
          .toList();
      final idx = buildOwnedQuantityIndex(items);
      if (mounted) {
        setState(() => _ownedDisplayQty = ownedQuantityFor(_item, idx));
      }
    } catch (_) {}
  }

  Future<void> _loadExpansionCatalogTotal() async {
    if (_item.category != CollectionCategory.boardgame) return;
    if (!BoardgameExpansionService.itemActsAsBase(_item)) return;
    final cached = _item.metadata?['bgg_expansion_total'];
    if (cached is num) {
      _expansionCatalogTotal = cached.round();
      return;
    }
    final bggId = _item.metadata?['bgg_id']?.toString();
    if (bggId == null || bggId.isEmpty) return;
    try {
      final list = await BggService.fetchExpansions(bggId);
      if (!mounted) return;
      setState(() => _expansionCatalogTotal = list.length);
      final meta = Map<String, dynamic>.from(_item.metadata ?? {});
      meta['bgg_expansion_total'] = list.length;
      _item = _item.copyWith(metadata: meta);
    } catch (_) {}
  }

  Future<void> _loadBggDescription() async {
    if (_item.category != CollectionCategory.boardgame) return;

    final meta = _item.metadata;
    final bestFromMeta = parseBggBestPlayers(meta?['bgg_best_players']);
    final avgFromMeta = parseBggAvgRating(meta?['bgg_avg_rating']);
    if (mounted) {
      setState(() {
        if (bestFromMeta != null) _bggBestPlayers = bestFromMeta;
        if (avgFromMeta != null) _bggAvgRating = avgFromMeta;
      });
    }

    final shortFromMeta = cleanBggText(meta?['bgg_short_description']?.toString());
    final longFromMeta = cleanBggText(meta?['bgg_description']?.toString());
    final galleryFromMeta = _bggGalleryUrls(meta);
    if (shortFromMeta.isNotEmpty || longFromMeta.isNotEmpty) {
      if (mounted) {
        setState(() {
          if (shortFromMeta.isNotEmpty) _bggDescription = shortFromMeta;
          if (longFromMeta.isNotEmpty) _bggLongDescription = longFromMeta;
        });
      }
    }
    final bggId = meta?['bgg_id']?.toString();
    if (bggId != null && bggId.isNotEmpty) {
      unawaited(_loadBggPhotos(bggId));
    }
    final needsLong = longFromMeta.isEmpty;
    if (!needsLong &&
        shortFromMeta.isNotEmpty &&
        bestFromMeta != null &&
        avgFromMeta != null &&
        galleryFromMeta.isNotEmpty) {
      return;
    }

    if (bggId == null || bggId.isEmpty) return;

    if (mounted && shortFromMeta.isEmpty && longFromMeta.isEmpty) {
      setState(() => _bggDescriptionLoading = true);
    }
    var details = await BggService.getGameFullDetails(bggId);
    if (details == null || !details.containsKey('bgg_designers')) {
      details = await BggService.fetchUncachedGameDetails(bggId) ?? details;
    }
    if (!mounted) return;
    final short = cleanBggText(details?['bgg_short_description']?.toString());
    final long = cleanBggText(details?['bgg_description']?.toString());
    setState(() {
      if (short.isNotEmpty) _bggDescription = short;
      if (long.isNotEmpty) _bggLongDescription = long;
      _bggBestPlayers =
          _bggBestPlayers ?? parseBggBestPlayers(details?['bgg_best_players']);
      _bggAvgRating =
          _bggAvgRating ?? parseBggAvgRating(details?['bgg_avg_rating']);
      _bggDescriptionLoading = false;
    });
    await _persistBggExtrasToMetadata(details);
    if (details != null && !widget.readOnly) {
      await reconcileOpenedBoardgame(item: _item, details: details);
    }
  }

  Future<void> _persistBggExtrasToMetadata(
    Map<String, dynamic>? details,
  ) async {
    if (details == null || widget.readOnly) return;

    final meta = Map<String, dynamic>.from(_item.metadata ?? {});
    var dirty = false;
    for (final key in [
      'bgg_short_description',
      'bgg_description',
      'bgg_avg_rating',
      'bgg_best_players',
      'bgg_gallery_urls',
      'bgg_designers',
      'bgg_publishers',
    ]) {
      final v = details[key];
      if (v == null) continue;
      if (meta[key] == v) continue;
      meta[key] = v;
      dirty = true;
    }
    if (!dirty || !mounted) return;

    setState(() => _item = _item.copyWith(metadata: meta));
    try {
      await Supabase.instance.client
          .from('collection_items')
          .update({'metadata': meta})
          .eq('id', _item.id);
      InventoryService.patchRow(_item.id, (row) => row['metadata'] = meta);
      CollectionRefresh.instance.touch();
    } catch (_) {}
  }

  Future<void> _loadGroupMembership() async {
    final ids = await _itemGroupService.fetchGroupIdsForItem(_item.id);
    if (!mounted || ids.isEmpty) return;
    setState(() {
      _selectedGroupIds = ids.toSet();
      _syncGroupSelectionFromItem();
    });
  }

  /// Écrit tout de suite une saisie encore en debounce (retour / fermeture).
  void flushPendingSave() {
    final textPending = _saveDebounce.flush(() {});
    final qtyPending = _quantityDebounce.flush(() {});
    if (!textPending && !qtyPending) return;
    // `_save` lit les contrôleurs avant le premier await.
    unawaited(_enqueueSave());
  }

  @override
  void dispose() {
    flushPendingSave();
    _reviewController.dispose();
    _priceController.dispose();
    _gamesPlayedController.dispose();
    _valueNotesController.dispose();
    _soldToController.dispose();
    _soldPriceController.dispose();
    _tradedForController.dispose();
    _tradedWithController.dispose();
    _merchantController.dispose();
    super.dispose();
  }

  Future<void> _loadGroups() async {
    _groups = await GroupService().fetchMyGroups();
    if (mounted) setState(() {});
  }

  Future<Set<String>?> _pickGroups({Set<String>? initial}) async {
    if (_groups.isEmpty) return null;
    final selected = Set<String>.from(initial ?? _selectedGroupIds);
    var query = '';

    return showModalBottomSheet<Set<String>>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            final q = query.trim().toLowerCase();
            final filtered = q.isEmpty
                ? _groups
                : _groups
                    .where((g) => g.name.toLowerCase().contains(q))
                    .toList();
            final h = MediaQuery.sizeOf(ctx).height * 0.7;
            return SafeArea(
              child: SizedBox(
                height: h,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(8, 0, 8, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        child: Text(
                          'Partager avec un groupe',
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(fontWeight: FontWeight.bold),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                        child: TextField(
                          decoration: const InputDecoration(
                            prefixIcon: Icon(Icons.search_rounded),
                            hintText: 'Rechercher un groupe…',
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                          onChanged: (v) => setModalState(() => query = v),
                        ),
                      ),
                      if (selected.isEmpty)
                        const Padding(
                          padding: EdgeInsets.fromLTRB(16, 0, 16, 8),
                          child: Text(
                            'Aucun groupe → objet personnel',
                            style: TextStyle(fontSize: 13),
                          ),
                        ),
                      Expanded(
                        child: ListView(
                          children: filtered.map((g) {
                            return CheckboxListTile(
                              value: selected.contains(g.id),
                              onChanged: (v) {
                                setModalState(() {
                                  if (v == true) {
                                    selected.add(g.id);
                                  } else {
                                    selected.remove(g.id);
                                  }
                                });
                              },
                              title: GroupBadge.dropdownLabel(
                                name: g.name,
                                avatarUrl: g.avatarUrl,
                                accentColor: g.accentColor,
                                iconKey: g.iconKey,
                              ),
                            );
                          }).toList(),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                        child: FilledButton(
                          onPressed: () =>
                              Navigator.pop(ctx, Set<String>.from(selected)),
                          child: Text(
                            selected.isEmpty
                                ? 'Objet personnel'
                                : 'Valider (${selected.length})',
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _customize() async {
    final saved = await showItemCustomizeSheet(context, item: _item);
    if (saved == true) await _reloadItem();
  }

  Future<void> _editCardPhysicalLang() async {
    final current = CardPhysicalLang.normalize(
      _item.metadata?['card_lang']?.toString(),
    );
    final picked = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const ListTile(title: Text('Langue de la carte physique')),
            for (final lang in CardPhysicalLang.all)
              ListTile(
                title: Text(
                  '${CardPhysicalLang.shortLabel(lang)} · ${CardPhysicalLang.label(lang)}',
                ),
                trailing: current == lang ? const Icon(Icons.check) : null,
                onTap: () => Navigator.pop(ctx, lang),
              ),
          ],
        ),
      ),
    );
    if (picked == null || !mounted) return;
    final meta = Map<String, dynamic>.from(_item.metadata ?? {});
    meta['card_lang'] = picked;
    await _persistItemMetadata(meta);
  }

  Future<void> _reloadItem() async {
    final row = await Supabase.instance.client
        .from('collection_items')
        .select(SupabaseEmbeds.collectionItemDetail)
        .eq('id', _item.id)
        .single();
    if (mounted) {
      setState(() {
        final reloaded = CollectionItem.fromJson(row);
        final localOwned = ownedExpansionBggIds(_item.metadata);
        final remoteOwned = ownedExpansionBggIds(reloaded.metadata);
        if (localOwned.length < remoteOwned.length) {
          final meta = metadataWithOwnedExpansions(
            reloaded.metadata,
            localOwned,
          );
          _item = reloaded.copyWith(metadata: meta);
        } else {
          _item = reloaded;
        }
        _personalRulesEncoded = _item.personalRules ?? '';
        if (_item.isWishlist) {
          unawaited(_resolveOwnedQuantity());
        } else {
          _ownedDisplayQty = _item.quantity.clamp(0, 9999);
        }
        _syncGroupSelectionFromItem();
      });
    }
  }

  void _syncGroupSelectionFromItem() {
    _selectedGroupIds = {};
    if (_item.groupId != null) _selectedGroupIds.add(_item.groupId!);
    final extra = _item.metadata?['group_ids'];
    if (extra is List) {
      for (final id in extra) {
        if (id != null) _selectedGroupIds.add(id.toString());
      }
    }
    // Répare les anciennes lignes avec group_ids sans group_id en base.
    if (_item.groupId == null && _selectedGroupIds.isNotEmpty) {
      final first = _selectedGroupIds.first;
      _item = _item.copyWith(groupId: first, groupName: _groupNameById(first));
    }
  }

  Map<String, dynamic> _metadataWithGroups(List<String> groupIds) {
    final meta = Map<String, dynamic>.from(_item.metadata ?? {});
    if (groupIds.isNotEmpty) {
      meta['group_ids'] = groupIds;
    } else {
      meta.remove('group_ids');
    }
    return meta;
  }

  String? _groupNameById(String id) {
    for (final g in _groups) {
      if (g.id == id) return g.name;
    }
    return _item.groupName;
  }

  void _scheduleSave() {
    _saveDebounce.schedule(const Duration(milliseconds: 900), _save);
  }

  void _saveNow() {
    _saveDebounce.cancel();
    _enqueueSave();
  }

  Future<void> _enqueueSave() async {
    if (_saveInFlight) {
      _saveQueued = true;
      return;
    }
    _saveInFlight = true;
    try {
      do {
        _saveQueued = false;
        await _save();
      } while (_saveQueued);
    } finally {
      _saveInFlight = false;
    }
  }

  void _adjustQuantity(int delta) {
    final minQ = 0;
    final next = (_item.quantity + delta).clamp(minQ, 9999);
    if (next == _item.quantity) return;
    setState(() => _item = _item.copyWith(quantity: next));
    _quantityDebounce.schedule(const Duration(milliseconds: 300), _saveNow);
  }

  Future<void> _pickWarrantyEnd() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _warrantyEnd ?? now,
      firstDate: DateTime(now.year - 10),
      lastDate: DateTime(now.year + 15),
      helpText: 'Fin de garantie',
    );
    if (picked == null || !mounted) return;
    setState(() => _warrantyEnd = picked);
    _scheduleSave();
  }

  void _clearWarrantyEnd() {
    setState(() => _warrantyEnd = null);
    _scheduleSave();
  }

  /// Règles perso : une seule colonne écrite, l'erreur remonte à l'éditeur.
  Future<void> _savePersonalRules(String encoded) async {
    // Avant l'await : une sauvegarde de fiche concurrente doit les reprendre.
    _personalRulesEncoded = encoded;
    _item = _item.copyWith(personalRules: encoded);
    final value = encoded.isEmpty ? null : encoded;
    await Supabase.instance.client
        .from('collection_items')
        .update({'personal_rules': value}).eq('id', _item.id);
    InventoryService.patchRow(
      _item.id,
      (row) => row['personal_rules'] = value,
    );
    CollectionRefresh.instance.bump(category: _item.category.dbValue);
  }

  Future<void> _save() async {
    final price = double.tryParse(_priceController.text.replaceAll(',', '.'));
    final gamesPlayed = int.tryParse(_gamesPlayedController.text.trim());

    var meta = Map<String, dynamic>.from(_item.metadata ?? {});
    if (_item.category == CollectionCategory.tech) {
      final merchant = _merchantController.text.trim();
      if (merchant.isEmpty) {
        meta.remove('merchant');
      } else {
        meta['merchant'] = merchant;
      }
      if (_warrantyEnd != null) {
        final d = _warrantyEnd!;
        meta['warranty_end'] =
            '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
      } else {
        meta.remove('warranty_end');
      }
    }
    void setOrClear(String key, String value) {
      final t = value.trim();
      if (t.isEmpty) {
        meta.remove(key);
      } else {
        meta[key] = t;
      }
    }

    setOrClear('sold_to', _soldToController.text);
    setOrClear('sold_price', _soldPriceController.text);
    setOrClear('traded_for', _tradedForController.text);
    setOrClear('traded_with', _tradedWithController.text);
    setOrClear('value_notes', _valueNotesController.text);

    final groupIds = _selectedGroupIds.toList();
    _item = _item.copyWith(
      rating: _item.rating,
      review: _reviewController.text,
      purchasePrice: price,
      condition: _condition?.dbValue,
      gamesPlayed: gamesPlayed,
      personalRules: _personalRulesEncoded,
      quantity: _item.quantity,
      locationId: _item.locationId,
      locationUserId: _item.locationUserId,
      groupId: groupIds.isEmpty ? null : groupIds.first,
      groupName: groupIds.isEmpty ? null : _groupNameById(groupIds.first),
      metadata: meta,
      isWishlist: _item.isWishlist,
      clearPurchasePrice: _priceController.text.trim().isEmpty,
      clearGamesPlayed: _gamesPlayedController.text.trim().isEmpty,
      clearGroup: groupIds.isEmpty,
    );

    try {
      final whereabouts = buildWhereaboutsDbFields(_item, groupIds: groupIds);
      final payload = _item.toUpdateJson();
      var meta = Map<String, dynamic>.from(_item.metadata ?? {});
      meta = mergeMetadataPreservingHolder(
        meta,
        Map<String, dynamic>.from(whereabouts['metadata'] as Map),
      );
      meta = finalizeMetadataPayload(_item, meta);
      payload['metadata'] = meta;
      payload['location_user_id'] = whereabouts['location_user_id'];
      payload['group_id'] = groupIds.isEmpty ? null : groupIds.first;
      await Supabase.instance.client
          .from('collection_items')
          .update(payload)
          .eq('id', _item.id);
      await _itemGroupService.syncItemGroupsWithItem(_item, groupIds);
      await _reloadItem();
      CollectionRefresh.instance.bump();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erreur lors de la sauvegarde : $e')),
        );
      }
    }
  }

  Future<void> _promoteFromWishlist() async {
    if (!_item.isWishlist) return;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AddItemOptionsDialog(
        itemTitle: cleanDisplayText(_item.title),
        itemImageUrl: _item.imageUrl,
        defaultWishlist: false,
        onConfirm: (options) async {
          try {
            await promoteWishlistToCollection(
              _item,
              locationUserId: options.locationUserId,
              holderLabel: options.holderLabel,
              groupId: options.groupId,
              quantity: options.quantity,
            );
            if (dialogContext.mounted) Navigator.pop(dialogContext);
            if (!mounted) return;
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  '« ${cleanDisplayText(_item.title)} » est dans ta collection',
                ),
              ),
            );
            await _reloadItem();
            if (mounted && !_item.isWishlist && _ownedDisplayQty < 1) {
              setState(() => _ownedDisplayQty = 1);
            }
          } catch (e) {
            if (mounted) {
              ScaffoldMessenger.of(
                context,
              ).showSnackBar(SnackBar(content: Text('Erreur : $e')));
            }
          }
        },
      ),
    );
  }

  Future<void> _toggleFavoriteFromMenu() async {
    try {
      final updated = await toggleItemFavorite(_item);
      if (mounted) setState(() => _item = updated);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Impossible de mettre à jour le favori')),
        );
      }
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

  Widget _buildWishlistPurchaseBlock(bool ro) {
    final avg = marketPriceAvgFromMetadata(_item.metadata);
    final estimateLabel = marketEstimateLabel(_item.metadata) ??
        (avg != null && avg > 0
            ? 'Moyenne ≈ ${formatEuroChip(avg, compact: false)}'
            : null);
    final budget = double.tryParse(
      _priceController.text.replaceAll(',', '.').trim(),
    );
    final inBudget = isWithinBudget(_item.metadata, budget);
    final priority = _item.isFavorite;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: ro ? null : _toggleFavoriteFromMenu,
                icon: Icon(
                  priority ? Icons.favorite : Icons.favorite_border,
                  color: Colors.redAccent,
                  size: 18,
                ),
                label: Text(
                  priority ? 'Coup de cœur' : 'Coup de cœur',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  side: BorderSide(
                    color: priority ? Colors.redAccent : Colors.grey.shade400,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: FilledButton.icon(
                onPressed: ro ? null : _promoteFromWishlist,
                icon: const Icon(Icons.check_circle, size: 18),
                label: const Text(
                  'Ajouter à ma collection',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.green.shade700,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Card(
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Budget / Prix cible',
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                      ),
                    ),
                    if (inBudget)
                      Container(
                        key: const ValueKey('wishlist_in_budget'),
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
                const SizedBox(height: 6),
                Text(
                  estimateLabel ??
                      'Pas encore d’estimation — ouvre « Estimations du marché ».',
                  style: TextStyle(
                    color: estimateLabel != null
                        ? Theme.of(context).colorScheme.onSurface
                        : Colors.grey.shade700,
                    fontSize: 13,
                    fontWeight:
                        estimateLabel != null ? FontWeight.w700 : FontWeight.w400,
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _priceController,
                  readOnly: ro,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Prix cible (€)',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  onChanged: (_) {
                    setState(() {});
                    _scheduleSave();
                  },
                ),
                const SizedBox(height: 8),
                DetailBentoSubTile(
                  icon: Icons.storefront_outlined,
                  title: 'Vu à…',
                  subtitle: priceSightingsSummary(_item.metadata) ??
                      'Noter un prix vu · + ajouter',
                  accent: Colors.teal.shade600,
                  selected: _sightingsPanelOpen,
                  onTap: () => setState(
                    () => _sightingsPanelOpen = !_sightingsPanelOpen,
                  ),
                ),
                if (_sightingsPanelOpen) ...[
                  const SizedBox(height: 10),
                  WishlistSightingsPanel(
                    item: _item,
                    readOnly: ro,
                    onItemUpdated: (next) => setState(() => _item = next),
                  ),
                ],
                if (_item.category == CollectionCategory.boardgame) ...[
                  const SizedBox(height: 8),
                  DetailBentoSubTile(
                    icon: Icons.query_stats_rounded,
                    title: 'Estimations du marché',
                    subtitle: estimateLabel ?? 'Prix neuf, occasion et boutiques',
                    accent: Colors.teal,
                    selected: _marketPanelOpen,
                    onTap: () =>
                        setState(() => _marketPanelOpen = !_marketPanelOpen),
                  ),
                  if (_marketPanelOpen) ...[
                    const SizedBox(height: 10),
                    ItemMarketValuePanel(
                      item: _item,
                      readOnly: ro,
                      onItemUpdated: (next) => setState(
                        () => _item = _item.copyWith(metadata: next.metadata),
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
        ),
      ],
    );
  }

  Future<void> _lend() async {
    if (_item.isWishlist || _item.isSold || _ownedDisplayQty <= 0) return;
    if (!collectionItemIsPhysicalLendable(_item)) return;

    final result = await showLoanItemDialog(
      context: context,
      itemTitle: _item.title,
    );
    if (result == null || !mounted) return;

    try {
      final updated = result.profileId != null
          ? await _loanService.lendToFriend(
              itemId: _item.id,
              profileId: result.profileId!,
              displayName: result.displayName!,
            )
          : await _loanService.lendToExternal(
              itemId: _item.id,
              name: result.externalName!,
            );
      if (mounted) {
        setState(() => _item = updated);
        unawaited(
          CollectionChangeHistoryService.instance.recordLoan(
            item: updated,
            borrower: updated.loaneeDisplayName,
          ),
        );
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Prêté à ${updated.loaneeDisplayName}')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Erreur : $e')));
      }
    }
  }

  Future<void> _returnLoan() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Objet rendu ?'),
        content: Text('Confirmer que « ${_item.title} » est de retour ?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Marquer rendu'),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return;

    try {
      final updated = await _loanService.returnItem(_item.id);
      if (mounted) {
        setState(() => _item = updated);
        unawaited(
          CollectionChangeHistoryService.instance.recordReturn(item: updated),
        );
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Prêt clôturé')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Erreur : $e')));
      }
    }
  }

  String? _loanSinceLabel() {
    final at = _item.loanedAt;
    if (at == null) return null;
    final d = at.toLocal();
    return 'Depuis le ${d.day.toString().padLeft(2, '0')}/'
        '${d.month.toString().padLeft(2, '0')}/${d.year}';
  }

  Future<void> _delete() async {
    final uid = Supabase.instance.client.auth.currentUser?.id;
    if (_item.isGroupOwned) {
      final isOwner = _item.addedBy == uid;
      if (isOwner) {
        final choice = await showDialog<String>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Retirer du groupe ?'),
            content: Text(
              '« ${_item.title} » est dans « ${_item.groupName ?? 'ce groupe'} ».\n\n'
              'Les autres membres pourront choisir de le garder dans leur collection.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Annuler'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(ctx, 'keep'),
                child: const Text('Retirer du groupe (garder chez moi)'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(ctx, 'delete'),
                style: TextButton.styleFrom(foregroundColor: Colors.red),
                child: const Text('Supprimer définitivement'),
              ),
            ],
          ),
        );
        if (choice == null || !mounted) return;
        await GroupService().removeItemFromGroup(
          itemId: _item.id,
          keepForCaller: choice == 'keep',
        );
        if (choice == 'delete') {
          await BoardgameShelfSyncService.instance.purgeItemId(_item.id);
        }
      } else {
        final ok = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Retirer du groupe ?'),
            content: Text(
              '« ${_item.title} » reviendra dans la collection perso du propriétaire. '
              'Les autres membres pourront aussi choisir de le garder chez eux.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Annuler'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Retirer'),
              ),
            ],
          ),
        );
        if (ok != true || !mounted) return;
        await GroupService().removeItemFromGroup(
          itemId: _item.id,
          keepForCaller: true,
        );
      }
      CollectionRefresh.instance.bump();
      if (mounted) Navigator.pop(context);
      return;
    }

    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Supprimer ?'),
        content: Text('« ${_item.title} » sera retiré de la collection.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Annuler'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('Supprimer'),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return;

    await CollectionChangeHistoryService.instance.recordDeleted(_item);
    if (_item.category == CollectionCategory.boardgame) {
      await GlobalPlayHistoryService().archivePlaysFromDeletedItem(_item);
    }

    await Supabase.instance.client
        .from('collection_items')
        .delete()
        .eq('id', _item.id);
    await BoardgameShelfSyncService.instance.purgeItemId(_item.id);
    CollectionRefresh.instance.bump();
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final metadataRows = CategoryMetadata.detailRows(_item);
    final isBoardgame = _item.category == CollectionCategory.boardgame;
    final isBook = _item.category == CollectionCategory.book;
    final isCard = _item.category == CollectionCategory.card;
    final isTech = _item.category == CollectionCategory.tech;
    final isVideogame = _item.category == CollectionCategory.videogame;
    final isMovie = _item.category == CollectionCategory.movie;
    final isLego = _item.category == CollectionCategory.lego;
    final isMiniature = _item.category == CollectionCategory.miniature;
    final isSneaker = _item.category == CollectionCategory.sneaker;
    final isSpirit = _item.category == CollectionCategory.spirit;
    final cardSetName = _item.metadata?['set_name']?.toString().trim();
    final canOpenSet =
        isCard &&
        _item.cardSubcategory?.hasSetBrowser == true &&
        (_item.metadata?['set_id']?.toString().trim().isNotEmpty ?? false);
    final ro = widget.readOnly;
    final isWishlist = _item.isWishlist;
    final ownedQty = _ownedDisplayQty;

    final expansionOf = boardgameExpansionOfLabel(_item);

    return PopScope(
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) flushPendingSave();
      },
      child: Scaffold(
      appBar: AppAppBar(
        title: cleanDisplayText(_item.title),
        showBackButton: true,
        actions: [
          if (!ro && isBook && _item.volumeId == null)
            IconButton(
              icon: const Icon(Icons.link),
              tooltip: 'Rattacher à une série',
              onPressed: () async {
                final sub = BookSubcategory.fromDbValue(_item.subcategory);
                final ok = await showAssignBookToSeriesSheet(
                  context,
                  item: _item,
                  subcategory: sub,
                );
                if (ok == true) _reloadItem();
              },
            ),
          if (!ro)
            PopupMenuButton<_ItemMenuAction>(
              tooltip: 'Actions',
              icon: const Icon(Icons.more_vert_rounded),
              onSelected: (action) async {
                switch (action) {
                  case _ItemMenuAction.favorite:
                    await _toggleFavoriteFromMenu();
                  case _ItemMenuAction.pantheon:
                    await _offerPantheonSlot();
                  case _ItemMenuAction.recommend:
                    if (!mounted) return;
                    await RecommendToFriendButton.openFor(context, _item);
                  case _ItemMenuAction.location:
                    if (!mounted) return;
                    await _lend();
                  case _ItemMenuAction.customize:
                    await _customize();
                  case _ItemMenuAction.delete:
                    await _delete();
                }
              },
              itemBuilder: (ctx) => [
                PopupMenuItem(
                  value: _ItemMenuAction.favorite,
                  child: ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(
                      _item.isFavorite
                          ? Icons.favorite
                          : Icons.favorite_border,
                      color: Colors.pinkAccent,
                    ),
                    title: Text(
                      isWishlist
                          ? (_item.isFavorite
                              ? 'Retirer la priorité'
                              : 'Priorité / Coup de cœur')
                          : (_item.isFavorite
                              ? 'Retirer des favoris'
                              : 'Ajouter aux favoris'),
                    ),
                  ),
                ),
                if (!isWishlist)
                  const PopupMenuItem(
                    value: _ItemMenuAction.pantheon,
                    child: ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(Icons.emoji_events_outlined),
                      title: Text('Ajouter au Panthéon'),
                    ),
                  ),
                if (Supabase.instance.client.auth.currentUser != null)
                  const PopupMenuItem(
                    value: _ItemMenuAction.recommend,
                    child: ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(Icons.chat_bubble_outline),
                      title: Text('Recommander à un ami'),
                    ),
                  ),
                if (!isWishlist)
                  const PopupMenuItem(
                    value: _ItemMenuAction.location,
                    child: ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(Icons.place_outlined),
                      title: Text('Localisation / Prêter'),
                    ),
                  ),
                const PopupMenuItem(
                  value: _ItemMenuAction.customize,
                  child: ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(Icons.edit_outlined),
                    title: Text('Renommer / changer l\'image'),
                  ),
                ),
                const PopupMenuDivider(),
                PopupMenuItem(
                  value: _ItemMenuAction.delete,
                  child: ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(Icons.delete_outline, color: Colors.red.shade700),
                    title: Text(
                      'Supprimer l\'objet',
                      style: TextStyle(color: Colors.red.shade700),
                    ),
                  ),
                ),
              ],
            ),
        ],
      ),
      body: CustomScrollView(
        slivers: [
          if (!isBoardgame)
            SliverAppBar(
              expandedHeight:
                  _item.category == CollectionCategory.media ? 300 : 280,
              pinned: true,
              automaticallyImplyLeading: false,
              flexibleSpace: FlexibleSpaceBar(
                background: _item.category == CollectionCategory.media
                    ? MediaSleeveHeader(
                        imageUrl: _item.imageUrl,
                        title: _item.title,
                        accent: _item.category.color,
                        heroTag: collectionCoverHeroTag(_item.id),
                        format: MediaFormat.fromDbValue(
                          _item.metadata?['format']?.toString(),
                        ),
                        onCoverTap: _item.imageUrl != null
                            ? () => showCoverPreview(
                                  context,
                                  imageUrl: _item.imageUrl,
                                  title: _item.title,
                                )
                            : null,
                      )
                    : Stack(
                        fit: StackFit.expand,
                        children: [
                          GestureDetector(
                            onTap: _item.imageUrl != null
                                ? () => showCoverPreview(
                                    context,
                                    imageUrl: _item.imageUrl,
                                    title: _item.title,
                                    bookCover: isBook,
                                  )
                                : null,
                            child: _item.imageUrl != null
                                ? Hero(
                                    tag: collectionCoverHeroTag(_item.id),
                                    child: SizedBox.expand(
                                      child: CollectionCoverImage(
                                        url: _item.imageUrl!,
                                        height: 280,
                                        bookCover: isBook,
                                        boxedCover: isBook || isCard,
                                        largeSource: true,
                                        fit: BoxFit.contain,
                                      ),
                                    ),
                                  )
                                : Container(color: _item.category.color),
                          ),
                          const DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [Colors.transparent, Colors.black54],
                              ),
                            ),
                          ),
                        ],
                      ),
              ),
            ),
          SliverList(
            delegate: SliverChildListDelegate([
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 100),
                child: BoardgameDetailWidthLimiter(
                  child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (isBoardgame) ...[
                      BoardgameDetailCompactHeader(
                        item: _item,
                        expansionOfLabel: expansionOf,
                        belowTitle: _bggShortHook(),
                      ),
                      if (_bggDescExpanded) _bggLongBody(),
                      const SizedBox(height: 16),
                    ],
                    if (!ro && isBoardgame && !_item.isWishlist)
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton.icon(
                          onPressed: _offerPantheonSlot,
                          icon: const Icon(Icons.emoji_events_outlined),
                          label: const Text('Ajouter au Panthéon'),
                        ),
                      ),
                    if (ro && widget.friendUsername != null) ...[
                      FriendItemActions(
                        item: _item,
                        friendUsername: widget.friendUsername!,
                        overlap: widget.friendOverlap,
                      ),
                      const SizedBox(height: 12),
                    ] else if (ro) ...[
                      Text(
                        'Lecture seule',
                        style: TextStyle(
                          fontSize: 12,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 8),
                    ],
                    if (!isBoardgame) ...[
                      Text(
                        _item.title,
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          height: 1.25,
                        ),
                      ),
                      if (_item.category == CollectionCategory.media) ...[
                        Builder(
                          builder: (context) {
                            final artist = cleanDiscogsArtistName(
                              _item.metadata?['artist']?.toString() ?? '',
                            );
                            if (artist.isEmpty) {
                              return const SizedBox(height: 8);
                            }
                            return Padding(
                              padding: const EdgeInsets.only(top: 4, bottom: 8),
                              child: Text(
                                artist,
                                style: Theme.of(context)
                                    .textTheme
                                    .titleSmall
                                    ?.copyWith(
                                      fontWeight: FontWeight.w600,
                                      color: Theme.of(context)
                                          .colorScheme
                                          .onSurface
                                          .withValues(alpha: 0.85),
                                    ),
                              ),
                            );
                          },
                        ),
                        MediaTracklistPanel(
                          discogsReleaseId: _item
                              .metadata?['discogs_release_id']
                              ?.toString(),
                          discogsMasterId: _item
                              .metadata?['discogs_master_id']
                              ?.toString(),
                          initiallyExpanded: true,
                          compactHeader: true,
                          readOnly: ro,
                          metadata: _item.metadata,
                          onMetadataChanged: ro
                              ? null
                              : (meta) {
                                  setState(
                                    () =>
                                        _item = _item.copyWith(metadata: meta),
                                  );
                                  _saveNow();
                                },
                        ),
                        const SizedBox(height: 12),
                      ] else
                        const SizedBox(height: 12),
                    ],
                    if (!ro &&
                        isBoardgame &&
                        _item.isExpansion &&
                        expansionOf != null) ...[
                      Card(
                        color: Colors.orange.shade50,
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                'Extension pour $expansionOf',
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  color: Colors.orange.shade900,
                                ),
                              ),
                              const SizedBox(height: 8),
                              FilledButton.icon(
                                onPressed: () async {
                                  final base =
                                      await promoteOrphanExpansionToBase(
                                        orphanExpansion: _item,
                                      );
                                  if (!mounted || base == null) return;
                                  if (!context.mounted) return;
                                  Navigator.pushReplacement(
                                    context,
                                    MaterialPageRoute(
                                      builder: (ctx) =>
                                          ItemDetailScreen(item: base),
                                    ),
                                  );
                                },
                                icon: const Icon(Icons.link),
                                label: const Text(
                                  'Ajouter / lier le jeu de base',
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                    if (!ro && isWishlist) ...[
                      _buildWishlistPurchaseBlock(ro),
                      const SizedBox(height: 16),
                      if (_item.category == CollectionCategory.videogame ||
                          _item.category == CollectionCategory.movie)
                        MediaFriendsWhoHave(item: _item)
                      else
                        WishlistFriendsBento(item: _item),
                      const SizedBox(height: 16),
                    ],
                    if (!ro &&
                        !isWishlist &&
                        (_item.category == CollectionCategory.videogame ||
                            _item.category == CollectionCategory.movie))
                      MediaFriendsWhoHave(item: _item),
                    if (!isBoardgame)
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          Chip(
                            avatar: Icon(_item.category.icon, size: 18),
                            label: Text(_item.category.label),
                          ),
                          if (_item.bookSubcategory != null)
                            Chip(label: Text(_item.bookSubcategory!.label)),
                          if (_item.cardSubcategory != null)
                            Chip(label: Text(_item.cardSubcategory!.label)),
                          if (isCard)
                            ActionChip(
                              label: Text(
                                CardPhysicalLang.shortLabel(
                                      _item.metadata?['card_lang']?.toString(),
                                    ).isEmpty
                                    ? 'Langue'
                                    : CardPhysicalLang.shortLabel(
                                        _item.metadata?['card_lang']?.toString(),
                                      ),
                              ),
                              onPressed: ro ? null : _editCardPhysicalLang,
                            ),
                          if (isBook && _item.isRead)
                            const Chip(
                              avatar: Icon(Icons.menu_book, size: 16),
                              label: Text('Lu'),
                            ),
                          if (isVideogame &&
                              (_item.metadata?['platform']
                                      ?.toString()
                                      .trim()
                                      .isNotEmpty ??
                                  false))
                            Chip(
                              avatar: const Icon(Icons.sports_esports, size: 16),
                              label: Text(
                                _item.metadata!['platform'].toString(),
                              ),
                            ),
                          if (_item.category == CollectionCategory.movie)
                            Chip(
                              avatar: const Icon(Icons.movie_filter, size: 16),
                              label: Text(
                                MoviePhysicalFormat.fromDbValue(
                                  _item.metadata?['physical_format']
                                      ?.toString(),
                                ).label,
                              ),
                            ),
                          if (_item.category == CollectionCategory.media)
                            Builder(
                              builder: (context) {
                                final fmt = MediaFormat.fromDbValue(
                                  _item.metadata?['format']?.toString(),
                                );
                                return Chip(
                                  avatar: Icon(fmt.icon, size: 16, color: fmt.color),
                                  label: Text(fmt.label),
                                  side: BorderSide(
                                    color: fmt.color.withValues(alpha: 0.45),
                                  ),
                                );
                              },
                            ),
                        ],
                      ),
                    if (!isWishlist)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            if (_item.createdAtLabel != null ||
                                _item.addedByUsername != null)
                              Expanded(
                                child: Text(
                                  [
                                    if (_item.createdAtLabel != null)
                                      _item.createdAtLabel!,
                                    if (_item.addedByUsername != null)
                                      'Ajouté par ${_item.addedByUsername}',
                                  ].join(' · '),
                                  style: TextStyle(
                                    fontSize: 13,
                                    color: Colors.grey.shade600,
                                  ),
                                ),
                              ),
                            Flexible(
                              child: Text(
                                _ownedQtyLabel(ownedQty),
                                textAlign: TextAlign.end,
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            if (!ro) ...[
                              IconButton(
                                visualDensity: VisualDensity.compact,
                                onPressed: _item.quantity > 0
                                    ? () => _adjustQuantity(-1)
                                    : null,
                                icon: const Icon(Icons.remove, size: 20),
                              ),
                              IconButton(
                                visualDensity: VisualDensity.compact,
                                onPressed: () => _adjustQuantity(1),
                                icon: const Icon(Icons.add, size: 20),
                              ),
                            ],
                          ],
                        ),
                      ),
                    if (!isBoardgame &&
                        !isWishlist &&
                        !isCard &&
                        _item.category != CollectionCategory.media) ...[
                      const SizedBox(height: 12),
                      CollapsibleSection(
                        title: 'Tags',
                        accentColor: _item.category.color,
                        child: ItemTagsEditor(
                          itemId: _item.id,
                          initialTags: _item.tags,
                          readOnly: ro,
                        ),
                      ),
                    ],
                    if (canOpenSet) ...[
                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          onPressed: () => openCardSetCatalog(context, _item),
                          icon: const Icon(Icons.layers_outlined),
                          label: Text(
                            cardSetName != null && cardSetName.isNotEmpty
                                ? 'Voir la série $cardSetName'
                                : 'Voir la série',
                          ),
                        ),
                      ),
                    ],
                    if (isBoardgame) ...[
                      const SizedBox(height: 8),
                      _buildBggDescriptionSection(),
                    ],
                    const SizedBox(height: 16),
                    _buildInformationsSection(
                      isBoardgame: isBoardgame,
                      metadataRows: metadataRows,
                    ),
                    if (isBoardgame && !isWishlist) ...[
                      const SizedBox(height: 12),
                      DetailBentoTile(
                        icon: Icons.history_edu_outlined,
                        title: 'Parties et classements',
                        subtitle: _boardgameHistoriqueSubtitle(),
                        accent: Colors.orange.shade800,
                        expanded: _expandedBento == 'plays',
                        onTap: () => setState(
                          () => _expandedBento =
                              _expandedBento == 'plays' ? null : 'plays',
                        ),
                        child: BoardgamePlaySectionsPanel(
                          item: _item,
                          readOnly: ro,
                          onMetadataChanged: _onBoardgamePlaysMetadataChanged,
                        ),
                      ),
                      const SizedBox(height: 12),
                      DetailBentoTile(
                        icon: Icons.star_outline,
                        title: 'Notes et avis',
                        subtitle: _boardgameNotesBentoSubtitle(),
                        accent: _item.category.color,
                        expanded: _expandedBento == 'rating',
                        onTap: () => setState(
                          () => _expandedBento =
                              _expandedBento == 'rating' ? null : 'rating',
                        ),
                        child: _buildNotesAndReviewsPanel(
                          ro,
                          showCommunityRating: true,
                        ),
                      ),
                      if (BoardgameExpansionService.itemActsAsBase(_item)) ...[
                        const SizedBox(height: 12),
                        DetailBentoTile(
                          icon: Icons.extension_outlined,
                          title: 'Extensions',
                          subtitle: _boardgameExtensionsSubtitle(),
                          accent: _item.category.color,
                          expanded: _expandedBento == 'extensions',
                          onTap: () => setState(
                            () => _expandedBento =
                                _expandedBento == 'extensions'
                                    ? null
                                    : 'extensions',
                          ),
                          child: BoardgameExpansionsSection(
                            item: _item,
                            readOnly: ro,
                            onItemUpdated: (updated) =>
                                setState(() => _item = updated),
                          ),
                        ),
                      ],
                      const SizedBox(height: 12),
                      DetailBentoTile(
                        icon: Icons.share_location_outlined,
                        title: 'Localisation et partages',
                        subtitle: _boardgameLocationShareSubtitle(),
                        accent: _item.category.color,
                        expanded: _expandedBento == 'share',
                        onTap: () => setState(
                          () => _expandedBento =
                              _expandedBento == 'share' ? null : 'share',
                        ),
                        child: _buildShareGroupsPanel(ro),
                      ),
                      const SizedBox(height: 12),
                      BoardgameRulesBento(
                        item: _item,
                        readOnly: ro,
                        expanded: _expandedBento == 'rules',
                        onToggle: () => setState(
                          () => _expandedBento =
                              _expandedBento == 'rules' ? null : 'rules',
                        ),
                        onSavePersonalRules: _savePersonalRules,
                      ),
                      const SizedBox(height: 12),
                      DetailBentoTile(
                        icon: Icons.payments_outlined,
                        title: 'Valeur',
                        subtitle: _boardgamePrixSubtitle(),
                        accent: _item.category.color,
                        expanded: _expandedBento == 'price',
                        onTap: () => setState(
                          () => _expandedBento =
                              _expandedBento == 'price' ? null : 'price',
                        ),
                        child: _buildBoardgamePrixObsPanel(ro),
                      ),
                      if (!ro && ownedQty > 0) ...[
                        const SizedBox(height: 12),
                        DetailBentoTile(
                          icon: Icons.sell_outlined,
                          title: 'Doubles et ventes',
                          subtitle: _saleDispositionSubtitle(
                            includeCopyCount: true,
                          ),
                          accent: _item.category.color,
                          expanded: _expandedBento == 'sale',
                          onTap: () => setState(
                            () => _expandedBento =
                                _expandedBento == 'sale' ? null : 'sale',
                          ),
                          child: _buildDoublesSalePanel(ro, isBoardgame),
                        ),
                      ],
                    ],
                    if (!isWishlist && !isBoardgame) ...[
                      const SizedBox(height: 12),
                      DetailBentoTile(
                        icon: Icons.group_outlined,
                        title: 'Partage & groupes',
                        subtitle: _shareGroupsSubtitle(),
                        accent: _item.category.color,
                        expanded: _expandedBento == 'share',
                        onTap: () => setState(
                          () => _expandedBento =
                              _expandedBento == 'share' ? null : 'share',
                        ),
                        child: _buildShareGroupsPanel(ro),
                      ),
                    ],
                    if (isBook && !_item.isWishlist && !_item.isSold) ...[
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Lu'),
                        value: _item.isRead,
                        onChanged: ro
                            ? null
                            : (v) {
                                setState(
                                  () => _item = _item.copyWith(isRead: v),
                                );
                                _saveNow();
                              },
                      ),
                    ],
                    if (isVideogame && !_item.isSold) ...[
                      CollapsibleSection(
                        title: 'Jeu & progression',
                        accentColor: _item.category.color,
                        child: VideogameDetailSection(
                          metadata: _item.metadata,
                          readOnly: ro,
                          onMetadataChanged: (meta) {
                            setState(() => _item = _item.copyWith(metadata: meta));
                            _saveNow();
                          },
                        ),
                      ),
                    ],
                    if (!isWishlist && isMovie) ...[
                      const SizedBox(height: 12),
                      DetailBentoTile(
                        icon: Icons.visibility_outlined,
                        title: 'Visionnage',
                        subtitle: MovieWatchStatus.fromDbValue(
                          _item.metadata?['watch_status']?.toString(),
                        ).label,
                        accent: CollectionCategory.movie.color,
                        expanded: _expandedBento == 'watch',
                        onTap: () => setState(
                          () => _expandedBento =
                              _expandedBento == 'watch' ? null : 'watch',
                        ),
                        child: _buildMovieWatchPanel(ro),
                      ),
                    ],
                    if (!(isBoardgame && !isWishlist)) ...[
                      const SizedBox(height: 12),
                      DetailBentoTile(
                        icon: Icons.star_outline,
                        title: 'Ma note & avis',
                        subtitle: _ratingBentoSubtitle(),
                        accent: _item.category.color,
                        expanded: _expandedBento == 'rating',
                        onTap: () => setState(
                          () => _expandedBento =
                              _expandedBento == 'rating' ? null : 'rating',
                        ),
                        child: _buildNotesAndReviewsPanel(
                          ro,
                          showCommunityRating: isBoardgame,
                        ),
                      ),
                    ],
                    if (_item.category == CollectionCategory.media &&
                        !isWishlist) ...[
                      const SizedBox(height: 12),
                      DetailBentoTile(
                        icon: Icons.headphones_rounded,
                        title: 'Écoutes',
                        subtitle: mediaListenSubtitle(_item.metadata),
                        accent: Colors.teal.shade600,
                        expanded: _expandedBento == 'listens',
                        onTap: () => setState(
                          () => _expandedBento =
                              _expandedBento == 'listens' ? null : 'listens',
                        ),
                        child: MediaListenPanel(
                          metadata: _item.metadata,
                          readOnly: ro,
                          onChanged: (meta) {
                            setState(
                              () => _item = _item.copyWith(metadata: meta),
                            );
                            _saveNow();
                          },
                        ),
                      ),
                      const SizedBox(height: 12),
                      DetailBentoTile(
                        icon: Icons.trending_up,
                        title: 'Valeur du marché',
                        subtitle: 'Argus Discogs',
                        accent: Colors.teal.shade700,
                        expanded: _expandedBento == 'discogs_market',
                        onTap: () => setState(
                          () => _expandedBento = _expandedBento ==
                                  'discogs_market'
                              ? null
                              : 'discogs_market',
                        ),
                        child: DiscogsMarketValueCard(
                          releaseId: _item.metadata?['discogs_release_id']
                              ?.toString(),
                          artist: cleanDiscogsArtistName(
                            _item.metadata?['artist']?.toString() ?? '',
                          ),
                          albumTitle: _item.title,
                          formatDb: _item.metadata?['format']?.toString(),
                          embedded: true,
                        ),
                      ),
                    ],
                    if (_item.category == CollectionCategory.restaurant &&
                        !ro) ...[
                      const Divider(height: 28),
                      RestaurantVisitsPanel(item: _item),
                    ],
                    if (!ro &&
                        !isWishlist &&
                        !_item.isGroupOwned &&
                        _item.category == CollectionCategory.media) ...[
                      const SizedBox(height: 12),
                      DetailBentoTile(
                        icon: Icons.handshake_outlined,
                        title: 'Prêt',
                        subtitle: _item.isOnLoan
                            ? 'Prêté à ${_item.loaneeDisplayName}'
                            : (ownedQty > 0 && !_item.isSold
                                ? 'Dans ta collection'
                                : 'Indisponible'),
                        accent: Colors.teal.shade700,
                        expanded: _expandedBento == 'loan',
                        onTap: () => setState(
                          () => _expandedBento =
                              _expandedBento == 'loan' ? null : 'loan',
                        ),
                        child: _buildMediaLoanPanel(ro, ownedQty),
                      ),
                    ] else if (!ro && !isWishlist && !_item.isGroupOwned) ...[
                      const Divider(height: 28),
                      _buildSectionTitle('Prêt'),
                      if (!collectionItemIsPhysicalLendable(_item) &&
                          !_item.isOnLoan)
                        Text(
                          'Les copies numériques ne se prêtent pas.',
                          style: TextStyle(
                            fontSize: 13,
                            color: Colors.grey.shade600,
                          ),
                        )
                      else if (_item.isOnLoan) ...[
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: Icon(
                            Icons.handshake,
                            color: Colors.blue.shade700,
                          ),
                          title: Text('Prêté à ${_item.loaneeDisplayName}'),
                          subtitle: Text(
                            [
                              if (_loanSinceLabel() != null) _loanSinceLabel()!,
                              if (_item.loanedToId != null) 'Ami sur l\'app',
                              if (_item.loanedToId == null) 'Hors app',
                            ].join(' · '),
                          ),
                        ),
                        OutlinedButton.icon(
                          onPressed: _returnLoan,
                          icon: const Icon(Icons.undo),
                          label: const Text('Marquer comme rendu'),
                        ),
                      ] else if (!_item.isSold && ownedQty > 0)
                        FilledButton.icon(
                          onPressed: _lend,
                          icon: const Icon(Icons.handshake_outlined),
                          label: const Text('Prêter cet objet'),
                        )
                      else
                        Text(
                          ownedQty == 0
                              ? 'Tu ne peux pas prêter un objet que tu ne possèdes pas.'
                              : 'Les objets vendus ne peuvent pas être prêtés.',
                          style: TextStyle(
                            fontSize: 13,
                            color: Colors.grey.shade600,
                          ),
                        ),
                    ],
                    if (!ro && !isWishlist && ownedQty > 0 && !isBoardgame) ...[
                      const SizedBox(height: 12),
                      DetailBentoTile(
                        icon: Icons.sell_outlined,
                        title: 'Doubles & vente',
                        subtitle: _saleDispositionSubtitle(),
                        accent: _item.category.color,
                        expanded: _expandedBento == 'sale',
                        onTap: () => setState(
                          () => _expandedBento =
                              _expandedBento == 'sale' ? null : 'sale',
                        ),
                        child: _buildDoublesSalePanel(ro, isBoardgame),
                      ),
                    ],
                    if (!isWishlist && isLego) ...[
                      const SizedBox(height: 12),
                      DetailBentoTile(
                        icon: Icons.handyman_outlined,
                        title: 'Montage',
                        subtitle: legoBuildLabel(_item.metadata),
                        accent: Colors.red.shade700,
                        expanded: _expandedBento == 'lego_build',
                        onTap: () => setState(
                          () => _expandedBento =
                              _expandedBento == 'lego_build' ? null : 'lego_build',
                        ),
                        child: _buildLegoBuildPanel(ro),
                      ),
                    ],
                    if (!isWishlist && isMiniature) ...[
                      const SizedBox(height: 12),
                      DetailBentoTile(
                        icon: Icons.brush_outlined,
                        title: 'Peinture',
                        subtitle: PaintStatus.fromDbValue(
                          _item.metadata?['paint_status']?.toString(),
                        ).label,
                        accent: CollectionCategory.miniature.color,
                        expanded: _expandedBento == 'paint',
                        onTap: () => setState(
                          () => _expandedBento =
                              _expandedBento == 'paint' ? null : 'paint',
                        ),
                        child: _buildMiniaturePaintPanel(ro),
                      ),
                    ],
                    if (!isWishlist && isSneaker) ...[
                      const SizedBox(height: 12),
                      DetailBentoTile(
                        icon: Icons.directions_walk_outlined,
                        title: 'Usure',
                        subtitle: SneakerWear.fromDbValue(
                          _item.metadata?['wear']?.toString(),
                        ).label,
                        accent: CollectionCategory.sneaker.color,
                        expanded: _expandedBento == 'wear',
                        onTap: () => setState(
                          () => _expandedBento =
                              _expandedBento == 'wear' ? null : 'wear',
                        ),
                        child: _buildSneakerWearPanel(ro),
                      ),
                    ],
                    if (!isWishlist && isSpirit) ...[
                      const SizedBox(height: 12),
                      DetailBentoTile(
                        icon: Icons.local_bar_outlined,
                        title: 'Dégustation',
                        subtitle: _spiritTastingSubtitle(),
                        accent: CollectionCategory.spirit.color,
                        expanded: _expandedBento == 'tasting',
                        onTap: () => setState(
                          () => _expandedBento =
                              _expandedBento == 'tasting' ? null : 'tasting',
                        ),
                        child: _buildSpiritTastingPanel(ro),
                      ),
                    ],
                    if ((!isWishlist || isTech) && !isBoardgame) ...[
                      const SizedBox(height: 12),
                      DetailBentoTile(
                        icon: Icons.payments_outlined,
                        title: isTech ? 'Budget & garantie' : 'Valeur & état',
                        subtitle: _valueConditionSubtitle(isTech: isTech),
                        accent: _item.category.color,
                        expanded: _expandedBento == 'value',
                        onTap: () => setState(
                          () => _expandedBento =
                              _expandedBento == 'value' ? null : 'value',
                        ),
                        child: Column(
                          children: [
                            if (isTech && _warrantyEnd != null) ...[
                              _buildWarrantyAlert(),
                              const SizedBox(height: 12),
                            ],
                            TextField(
                              controller: _priceController,
                              readOnly: ro,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                    decimal: true,
                                  ),
                              decoration: InputDecoration(
                                labelText: isTech
                                    ? 'Prix d\'achat (€)'
                                    : 'Prix d\'achat (€)',
                                border: const OutlineInputBorder(),
                              ),
                            ),
                            if (isTech) ...[
                              const SizedBox(height: 12),
                              TextField(
                                controller: _merchantController,
                                readOnly: ro,
                                decoration: const InputDecoration(
                                  labelText: 'Marchand',
                                  hintText: 'LDLC, Amazon, Fnac…',
                                  border: OutlineInputBorder(),
                                ),
                              ),
                              const SizedBox(height: 12),
                              ListTile(
                                contentPadding: EdgeInsets.zero,
                                title: const Text('Fin de garantie'),
                                subtitle: Text(
                                  _warrantyEnd == null
                                      ? 'Non renseignée'
                                      : warrantySubtitle(
                                              '${_warrantyEnd!.year}-${_warrantyEnd!.month.toString().padLeft(2, '0')}-${_warrantyEnd!.day.toString().padLeft(2, '0')}',
                                            ) ??
                                            'Date invalide',
                                ),
                                trailing: ro
                                    ? null
                                    : Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          if (_warrantyEnd != null)
                                            IconButton(
                                              tooltip: 'Effacer',
                                              onPressed: _clearWarrantyEnd,
                                              icon: const Icon(Icons.clear),
                                            ),
                                          IconButton(
                                            tooltip: 'Choisir une date',
                                            onPressed: _pickWarrantyEnd,
                                            icon: const Icon(Icons.event),
                                          ),
                                        ],
                                      ),
                              ),
                            ],
                            const SizedBox(height: 12),
                            DropdownButtonFormField<ItemCondition?>(
                              initialValue: _condition,
                              decoration: const InputDecoration(
                                labelText: 'État',
                                border: OutlineInputBorder(),
                              ),
                              items: [
                                const DropdownMenuItem<ItemCondition?>(
                                  value: null,
                                  child: Text('— Non renseigné —'),
                                ),
                                ...ItemCondition.values.map(
                                  (c) => DropdownMenuItem(
                                    value: c,
                                    child: Text(c.label),
                                  ),
                                ),
                              ],
                              onChanged: ro
                                  ? null
                                  : (val) {
                                      setState(() => _condition = val);
                                      _scheduleSave();
                                    },
                            ),
                            if (!isWishlist) ...[
                              const SizedBox(height: 12),
                              DetailBentoSubTile(
                                icon: Icons.storefront_outlined,
                                title: 'Vu à…',
                                subtitle: priceSightingsSummary(_item.metadata) ??
                                    'Noter un prix vu pour revente · + ajouter',
                                accent: Colors.teal.shade600,
                                selected: _sightingsPanelOpen,
                                onTap: () => setState(
                                  () => _sightingsPanelOpen =
                                      !_sightingsPanelOpen,
                                ),
                              ),
                              if (_sightingsPanelOpen) ...[
                                const SizedBox(height: 10),
                                WishlistSightingsPanel(
                                  item: _item,
                                  readOnly: ro,
                                  onItemUpdated: (next) =>
                                      setState(() => _item = next),
                                ),
                              ],
                            ],
                          ],
                        ),
                      ),
                    ],
                    if (!isBoardgame || isWishlist) ...[
                      const Divider(height: 28),
                      _buildSectionTitle('Notes'),
                      TextField(
                        controller: _valueNotesController,
                        readOnly: ro,
                        maxLines: 4,
                        decoration: const InputDecoration(
                          labelText: 'Notes personnelles',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ],
                  ],
                  ),
                ),
              ),
            ]),
          ),
        ],
      ),
    ),
    );
  }

  String _boardgameHistoriqueSubtitle() {
    final sessions = parseBoardgamePlays(_item.metadata);
    if (sessions.isEmpty) return 'Aucune partie — lance un score';
    final last = sessions
        .map((s) => s.date)
        .reduce((a, b) => a.isAfter(b) ? a : b);
    final wins = <String, int>{};
    for (final s in sessions) {
      final w = s.effectiveWinner?.trim();
      if (w == null || w.isEmpty) continue;
      wins[w] = (wins[w] ?? 0) + 1;
    }
    String? dominant;
    var best = 0;
    for (final e in wins.entries) {
      if (e.value > best) {
        best = e.value;
        dominant = e.key;
      }
    }
    final date =
        '${last.day.toString().padLeft(2, '0')}/${last.month.toString().padLeft(2, '0')}/${last.year}';
    final n = sessions.length;
    final base = '$n partie${n > 1 ? 's' : ''} · Dernière partie le $date';
    if (dominant == null) return base;
    return '$base · Top 1 : $dominant';
  }

  String _boardgamePrixSubtitle() => _valueConditionSubtitle(isTech: false);

  void _onBoardgamePlaysMetadataChanged(Map<String, dynamic> meta) {
    final count = parseBoardgamePlays(meta).length;
    setState(() {
      _item = _item.copyWith(metadata: meta);
      _gamesPlayedController.text = count > 0 ? count.toString() : '';
    });
    _saveNow();
    unawaited(
      ActivityService().logPlayEdited(
        itemId: _item.id,
        ownerId: _item.addedBy,
        itemTitle: _item.title,
      ),
    );
  }

  Widget _buildBoardgamePrixObsPanel(bool ro) {
    final multi = itemUsesCopyUnits(_item);
    final second = marketSecondhandPriceFromMetadata(_item.metadata);
    final newMin = marketNewPriceMinFromMetadata(_item.metadata);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!_item.isWishlist && !_item.isSold)
          CostPerPlayBadge(
            purchasePrice: _item.purchasePrice,
            estimatedValue: second ?? newMin,
            plays: parseBoardgamePlays(_item.metadata).length,
          ),
        const SizedBox(height: 12),
        DetailBentoSubTile(
          icon: Icons.storefront_outlined,
          title: 'Vu à…',
          subtitle: priceSightingsSummary(_item.metadata) ??
              'Noter un prix vu pour revente · + ajouter',
          accent: Colors.teal.shade600,
          selected: _sightingsPanelOpen,
          onTap: () => setState(
            () => _sightingsPanelOpen = !_sightingsPanelOpen,
          ),
        ),
        if (_sightingsPanelOpen) ...[
          const SizedBox(height: 10),
          WishlistSightingsPanel(
            item: _item,
            readOnly: ro,
            onItemUpdated: (next) => setState(() => _item = next),
          ),
        ],
        const SizedBox(height: 12),
        DetailBentoSubTile(
          icon: Icons.query_stats_rounded,
          title: 'Estimations du marché',
          subtitle: second != null || newMin != null
              ? [
                  if (second != null) 'Occasion ≈ ${formatEuroChip(second, compact: false)}',
                  if (newMin != null) 'Neuf dès ${formatEuroChip(newMin, compact: false)}',
                ].join(' · ')
              : 'Prix neuf, occasion et boutiques',
          accent: Colors.teal,
          selected: _marketPanelOpen,
          onTap: () => setState(() => _marketPanelOpen = !_marketPanelOpen),
        ),
        if (_marketPanelOpen) ...[
          const SizedBox(height: 10),
          ItemMarketValuePanel(
            item: _item,
            readOnly: ro,
            onItemUpdated: (next) => setState(
              () => _item = _item.copyWith(metadata: next.metadata),
            ),
          ),
        ],
        const SizedBox(height: 12),
        if (multi)
          ItemCopyUnitsPanel(
            item: _item,
            groups: _groups,
            selectedGroupIds: _selectedGroupIds,
            readOnly: ro,
            mode: ItemCopyUnitsMode.value,
            onItemChanged: (next) {
              setState(() => _item = next);
              _saveNow();
            },
          )
        else ...[
          TextField(
            controller: _priceController,
            readOnly: ro,
            keyboardType:
                const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(
              labelText: 'Prix d\'achat (€)',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<ItemCondition?>(
            initialValue: _condition,
            decoration: const InputDecoration(
              labelText: 'État',
              border: OutlineInputBorder(),
            ),
            items: [
              const DropdownMenuItem<ItemCondition?>(
                value: null,
                child: Text('— Non renseigné —'),
              ),
              ...ItemCondition.values.map(
                (c) => DropdownMenuItem(value: c, child: Text(c.label)),
              ),
            ],
            onChanged: ro
                ? null
                : (val) {
                    setState(() => _condition = val);
                    _scheduleSave();
                  },
          ),
        ],
        const SizedBox(height: 16),
        TextField(
          controller: _valueNotesController,
          readOnly: ro,
          maxLines: 4,
          decoration: const InputDecoration(
            labelText: 'Notes & observations',
            border: OutlineInputBorder(),
          ),
          onChanged: ro ? null : (_) => _scheduleSave(),
        ),
      ],
    );
  }

  /// Notes valeur : metadata dédiée. Ne jamais lire le JSON des règles.
  static String _initialValueNotes(CollectionItem item) {
    final fromMeta = item.metadata?['value_notes']?.toString().trim();
    if (fromMeta != null && fromMeta.isNotEmpty) return fromMeta;
    final pr = item.personalRules?.trim() ?? '';
    if (pr.isEmpty) return '';
    // JSON règles modulaires → hors Notes.
    if (pr.startsWith('{') && pr.contains('"sections"')) return '';
    if (pr.startsWith('{') && pr.contains('"v"')) return '';
    // Legacy hors boardgame : plain text dans personal_rules.
    if (item.category != CollectionCategory.boardgame) return pr;
    return '';
  }

  Widget _buildShareGroupsPanel(bool ro) {
    final multi = itemUsesCopyUnits(_item);
    final selectedGroups =
        _groups.where((g) => _selectedGroupIds.contains(g.id)).toList();
    final title = cleanDisplayText(_item.title);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!ro && !multi)
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              OutlinedButton.icon(
                onPressed: () async {
                  if (_groups.isEmpty) await _loadGroups();
                  if (!mounted) return;
                  if (_groups.isEmpty) {
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text(
                          'Crée d\'abord un groupe dans Social → Amis & Groupes',
                        ),
                      ),
                    );
                    return;
                  }
                  final picked = await _pickGroups(initial: _selectedGroupIds);
                  if (!mounted || picked == null) return;
                  if (picked.isEmpty) {
                    setState(() {
                      _selectedGroupIds = {};
                      _item = _item.copyWith(clearGroup: true);
                    });
                  } else {
                    final first = picked.first;
                    final g = _groups.firstWhere((x) => x.id == first);
                    setState(() {
                      _selectedGroupIds = picked;
                      _item = _item.copyWith(
                        groupId: first,
                        groupName: g.name,
                        metadata: _metadataWithGroups(picked.toList()),
                        clearLocation: true,
                      );
                    });
                  }
                  _saveNow();
                },
                icon: const Icon(Icons.search_rounded, size: 18),
                label: const Text('Choisir un groupe'),
              ),
              OutlinedButton.icon(
                onPressed: () => showHouseholdsSheet(context),
                icon: const Icon(Icons.home_work_outlined, size: 18),
                label: const Text('Foyers'),
              ),
            ],
          ),
        if (!multi) ...[
          const SizedBox(height: 10),
          Text.rich(
            TextSpan(
              style: TextStyle(
                fontSize: 13,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
                height: 1.35,
              ),
              children: [
                if (selectedGroups.isEmpty)
                  TextSpan(text: '$title est un objet personnel')
                else if (selectedGroups.length == 1) ...[
                  TextSpan(text: '$title est présent dans le groupe '),
                ] else ...[
                  TextSpan(text: '$title est présent dans les groupes '),
                ],
              ],
            ),
          ),
          if (selectedGroups.isNotEmpty) ...[
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                for (final g in selectedGroups)
                  ActionChip(
                    label: Text(g.name),
                    visualDensity: VisualDensity.compact,
                    onPressed: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => GroupDetailScreen(group: g),
                        ),
                      );
                    },
                  ),
              ],
            ),
          ],
        ],
        if (!multi) const SizedBox(height: 12),
        if (multi)
          ItemCopyUnitsPanel(
            item: _item,
            groups: _groups,
            selectedGroupIds: _selectedGroupIds,
            readOnly: ro,
            mode: ItemCopyUnitsMode.whereabouts,
            onItemChanged: (next) {
              setState(() {
                _item = next;
                _syncGroupSelectionFromItem();
              });
              _saveNow();
            },
          )
        else if (!_item.isOnLoan)
          CompactWhereaboutsDropdown(
            groups: _groups,
            selectedGroupIds: _selectedGroupIds,
            locationUserId: _item.locationUserId,
            holderLabel: _item.locationLabel,
            readOnly: ro,
            applyDefaultIfEmpty: !itemHasManualHolder(_item),
            onChanged: ({
              locationUserId,
              holderLabel,
              clearHolder = false,
              manualHolder = false,
            }) {
              final fromLabel = _item.locationLabel?.trim().isNotEmpty == true
                  ? _item.locationLabel!
                  : (_item.locationUserId != null ? 'Chez quelqu\'un' : '—');
              final next = applyWhereaboutsChange(
                _item,
                locationUserId: locationUserId,
                holderLabel: holderLabel,
                clearHolder: clearHolder,
                manualHolder: manualHolder,
              );
              final toLabel = next.locationLabel?.trim().isNotEmpty == true
                  ? next.locationLabel!
                  : (next.locationUserId != null ? 'Chez quelqu\'un' : '—');
              setState(() => _item = next);
              if (manualHolder || locationUserId != null || clearHolder) {
                unawaited(
                  CollectionChangeHistoryService.instance.recordLocationChange(
                    item: next,
                    fromLabel: fromLabel,
                    toLabel: toLabel,
                  ),
                );
                _saveNow();
              }
            },
          ),
        if (!ro && !multi) ...[
          const SizedBox(height: 8),
          TemporaryLoanToggle(
            isLoan: _item.isOnLoan,
            loanedAt: _item.loanedAt,
            borrowerName: _item.loanedToName,
            hideSwitchWhenActive: _item.isOnLoan,
            onBorrowerChanged: (name) {
              setState(() {
                _item = _item.copyWith(
                  loanedToName: name.trim().isEmpty ? null : name,
                );
              });
              _scheduleSave();
            },
            onChanged: (isLoan, date, {borrowerName}) {
              setState(() {
                _item = applyTemporaryLoan(
                  _item,
                  isLoan: isLoan,
                  loanedAt: date,
                  meUserId: Supabase.instance.client.auth.currentUser?.id,
                  borrowerName: borrowerName,
                );
              });
              _saveNow();
            },
          ),
        ],
      ],
    );
  }

  Widget _buildNotesAndReviewsPanel(
    bool ro, {
    required bool showCommunityRating,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Ma note',
          style: Theme.of(context).textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w800,
              ),
        ),
        const SizedBox(height: 6),
        PrecisionStarRatingBar(
          rating: personalRatingOnFive(
            _item.rating,
            metadata: _item.metadata,
          ),
          readOnly: ro,
          onChanged: (value) {
            final meta = Map<String, dynamic>.from(_item.metadata ?? {});
            meta['rating_scale'] = '5';
            setState(() {
              _item = _item.copyWith(
                rating: value,
                clearRating: value == null,
                metadata: meta,
              );
            });
            _saveNow();
          },
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _reviewController,
          readOnly: ro,
          maxLines: 2,
          minLines: 1,
          decoration: const InputDecoration(
            labelText: 'Mon avis',
            border: OutlineInputBorder(),
            isDense: true,
          ),
        ),
        const SizedBox(height: 16),
        ItemAspectRatingsSection(
          category: _item.category,
          metadata: _item.metadata,
          readOnly: ro,
          onMetadataChanged: (meta) {
            setState(() => _item = _item.copyWith(metadata: meta));
            _saveNow();
          },
        ),
        if (showCommunityRating) ...[
          const SizedBox(height: 16),
          BggCommunityRatingPanel(
            avgRating:
                _bggAvgRating ??
                parseBggAvgRating(_item.metadata?['bgg_avg_rating']),
            loading: _bggDescriptionLoading,
          ),
        ],
        if (!ro) ...[
          const SizedBox(height: 16),
          FriendRatingsPanel(item: _item),
        ],
      ],
    );
  }

  Widget _buildDoublesSalePanel(bool ro, bool isBoardgame) {
    final copies = itemUsesCopyUnits(_item) ? readCopyUnits(_item) : const <ItemCopyUnit>[];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (copies.length >= 2) ...[
          for (var i = 0; i < copies.length; i++)
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: Theme.of(context)
                    .colorScheme
                    .surfaceContainerHighest
                    .withValues(alpha: 0.45),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  Icon(Icons.inventory_2_outlined, size: 16, color: Colors.teal.shade600),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      copies[i].defaultLabel(i + 1),
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                  if (copies[i].condition != null)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ItemConditionPill(condition: copies[i].condition),
                    ),
                  Text(
                    formatEuroChip(copies[i].purchasePrice, compact: false),
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 4),
        ],
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('À vendre'),
          subtitle: const Text('Apparaît dans l\'onglet « À vendre »'),
          value: _item.isForSale && !_item.isSold,
          onChanged: _item.isSold
              ? null
              : (v) {
                  setState(() {
                    _item = _item.copyWith(
                      isForSale: v,
                      isSold: false,
                      metadata: _dispositionMeta(
                        keep: !v,
                        sell: v,
                        trade: false,
                      ),
                    );
                  });
                  _saveNow();
                },
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Envie d\'échanger'),
          value: _dispositionIsTrade && !_item.isSold,
          onChanged: _item.isSold
              ? null
              : (v) {
                  setState(() {
                    _item = _item.copyWith(
                      isForSale: v ? true : _item.isForSale,
                      metadata: _dispositionMeta(
                        keep: !v && !_item.isForSale,
                        sell: !v && _item.isForSale,
                        trade: v,
                      ),
                    );
                  });
                  _saveNow();
                },
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Marquer comme vendu'),
          subtitle: const Text('Retire de la collection active'),
          value: _item.isSold,
          onChanged: (v) {
            setState(() {
              _item = _item.copyWith(
                isSold: v,
                isForSale: v ? false : _item.isForSale,
                metadata: _dispositionMeta(
                  keep: !v && !_item.isForSale,
                  sell: false,
                  trade: false,
                  sold: v,
                ),
              );
            });
            _saveNow();
          },
        ),
        if (_item.isSold) ...[
          const SizedBox(height: 8),
          TextField(
            controller: _soldToController,
            readOnly: ro,
            decoration: const InputDecoration(
              labelText: 'Vendu à',
              border: OutlineInputBorder(),
              isDense: true,
            ),
            onChanged: (_) => _scheduleSave(),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _soldPriceController,
            readOnly: ro,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(
              labelText: 'Prix de vente (€)',
              border: OutlineInputBorder(),
              isDense: true,
            ),
            onChanged: (_) => _scheduleSave(),
          ),
        ],
        if (_dispositionIsTrade && !_item.isSold) ...[
          const SizedBox(height: 8),
          TextField(
            controller: _tradedForController,
            readOnly: ro,
            decoration: const InputDecoration(
              labelText: 'Échangé contre',
              border: OutlineInputBorder(),
              isDense: true,
            ),
            onChanged: (_) => _scheduleSave(),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _tradedWithController,
            readOnly: ro,
            decoration: const InputDecoration(
              labelText: 'Avec',
              border: OutlineInputBorder(),
              isDense: true,
            ),
            onChanged: (_) => _scheduleSave(),
          ),
        ],
        const SizedBox(height: 12),
        Align(
          alignment: Alignment.centerLeft,
          child: ActionChip(
            avatar: const Icon(Icons.storefront_outlined, size: 18),
            label: const Text('Accès Vinted'),
            onPressed: () => _openVintedSearch(
              isBoardgame: isBoardgame,
              isMedia: _item.category == CollectionCategory.media,
            ),
          ),
        ),
      ],
    );
  }

  String _boardgameExtensionsSubtitle() {
    final owned = ownedExpansionCount(_item);
    final total = _expansionCatalogTotal;
    if (total != null && total > 0) {
      return '$owned / $total possédées';
    }
    if (owned <= 0) return '0 possédée';
    return '$owned possédée${owned > 1 ? 's' : ''}';
  }

  String _ownedQtyLabel(int ownedQty) {
    if (_item.isWishlist) {
      final info = OwnedCatalogIndex.lookup(_item);
      if (info != null && info.count > 0) return info.detailLabel;
      if (ownedQty > 0) return 'Possédé : $ownedQty';
      return 'Possédé : 0';
    }
    return 'Possédé : $ownedQty';
  }

  String _boardgameNotesBentoSubtitle() {
    final parts = <String>[];
    final perso = personalRatingOnFive(
      _item.rating,
      metadata: _item.metadata,
    );
    if (perso != null && perso > 0) {
      parts.add('Perso ${perso.toStringAsFixed(1)}/5');
    }
    final onFive = bggRatingOnFive(
      _bggAvgRating ?? _item.metadata?['bgg_avg_rating'],
    );
    if (onFive != null) {
      parts.add('Commu ${onFive.toStringAsFixed(1)}/5');
    }
    if (parts.isEmpty) return 'Perso — · Commu —';
    return parts.join(' · ');
  }

  String _boardgameLocationShareSubtitle() {
    final me = Supabase.instance.client.auth.currentUser;
    final loc = quickWhereaboutsSummaryLabel(
      _item,
      meUserId: me?.id,
      meDisplayName: me?.userMetadata?['display_name']?.toString(),
    );
    final groupNames = _groups
        .where((g) => _selectedGroupIds.contains(g.id))
        .map((g) => g.name)
        .toList();
    if (groupNames.isEmpty) return loc;
    return '$loc · partagé avec ${groupNames.join(', ')}';
  }

  Future<void> _prefetchPantheon() async {
    final uid = Supabase.instance.client.auth.currentUser?.id;
    if (uid == null) return;
    final prefs = await SharedPreferences.getInstance();
    final cap = (prefs.getInt('pantheon_cap:$uid') ?? 10).clamp(10, 20);
    List<String> ids = const [];
    try {
      final remote = await ProfileService().fetchPantheonIds(uid);
      if (remote != null) {
        ids = remote;
      } else {
        final raw = prefs.getString('pantheon:$uid');
        if (raw != null) {
          final decoded = jsonDecode(raw);
          if (decoded is List) {
            ids = decoded.map((e) => e.toString()).where((id) => id.isNotEmpty).toList();
          }
        }
      }
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _pantheonIds = ids;
      _pantheonCap = cap;
      _pantheonReady = true;
    });
  }

  Future<void> _loadBggPhotos(String bggId) async {
    if (mounted) setState(() => _bggPhotosLoading = true);
    BggService.clearGalleryCache();
    var photos = await BggService.fetchCommunityGallery(
      bggId,
      excludeCoverUrl: _item.imageUrl,
    );
    // Repli : sans exclusion couverture si galerie vide.
    if (photos.isEmpty) {
      photos = await BggService.fetchCommunityGallery(bggId);
    }
    if (!mounted) return;
    setState(() {
      _bggPhotos = photos;
      _bggPhotosLoading = false;
    });
  }

  Future<Map<String, (String, String?)>> _pantheonFaces(List<String> ids) async {
    final wanted = ids.where((id) => id.isNotEmpty).toList();
    if (wanted.isEmpty) return {};
    try {
      final rows = await Supabase.instance.client
          .from('collection_items')
          .select('id, title, image_url')
          .inFilter('id', wanted);
      final out = <String, (String, String?)>{};
      for (final row in rows as List) {
        final map = Map<String, dynamic>.from(row as Map);
        final id = map['id']?.toString();
        if (id == null) continue;
        final image = map['image_url']?.toString();
        out[id] = (
          map['title']?.toString() ?? 'Sans titre',
          image != null && image.isNotEmpty ? image : null,
        );
      }
      return out;
    } catch (_) {
      return {};
    }
  }

  Future<void> _offerPantheonSlot() async {
    final uid = Supabase.instance.client.auth.currentUser?.id;
    if (uid == null) return;
    if (!_pantheonReady) await _prefetchPantheon();
    if (!mounted) return;
    final current = List<String>.from(_pantheonIds ?? const []);
    const cap = 20;
    final filled = current.where((id) => id.isNotEmpty).length;
    final shown = filled < 10 ? 10 : (filled >= cap ? cap : filled + 1);
    final faces = await _pantheonFaces(current);
    if (!mounted) return;
    final already = current.indexOf(_item.id);
    final slot = await showPantheonPlacePicker(
      context,
      alreadyAt: already >= 0 ? already + 1 : null,
      places: [
        for (var i = 0; i < shown; i++)
          PantheonPlaceOption(
            index: i,
            itemId: i < current.length ? current[i] : null,
            title: i < current.length ? faces[current[i]]?.$1 : null,
            imageUrl: i < current.length ? faces[current[i]]?.$2 : null,
          ),
      ],
    );
    if (slot == null || !mounted) return;
    final titleKey = _item.title.trim().toLowerCase();
    final alsoRemove = <String>{
      for (final entry in faces.entries)
        if ((entry.value.$1).trim().toLowerCase() == titleKey) entry.key,
    };
    final next = placeInPantheon(
      current,
      _item.id,
      targetIndex: slot,
      cap: cap,
      alsoRemove: alsoRemove,
    );
    await _persistPantheon(next);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Panthéon mis à jour')),
    );
  }

  Future<void> _persistPantheon(List<String> ids) async {
    final uid = Supabase.instance.client.auth.currentUser?.id;
    if (uid == null) return;
    final unique = <String>[];
    for (final id in ids) {
      if (id.isEmpty || unique.contains(id)) continue;
      unique.add(id);
      if (unique.length >= 20) break;
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('pantheon:$uid', jsonEncode(unique));
    await prefs.setInt('pantheon_cap:$uid', _pantheonCap);
    if (mounted) setState(() => _pantheonIds = unique);
    PantheonMemory.instance.publish(uid, unique);
    try {
      await ProfileService().savePantheonIds(unique);
    } catch (_) {}
  }

  Widget _buildBggDescriptionSection() {
    if (_bggDescriptionLoading) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 8),
        child: LinearProgressIndicator(minHeight: 2),
      );
    }

    final bggId = _item.metadata?['bgg_id']?.toString();
    if (_bggPhotos.isEmpty &&
        !_bggPhotosLoading &&
        (bggId == null || bggId.isEmpty)) {
      return const SizedBox.shrink();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Aperçus & matériel du jeu',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        if (_bggPhotosLoading && _bggPhotos.isEmpty)
          const LinearProgressIndicator(minHeight: 2)
        else
          BggPhotoStrip(photos: _bggPhotos),
      ],
    );
  }

  String? get _bggHookText {
    final short = _bggDescription?.trim();
    if (short != null && short.isNotEmpty) return short;
    final long = _bggLongDescription?.trim();
    if (long == null || long.isEmpty) return null;
    final end = RegExp(r'[.!?]').firstMatch(long)?.start ?? -1;
    if (end <= 0 || end > 180) {
      return long.length > 140 ? long.substring(0, 140).trim() : long;
    }
    return long.substring(0, end + 1).trim();
  }

  Widget _bggShortHook() {
    final hook = _bggHookText;
    if (hook == null || hook.isEmpty) {
      if (!_bggDescriptionLoading) return const SizedBox.shrink();
      return const LinearProgressIndicator(minHeight: 2);
    }
    final long = _bggLongDescription?.trim() ?? '';
    final canToggle = long.isNotEmpty && long != hook;
    final style = GoogleFonts.lora(
      fontSize: 14,
      height: 1.4,
      color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.85),
    );
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: canToggle
          ? () => setState(() => _bggDescExpanded = !_bggDescExpanded)
          : null,
      child: Text.rich(
        TextSpan(
          style: style,
          children: [
            TextSpan(text: hook),
            if (canToggle && !_bggDescExpanded)
              WidgetSpan(
                alignment: PlaceholderAlignment.middle,
                child: Text(
                  '  + Voir plus',
                  style: style.copyWith(
                    color: Theme.of(context).colorScheme.primary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _bggLongBody() {
    final hook = _bggHookText ?? '';
    var long = _bggLongDescription?.trim() ?? '';
    if (long.startsWith(hook)) {
      long = long.substring(hook.length).trim();
    }
    if (long.isEmpty) return const SizedBox.shrink();
    final style = GoogleFonts.lora(
      fontSize: 15,
      height: 1.55,
      color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.85),
    );
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => setState(() => _bggDescExpanded = false),
      child: Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(long, style: style),
            Text(
              '− Voir moins',
              style: style.copyWith(
                color: Theme.of(context).colorScheme.primary,
                fontWeight: FontWeight.w700,
                fontSize: 14,
              ),
            ),
          ],
        ),
      ),
    );
  }

  String? _creditLine(dynamic raw) {
    if (raw is List) {
      final text = raw
          .map((e) => e.toString().trim())
          .where((e) => e.isNotEmpty)
          .join(', ');
      return text.isEmpty ? null : text;
    }
    if (raw is String && raw.trim().isNotEmpty) return raw.trim();
    return null;
  }

  List<String> _bggGalleryUrls(Map<String, dynamic>? metadata) {
    final raw = metadata?['bgg_gallery_urls'];
    final urls = raw is List
        ? raw
              .map((url) => url.toString().trim())
              .where((url) => Uri.tryParse(url)?.hasScheme == true)
              .toSet()
              .toList()
        : <String>[];
    if (urls.isEmpty) {
      final cover = _item.imageUrl?.trim();
      if (cover != null &&
          cover.isNotEmpty &&
          Uri.tryParse(cover)?.hasScheme == true) {
        urls.add(cover);
      }
    }
    return urls;
  }

  Widget _buildInformationsSection({
    required bool isBoardgame,
    required List<MapEntry<String, String>> metadataRows,
  }) {
    final m = _item.metadata ?? {};
    final players = formatPlayerCount(_item.minPlayers, _item.maxPlayers);
    final bestPlayersLabel = formatBggBestPlayersLabel(
      _bggBestPlayers ?? parseBggBestPlayers(m['bgg_best_players']),
    );
    final time = formatPlayingTime(_item.playingTime);
    final bggId = m['bgg_id']?.toString();
    final bggPageUrl = BggService.gamePageUrl(bggId);
    final year = m['year_published'] ?? m['year'];
    final minAge = m['min_age'];
    final designers = _creditLine(m['bgg_designers']);
    final publishers = _creditLine(m['bgg_publishers']);
    final boardAccent = Colors.orange.shade800;

    final extraRows = isBoardgame
        ? metadataRows
              .where((r) => r.key != 'Parution' && r.key != 'Âge')
              .toList()
        : metadataRows;

    if (!isBoardgame && extraRows.isEmpty) {
      return const SizedBox.shrink();
    }
    if (isBoardgame &&
        players == null &&
        time == null &&
        year == null &&
        minAge == null &&
        extraRows.isEmpty &&
        designers == null &&
        publishers == null &&
        bggPageUrl == null) {
      return const SizedBox.shrink();
    }

    final boardTiles = <Widget>[];
    if (isBoardgame) {
      if (players != null) {
        boardTiles.add(
          _infoTile(Icons.people, players, boardAccent, bestPlayersLabel),
        );
      }
      if (time != null) {
        boardTiles.add(_infoTile(Icons.timer, time, boardAccent));
      }
      if (year != null && year.toString().isNotEmpty) {
        boardTiles.add(
          _infoTile(Icons.calendar_today, year.toString(), boardAccent),
        );
      }
      if (minAge != null) {
        boardTiles.add(_infoTile(Icons.child_care, '$minAge+', boardAccent));
      }
    }

    // Autres collections : mêmes puces « vibe JdS » à partir des métadonnées.
    final accentTiles = <Widget>[...boardTiles];
    var remainingRows = List<MapEntry<String, String>>.from(extraRows);
    if (!isBoardgame && remainingRows.isNotEmpty) {
      final accent = _item.category.color;
      final take = remainingRows.take(4).toList();
      remainingRows = remainingRows.skip(take.length).toList();
      for (final row in take) {
        accentTiles.add(
          _infoTile(
            _iconForMetaKey(row.key),
            row.value,
            accent,
            row.key,
          ),
        );
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildSectionTitle('Informations'),
        if (designers != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Text('Créateur · $designers'),
          ),
        if (publishers != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text('Maison d\'édition · $publishers'),
          ),
        if (accentTiles.isNotEmpty) ...[
          if (accentTiles.length >= 2)
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: accentTiles.take(2).toList(),
            ),
          if (accentTiles.length > 2) ...[
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: accentTiles.skip(2).take(2).toList(),
            ),
          ] else if (accentTiles.length == 1)
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: accentTiles,
            ),
          if (remainingRows.isNotEmpty) const SizedBox(height: 12),
        ],
        ...remainingRows.map(
          (row) => ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(
              row.key,
              style: TextStyle(color: Colors.grey.shade600, fontSize: 12),
            ),
            subtitle: Text(
              row.value,
              style: const TextStyle(fontWeight: FontWeight.w500, fontSize: 13),
            ),
          ),
        ),
        if (bggPageUrl != null) ...[
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () async {
              final uri = Uri.parse(bggPageUrl);
              await launchUrl(uri, mode: LaunchMode.externalApplication);
            },
            icon: const Icon(Icons.open_in_new),
            label: const Text('Voir sur BoardGameGeek'),
          ),
        ],
      ],
    );
  }

  String _spiritTastingSubtitle() {
    final opened = _item.metadata?['opened'] == true;
    final score = (_item.metadata?['tasting_score'] as num?)?.toInt();
    final parts = <String>[
      opened ? 'Ouverte' : 'Fermée',
      if (score != null && score > 0) '$score/5',
    ];
    return parts.join(' · ');
  }

  Widget _buildMediaLoanPanel(bool ro, int ownedQty) {
    if (_item.isOnLoan) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.handshake, color: Colors.blue.shade700),
            title: Text('Prêté à ${_item.loaneeDisplayName}'),
            subtitle: Text(
              [
                if (_loanSinceLabel() != null) _loanSinceLabel()!,
                if (_item.loanedToId != null) 'Ami sur l\'app',
                if (_item.loanedToId == null) 'Hors app',
              ].join(' · '),
            ),
          ),
          if (!ro)
            OutlinedButton.icon(
              onPressed: _returnLoan,
              icon: const Icon(Icons.undo),
              label: const Text('Marquer comme rendu'),
            ),
        ],
      );
    }
    if (!_item.isSold && ownedQty > 0 && !ro) {
      return FilledButton.icon(
        onPressed: _lend,
        icon: const Icon(Icons.handshake_outlined),
        label: const Text('Prêter cet album'),
      );
    }
    return Text(
      ownedQty == 0
          ? 'Tu ne peux pas prêter un objet que tu ne possèdes pas.'
          : 'Les objets vendus ne peuvent pas être prêtés.',
      style: TextStyle(fontSize: 13, color: Colors.grey.shade600),
    );
  }

  Future<void> _persistItemMetadata(Map<String, dynamic> meta) async {
    setState(() => _item = _item.copyWith(metadata: meta));
    try {
      await Supabase.instance.client
          .from('collection_items')
          .update({'metadata': meta})
          .eq('id', _item.id);
      InventoryService.patchRow(
        _item.id,
        (row) => row['metadata'] = meta,
      );
      CollectionRefresh.instance.bump();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Enregistrement impossible : $e')),
      );
    }
  }

  Widget _buildMovieWatchPanel(bool ro) {
    final status = MovieWatchStatus.fromDbValue(
      _item.metadata?['watch_status']?.toString(),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DropdownButtonFormField<MovieWatchStatus>(
          initialValue: status,
          decoration: const InputDecoration(
            labelText: 'Statut',
            border: OutlineInputBorder(),
          ),
          items: MovieWatchStatus.values
              .map((s) => DropdownMenuItem(value: s, child: Text(s.label)))
              .toList(),
          onChanged: ro
              ? null
              : (v) async {
                  if (v == null) return;
                  final meta = Map<String, dynamic>.from(_item.metadata ?? {});
                  meta['watch_status'] = v.dbValue;
                  await _persistItemMetadata(meta);
                },
        ),
        if (!ro && status != MovieWatchStatus.watched) ...[
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: () async {
                final meta = Map<String, dynamic>.from(_item.metadata ?? {});
                meta['watch_status'] = MovieWatchStatus.watched.dbValue;
                await _persistItemMetadata(meta);
              },
              icon: const Icon(Icons.check_circle_outline, size: 18),
              label: const Text('Marquer vu'),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildSneakerWearPanel(bool ro) {
    final wear = SneakerWear.fromDbValue(_item.metadata?['wear']?.toString());
    return DropdownButtonFormField<SneakerWear>(
      initialValue: wear,
      decoration: const InputDecoration(
        labelText: 'État',
        border: OutlineInputBorder(),
      ),
      items: SneakerWear.values
          .map((w) => DropdownMenuItem(value: w, child: Text(w.label)))
          .toList(),
      onChanged: ro
          ? null
          : (v) async {
              if (v == null) return;
              final meta = Map<String, dynamic>.from(_item.metadata ?? {});
              meta['wear'] = v.dbValue;
              await _persistItemMetadata(meta);
            },
    );
  }

  Future<void> _editSpiritTastingNotes() async {
    final ctrl = TextEditingController(
      text: _item.metadata?['tasting_notes']?.toString() ?? '',
    );
    final saved = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Notes de dégustation'),
        content: TextField(
          controller: ctrl,
          maxLines: 5,
          autofocus: true,
          decoration: const InputDecoration(
            hintText: 'Nez / bouche / finale…',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
            child: const Text('Enregistrer'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (saved == null || !mounted) return;
    final meta = Map<String, dynamic>.from(_item.metadata ?? {});
    if (saved.isEmpty) {
      meta.remove('tasting_notes');
    } else {
      meta['tasting_notes'] = saved;
    }
    await _persistItemMetadata(meta);
  }

  Widget _buildSpiritTastingPanel(bool ro) {
    final opened = _item.metadata?['opened'] == true;
    final score = (_item.metadata?['tasting_score'] as num?)?.toInt() ?? 0;
    final notes = _item.metadata?['tasting_notes']?.toString() ?? '';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Bouteille ouverte'),
          value: opened,
          onChanged: ro
              ? null
              : (v) async {
                  final meta = Map<String, dynamic>.from(_item.metadata ?? {});
                  meta['opened'] = v;
                  await _persistItemMetadata(meta);
                },
        ),
        Row(
          children: [
            const Text('Note /5'),
            const SizedBox(width: 8),
            for (var s = 1; s <= 5; s++)
              IconButton(
                visualDensity: VisualDensity.compact,
                onPressed: ro
                    ? null
                    : () async {
                        final meta =
                            Map<String, dynamic>.from(_item.metadata ?? {});
                        meta['tasting_score'] = score == s ? 0 : s;
                        await _persistItemMetadata(meta);
                      },
                icon: Icon(
                  s <= score ? Icons.star : Icons.star_border,
                  color: Colors.amber.shade800,
                ),
              ),
          ],
        ),
        if (notes.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(notes, style: Theme.of(context).textTheme.bodyMedium),
          ),
        if (!ro)
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: _editSpiritTastingNotes,
              icon: const Icon(Icons.edit_note, size: 18),
              label: Text(notes.isEmpty ? 'Ajouter des notes' : 'Modifier'),
            ),
          ),
      ],
    );
  }

  Widget _buildMiniaturePaintPanel(bool ro) {
    final status = PaintStatus.fromDbValue(
      _item.metadata?['paint_status']?.toString(),
    );
    final ptsRaw = _item.metadata?['points'];
    final pts = ptsRaw is num
        ? ptsRaw.round()
        : int.tryParse(ptsRaw?.toString() ?? '');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DropdownButtonFormField<PaintStatus>(
          initialValue: status,
          decoration: const InputDecoration(
            labelText: 'Statut',
            border: OutlineInputBorder(),
          ),
          items: PaintStatus.values
              .map((s) => DropdownMenuItem(value: s, child: Text(s.label)))
              .toList(),
          onChanged: ro
              ? null
              : (v) async {
                  if (v == null) return;
                  final meta = Map<String, dynamic>.from(_item.metadata ?? {});
                  meta['paint_status'] = v.dbValue;
                  await _persistItemMetadata(meta);
                },
        ),
        const SizedBox(height: 8),
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Points datasheet'),
          subtitle: Text(pts == null ? 'Non renseigné' : '$pts pts'),
          trailing: ro
              ? null
              : TextButton(
                  onPressed: () async {
                    final ctrl = TextEditingController(
                      text: pts == null ? '' : '$pts',
                    );
                    final ok = await showDialog<bool>(
                      context: context,
                      builder: (ctx) => AlertDialog(
                        title: const Text('Points'),
                        content: TextField(
                          controller: ctrl,
                          autofocus: true,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'Points',
                            hintText: '85',
                          ),
                        ),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(ctx, false),
                            child: const Text('Annuler'),
                          ),
                          FilledButton(
                            onPressed: () => Navigator.pop(ctx, true),
                            child: const Text('OK'),
                          ),
                        ],
                      ),
                    );
                    final raw = ctrl.text.trim();
                    ctrl.dispose();
                    if (ok != true || !mounted) return;
                    final meta =
                        Map<String, dynamic>.from(_item.metadata ?? {});
                    final parsed = int.tryParse(raw);
                    if (parsed == null || parsed <= 0) {
                      meta.remove('points');
                    } else {
                      meta['points'] = parsed;
                    }
                    await _persistItemMetadata(meta);
                  },
                  child: const Text('Modifier'),
                ),
        ),
        if (!ro && status != PaintStatus.finished) ...[
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: () async {
                final meta = Map<String, dynamic>.from(_item.metadata ?? {});
                meta['paint_status'] = PaintStatus.finished.dbValue;
                await _persistItemMetadata(meta);
              },
              icon: const Icon(Icons.check_circle_outline, size: 18),
              label: const Text('Marquer peint'),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildLegoBuildPanel(bool ro) {
    final progress = (legoBuildProgress(_item.metadata) ?? 0).toDouble();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          progress >= 100
              ? 'Set monté'
              : progress <= 0
                  ? 'Pas encore commencé'
                  : 'En cours · ${progress.round()} %',
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        Slider(
          value: progress,
          max: 100,
          divisions: 20,
          label: '${progress.round()} %',
          onChanged: ro
              ? null
              : (v) {
                  final meta = Map<String, dynamic>.from(_item.metadata ?? {});
                  meta.addAll(legoBuildMetadataPatch(v.round()));
                  setState(() => _item = _item.copyWith(metadata: meta));
                },
          onChangeEnd: ro
              ? null
              : (v) async {
                  final meta = Map<String, dynamic>.from(_item.metadata ?? {});
                  meta.addAll(legoBuildMetadataPatch(v.round()));
                  setState(() => _item = _item.copyWith(metadata: meta));
                  try {
                    await Supabase.instance.client
                        .from('collection_items')
                        .update({'metadata': meta})
                        .eq('id', _item.id);
                    InventoryService.patchRow(
                      _item.id,
                      (row) => row['metadata'] = meta,
                    );
                    CollectionRefresh.instance.bump();
                  } catch (e) {
                    if (!mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Enregistrement impossible : $e')),
                    );
                  }
                },
        ),
        if (!ro)
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: progress >= 100
                  ? null
                  : () async {
                      final meta =
                          Map<String, dynamic>.from(_item.metadata ?? {});
                      meta.addAll(legoBuildMetadataPatch(100));
                      setState(() => _item = _item.copyWith(metadata: meta));
                      try {
                        await Supabase.instance.client
                            .from('collection_items')
                            .update({'metadata': meta})
                            .eq('id', _item.id);
                        InventoryService.patchRow(
                          _item.id,
                          (row) => row['metadata'] = meta,
                        );
                        CollectionRefresh.instance.bump();
                      } catch (_) {}
                    },
              icon: const Icon(Icons.check_circle_outline, size: 18),
              label: const Text('Marquer monté'),
            ),
          ),
      ],
    );
  }

  Widget _buildWarrantyAlert() {
    if (_warrantyEnd == null) return const SizedBox.shrink();
    final iso =
        '${_warrantyEnd!.year}-${_warrantyEnd!.month.toString().padLeft(2, '0')}-${_warrantyEnd!.day.toString().padLeft(2, '0')}';
    final status = warrantyStatus(iso);
    if (status == TechWarrantyStatus.valid ||
        status == TechWarrantyStatus.unknown) {
      return const SizedBox.shrink();
    }
    final color = warrantyAccentColor(status);
    final message = warrantySubtitle(iso) ?? 'Garantie';
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.45)),
      ),
      child: Row(
        children: [
          Icon(
            status == TechWarrantyStatus.expired
                ? Icons.warning_amber_rounded
                : Icons.schedule_rounded,
            color: color,
            size: 20,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                fontWeight: FontWeight.w600,
                color: color,
                fontSize: 13,
              ),
            ),
          ),
        ],
      ),
    );
  }

  bool get _dispositionIsTrade =>
      _item.metadata?['disposition']?.toString() == 'trade';

  Map<String, dynamic> _dispositionMeta({
    bool keep = false,
    bool sell = false,
    bool trade = false,
    bool sold = false,
  }) {
    final meta = Map<String, dynamic>.from(_item.metadata ?? {});
    if (sold) {
      meta['disposition'] = 'sold';
    } else if (trade) {
      meta['disposition'] = 'trade';
    } else if (sell) {
      meta['disposition'] = 'sell';
    } else if (keep) {
      meta['disposition'] = 'keep';
    } else {
      meta.remove('disposition');
    }
    return meta;
  }

  String _shareGroupsSubtitle() {
    final parts = <String>[];
    final loc = _item.locationLabel?.trim();
    if (loc != null && loc.isNotEmpty) {
      parts.add(loc);
    }
    final groupNames = _groups
        .where((g) => _selectedGroupIds.contains(g.id))
        .map((g) => g.name)
        .toList();
    if (groupNames.isNotEmpty) {
      parts.add(groupNames.take(2).join(', '));
    } else if (_selectedGroupIds.isNotEmpty) {
      parts.add(
        '${_selectedGroupIds.length} groupe'
        '${_selectedGroupIds.length > 1 ? 's' : ''}',
      );
    }
    if (parts.isEmpty) return 'Chez moi · aucun groupe';
    return parts.join(' · ');
  }

  String _ratingBentoSubtitle() {
    final parts = <String>[];
    final perso = personalRatingOnFive(
      _item.rating,
      metadata: _item.metadata,
    );
    if (perso != null && perso > 0) {
      parts.add('Perso ${perso.toStringAsFixed(1)}/5');
    } else {
      parts.add('Perso —');
    }
    final onFive = bggRatingOnFive(
      _bggAvgRating ?? _item.metadata?['bgg_avg_rating'],
    );
    if (onFive != null) {
      parts.add('Commu ${onFive.toStringAsFixed(1)}/5');
    } else {
      parts.add('Commu —');
    }
    return parts.join(' · ');
  }

  String _saleDispositionSubtitle({bool includeCopyCount = false}) {
    final qty = _item.quantity;
    if (includeCopyCount && qty > 1) {
      final base = _saleDispositionSubtitleCore();
      return '$qty exemplaires · $base';
    }
    return _saleDispositionSubtitleCore();
  }

  String _saleDispositionSubtitleCore() {
    if (_item.isSold) {
      final to = _item.metadata?['sold_to']?.toString().trim();
      final price = _item.metadata?['sold_price']?.toString().trim();
      if (to != null && to.isNotEmpty && price != null && price.isNotEmpty) {
        return 'Vendu à $to · $price €';
      }
      if (to != null && to.isNotEmpty) return 'Vendu à $to';
      return 'Vendu';
    }
    if (_dispositionIsTrade) {
      final against = _item.metadata?['traded_for']?.toString().trim();
      final withWho = _item.metadata?['traded_with']?.toString().trim();
      if (against != null &&
          against.isNotEmpty &&
          withWho != null &&
          withWho.isNotEmpty) {
        return 'Échange : $against avec $withWho';
      }
      return 'Envie d\'échanger';
    }
    if (_item.isForSale) return 'Envie de vendre';
    return 'Dans ma collection';
  }

  String _valueConditionSubtitle({required bool isTech}) {
    final parts = <String>[];
    final seen = priceSightingsSummary(_item.metadata);
    if (seen != null) parts.add(seen);
    final price = _priceController.text.trim();
    if (price.isNotEmpty) parts.add('Payé $price €');
    final cond = _condition?.label;
    if (cond != null && cond.isNotEmpty) parts.add(cond);
    if (isTech && _warrantyEnd != null) parts.add('Garantie');
    if (parts.isEmpty) return 'Non renseigné';
    return parts.join(' · ');
  }

  Future<void> _openVintedSearch({
    required bool isBoardgame,
    required bool isMedia,
  }) async {
    final title = _item.title.trim();
    // catalog[]=4881 = « Jeux de société » sur Vinted FR.
    final params = <String, String>{
      'search_text': isBoardgame ? title : title,
      'order': 'relevance',
      if (isBoardgame) 'catalog[]': '4881',
    };
    final uri = Uri.https('www.vinted.fr', '/catalog', params);
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  Widget _buildSectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12, top: 4),
      child: Text(
        title,
        style: TextStyle(
          fontSize: 17,
          fontWeight: FontWeight.w600,
          color: _item.category.color,
        ),
      ),
    );
  }

  IconData _iconForMetaKey(String key) {
    final k = key.toLowerCase();
    if (k.contains('auteur') ||
        k.contains('réalis') ||
        k.contains('artiste')) {
      return Icons.person_outline;
    }
    if (k.contains('année') || k.contains('parution')) {
      return Icons.calendar_today_outlined;
    }
    if (k.contains('plateforme') || k.contains('support')) {
      return Icons.devices_outlined;
    }
    if (k.contains('ean') || k.contains('isbn') || k.contains('code-barres')) {
      return Icons.qr_code_2_outlined;
    }
    if (k.contains('format')) return Icons.album_outlined;
    if (k.contains('pressage')) return Icons.album;
    if (k.contains('label')) return Icons.business_outlined;
    if (k.contains('édition')) return Icons.workspace_premium_outlined;
    if (k.contains('type') || k.contains('univers')) {
      return Icons.category_outlined;
    }
    if (k.contains('rareté') || k.contains('gradation')) {
      return Icons.workspace_premium_outlined;
    }
    if (k.contains('marque') || k.contains('modèle')) {
      return Icons.precision_manufacturing_outlined;
    }
    if (k.contains('pièces') || k.contains('set')) return Icons.extension_outlined;
    if (k.contains('kilométr')) return Icons.speed_outlined;
    return Icons.info_outline;
  }

  Widget _infoTile(
    IconData icon,
    String label, [
    Color? iconColor,
    String? subtitle,
  ]) {
    return SizedBox(
      width: 88,
      child: Column(
        children: [
          Icon(icon, color: iconColor ?? Colors.blueGrey, size: 26),
          const SizedBox(height: 4),
          Text(
            label,
            textAlign: TextAlign.center,
            style: const TextStyle(fontWeight: FontWeight.w500, fontSize: 13),
          ),
          if (subtitle != null) ...[
            const SizedBox(height: 2),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w500,
                color: Theme.of(
                  context,
                ).colorScheme.onSurface.withValues(alpha: 0.55),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

enum _ItemMenuAction {
  favorite,
  pantheon,
  recommend,
  location,
  customize,
  delete,
}
