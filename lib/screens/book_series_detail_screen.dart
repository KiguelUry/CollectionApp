import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../constants/book_accent.dart';
import '../constants/rating_colors.dart';
import '../models/book_series.dart';
import '../models/book_subcategory.dart';
import '../models/book_volume.dart';
import '../models/collection_category.dart';
import '../models/collection_item.dart';
import '../services/book_series_resync_service.dart';
import '../services/book_series_service.dart';
import '../services/books_collection_cache.dart';
import '../utils/book_series_resync.dart';
import '../utils/book_series_normalizer.dart';
import '../utils/book_series_value.dart';
import '../utils/book_vf_edition.dart';
import '../utils/wishlist_market_metadata.dart' show formatEuroChip;
import '../widgets/app_app_bar.dart';
import '../services/loan_service_book_writer.dart';
import '../utils/book_series_loan.dart';
import '../widgets/book_friends_who_have.dart';
import '../widgets/book_location_sheet.dart';
import '../widgets/book_series_unfollow_button.dart';
import '../widgets/collection_cover_image.dart';
import '../widgets/loan_item_dialog.dart';
import '../widgets/precision_star_rating_bar.dart';

enum _VolumeFilter { all, owned, missing, toRead, wishlist }

/// Dossier série — frise hybride + grille de couvertures.
class BookSeriesDetailScreen extends StatefulWidget {
  final String seriesId;

  const BookSeriesDetailScreen({super.key, required this.seriesId});

  @override
  State<BookSeriesDetailScreen> createState() => _BookSeriesDetailScreenState();
}

class _BookSeriesDetailScreenState extends State<BookSeriesDetailScreen> {
  final _service = BookSeriesService();
  final _scroll = ScrollController();
  final _slotKeys = <String, GlobalKey>{};
  bool _loading = true;
  BookSeries? _series;
  BookSeriesStats? _stats;
  List<BookVolumeSlot> _slots = [];
  _VolumeFilter _filter = _VolumeFilter.all;
  bool _friseExpanded = false;
  int _synopsisPage = 0;
  bool _synopsisVisible = true;
  bool _chaptersExpanded = false;
  bool _refreshingPubs = false;
  /// `enrichMissingVolumeCovers` : une seule fois par ouverture d’écran.
  bool _hasEnrichedThisSession = false;
  /// true si Possédé/Lu/Note/Wishlist/couvertures ont changé en DB.
  bool _hasMutatedData = false;
  int _loadSeq = 0;
  int _volumeMutations = 0;

  void _markDirty() => _hasMutatedData = true;

  Future<void> _reloadAfterMutation({bool silent = true}) async {
    _markDirty();
    if (mounted) await _load(silent: silent, force: true);
  }

  void _showMutationError(Object e, String action) {
    debugPrint('$action: $e');
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('$action : $e')),
    );
  }

  Future<void> _runVolumeMutation({
    required String action,
    required Future<void> Function() persist,
  }) async {
    _volumeMutations++;
    _markDirty();
    try {
      await persist();
    } catch (e) {
      _showMutationError(e, action);
    } finally {
      _volumeMutations--;
    }
    if (mounted) await _load(silent: true, force: true);
  }

  void _popWithDirtyFlag() {
    if (!mounted) return;
    Navigator.pop(context, _hasMutatedData);
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _load({bool silent = false, bool force = false}) async {
    final seq = ++_loadSeq;
    if (!silent) setState(() => _loading = true);
    try {
      final cached = BooksCollectionCache.instance;
      final hit = cached.entryFor(widget.seriesId);
      final BookSeries series;
      final List<BookVolume> volumes;
      final List<CollectionItem> items;
      final forceNetwork = force || _hasMutatedData;
      if (!silent &&
          !forceNetwork &&
          !_hasMutatedData &&
          cached.isFresh &&
          hit != null) {
        series = hit.series;
        volumes = hit.volumes;
        items = hit.items;
      } else {
        var loaded = await _service.fetchSeriesById(widget.seriesId);
        if (!mounted) return;
        if (loaded == null) throw Exception('Série introuvable');
        // Reloads silencieux : lecture seule (sinon enrich → PATCH → _load infini).
        if (!silent) {
          loaded = await _service.sanitizeSeriesName(loaded);
          if (!mounted) return;
          await _service.dedupeVolumeItems(loaded.id);
          if (!mounted) return;
          // Pas de Google Books ici : seulement AniList/MangaDex pour reclasser.
          loaded = await _service.reclassifyAsMangaIfConfirmed(loaded);
          if (!mounted) return;
        }
        series = loaded;
        volumes = await _service.fetchVolumes(series.id, force: forceNetwork);
        if (!mounted) return;
        items = await _service.fetchSeriesItems(series.id, force: forceNetwork);
        if (!mounted) return;
      }
      final stats = _service.computeStats(
        series: series,
        volumes: volumes,
        items: items,
      );
      final slots = _service.buildVolumeSlots(
        series: series,
        volumes: volumes,
        items: items,
      );
      BooksCollectionCache.instance.updateSeries(
        seriesId: series.id,
        series: series,
        volumes: volumes,
        items: items,
        stats: stats,
      );
      if (!mounted || seq != _loadSeq) return;
      // Un enrichissement / resync ne doit pas écraser un cochage encore en vol.
      if (silent && _volumeMutations > 0) return;
      setState(() {
        _series = series;
        _stats = stats;
        _slots = slots;
        _loading = false;
      });
      if (_hasEnrichedThisSession) return;
      _hasEnrichedThisSession = true;
      final seriesForBg = series;
      final volumesForBg = volumes;
      Future(() async {
        var any = false;
        var working = seriesForBg;
        if (working.communityRating == null) {
          final hydrated = await _service.hydrateCommunityRating(working);
          if (!mounted) return;
          if (hydrated.communityRating != null) {
            any = true;
            working = hydrated;
          }
        }
        // Nouveaux tomes : scan silencieux, cooldown local 24 h par série.
        final resync = BookSeriesResyncService(seriesService: _service);
        final shouldResync = await resync.shouldAutoResync(working);
        if (!mounted) return;
        if (shouldResync) {
          try {
            final result = await resync.resync(working);
            if (!mounted) return;
            working = result.series;
            if (result.addedVolumeCount > 0 ||
                result.plan.nextTotal > result.plan.previousTotal) {
              any = true;
              _markDirty();
              final label = bookSeriesResyncSnackLabel(
                result.addedVolumeCount > 0
                    ? result.addedVolumeCount
                    : (result.plan.nextTotal - result.plan.previousTotal),
                silent: true,
              );
              if (label.isNotEmpty && mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(label),
                    behavior: SnackBarBehavior.floating,
                    duration: const Duration(seconds: 3),
                  ),
                );
              }
            }
          } catch (_) {}
        }
        // Pas de recalcul auto si couvertures OK ou enrichi < 24 h.
        if (!_service.shouldAutoEnrichCovers(
          series: working,
          volumes: volumesForBg,
        )) {
          if (any && mounted) await _load(silent: true, force: true);
          return;
        }
        final n = await _service.enrichMissingVolumeCovers(
          series: working,
          volumes: volumesForBg,
          repairUnverified: true,
          onSeriesUpdated: (fresh) {
            if (!mounted) return;
            // Synopsis / couverture : MAJ live sans quitter l'écran.
            if (fresh.description != _series?.description ||
                fresh.coverUrl != _series?.coverUrl) {
              setState(() => _series = fresh);
            }
          },
        );
        if (!mounted) return;
        if (n > 0) {
          any = true;
          _markDirty();
        }
        // Une seule relecture post-enrich (cache invalidé une fois).
        if (any && mounted) {
          BookSeriesService.invalidateVolumeCache(seriesForBg.id);
          await _load(silent: true, force: true);
        }
      });
    } catch (e) {
      if (!mounted || seq != _loadSeq) return;
      setState(() => _loading = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  Future<void> _refreshPublications() async {
    if (_series == null || _refreshingPubs) return;
    setState(() => _refreshingPubs = true);
    try {
      final result = await _service.resyncPublications(
        _series!,
        force: true,
      );
      if (!mounted) return;
      await _load(silent: true, force: true);
      if (!mounted) return;
      final added = result.addedVolumeCount > 0
          ? result.addedVolumeCount
          : (result.plan.nextTotal - result.plan.previousTotal);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(bookSeriesResyncSnackLabel(added, silent: false)),
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('$e')),
        );
      }
    } finally {
      if (mounted) setState(() => _refreshingPubs = false);
    }
  }

  BookVolumeSlot _liveSlot(BookVolumeSlot slot) {
    for (final s in _slots) {
      if (s.volume.id == slot.volume.id) return s;
    }
    return slot;
  }

  /// Carte couverture : ouvre le détail en bottom sheet (pas en bas de page).
  Future<void> _onCardTap(BookVolumeSlot slot) async {
    final accent = BookAccent.primary;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (ctx) {
        return Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.viewInsetsOf(ctx).bottom,
          ),
          child: DraggableScrollableSheet(
            expand: false,
            initialChildSize: 0.72,
            minChildSize: 0.45,
            maxChildSize: 0.95,
            builder: (_, scrollCtrl) {
              return StatefulBuilder(
                builder: (modalCtx, setModal) {
                  final live = _liveSlot(slot);
                  return ListView(
                    controller: scrollCtrl,
                    padding: const EdgeInsets.fromLTRB(8, 0, 8, 24),
                    children: [
                      _buildVolumeDrawer(
                        live,
                        accent,
                        inSheet: true,
                        onSheetChanged: () {
                          // Après setState parent : rebuild sheet au frame suivant.
                          WidgetsBinding.instance.addPostFrameCallback((_) {
                            if (modalCtx.mounted) setModal(() {});
                          });
                        },
                      ),
                    ],
                  );
                },
              );
            },
          ),
        );
      },
    );
    // Ne pas recharger depuis la DB ici : ça écraserait une note encore
    // en vol (PATCH async) et causerait le décalage d'1 clic.
  }

  String _seriesStatsLine(BookSeriesStats stats) {
    final total = stats.totalSlots > 0 ? stats.totalSlots : _slots.length;
    final base =
        'Possédés : ${stats.ownedCount}/$total · Lus : ${stats.readCount}/$total';
    final upcoming = _slots.where((s) => s.volume.isUpcoming).length;
    final up = upcoming > 0 ? ' · $upcoming à paraître' : '';
    return '$base$up';
  }

  double? _slotRating(BookVolumeSlot slot) {
    final raw = slot.item?.rating ?? slot.volume.metadata['personal_rating'];
    if (raw == null) return null;
    final n = raw is num ? raw.toDouble() : double.tryParse('$raw');
    if (n == null || n < 0) return null;
    final onFive = n > 5.0 ? n / 2 : n;
    if (onFive < 0 || onFive > 5) return null;
    return double.parse(onFive.toStringAsFixed(1));
  }

  bool _slotLoaned(BookVolumeSlot slot) => slot.item?.isOnLoan == true;

  Future<void> _toggleWishlist(BookVolumeSlot slot) async {
    final next = !_slotWish(slot);
    // Optimistic immédiat (visible dans la fiche rapide avant le round-trip).
    if (next) {
      _patchSlotLocal(slot, owned: false, wishlist: true);
    } else {
      _patchSlotLocal(slot, wishlist: false);
    }
    await _runVolumeMutation(
      action: 'Wishlist non enregistrée',
      persist: () => _service.toggleVolumeWishlist(
        series: _series!,
        slot: slot,
        wishlist: next,
      ),
    );
  }

  bool _slotOwned(BookVolumeSlot s) =>
      s.item != null && !s.item!.isWishlist;

  bool _slotRead(BookVolumeSlot s) =>
      (s.item?.isRead ?? false) || s.volume.isRead;

  bool _slotWish(BookVolumeSlot s) =>
      s.item?.isWishlist == true || s.volume.metadata['wishlisted'] == true;

  List<BookVolumeSlot> get _displaySlots {
    final copy = _slots.where((slot) {
      final owned = _slotOwned(slot);
      final wish = _slotWish(slot);
      final read = _slotRead(slot);
      return switch (_filter) {
        _VolumeFilter.all => true,
        _VolumeFilter.owned => owned,
        _VolumeFilter.missing => !owned && !wish,
        _VolumeFilter.toRead => owned && !read,
        _VolumeFilter.wishlist => wish,
      };
    }).toList()
      ..sort((a, b) => a.volume.sortIndex.compareTo(b.volume.sortIndex));
    return copy;
  }

  /// Tomes reliés physiques (frise + grille principale).
  List<BookVolumeSlot> get _physicalSlots =>
      _displaySlots.where((s) => !s.volume.isChapterOrScan).toList();

  /// Chapitres / scans en ligne (section séparée).
  List<BookVolumeSlot> get _chapterSlots =>
      _displaySlots.where((s) => s.volume.isChapterOrScan).toList();

  int _countFilter(_VolumeFilter f) {
    return _slots.where((slot) {
      final owned = _slotOwned(slot);
      final wish = _slotWish(slot);
      final read = _slotRead(slot);
      return switch (f) {
        _VolumeFilter.all => true,
        _VolumeFilter.owned => owned,
        _VolumeFilter.missing => !owned && !wish,
        _VolumeFilter.toRead => owned && !read,
        _VolumeFilter.wishlist => wish,
      };
    }).length;
  }

  /// Optimistic : met à jour le slot local immédiatement (0 ms).
  void _patchSlotLocal(
    BookVolumeSlot slot, {
    bool? owned,
    bool? read,
    bool? wishlist,
    BookVolumeEdition? edition,
    String? editionLanguage,
    double? rating,
    bool applyRating = false,
    bool clearRating = false,
  }) {
    final idx = _slots.indexWhere((s) => s.volume.id == slot.volume.id);
    if (idx < 0) return;
    final cur = _slots[idx];
    final nextOwned = owned ?? _slotOwned(cur);
    var nextRead = read ?? _slotRead(cur);
    if (applyRating && rating != null) nextRead = true;
    if (read == false) clearRating = true;
    final nextWish = wishlist ?? _slotWish(cur);

    var nextVolume = cur.volume;
    // Avant de retirer l'item : reporter Lu/Note de l'item vers le volume.
    if (owned == false && cur.item != null && !cur.item!.isWishlist) {
      if (cur.item!.isRead) {
        nextRead = true;
        nextVolume = nextVolume.copyWithMetadata({'is_read': true});
      }
      if (cur.item!.rating != null) {
        nextVolume = nextVolume.copyWithMetadata({
          'personal_rating': cur.item!.rating,
          'is_read': true,
        });
        nextRead = true;
      }
    }
    if (read != null || (applyRating && rating != null)) {
      nextVolume = nextVolume.copyWithMetadata({'is_read': nextRead});
    }
    if (clearRating) {
      nextVolume = nextVolume.copyWithMetadata({'personal_rating': null});
    } else if (applyRating) {
      nextVolume = nextVolume.copyWithMetadata({'personal_rating': rating});
    }
    if (wishlist != null) {
      nextVolume = nextVolume.copyWithMetadata({'wishlisted': nextWish});
    }
    if (edition != null) {
      nextVolume = nextVolume.copyWithMetadata({'edition': edition.dbValue});
    }
    if (editionLanguage != null) {
      nextVolume =
          nextVolume.copyWithMetadata({'edition_language': editionLanguage});
    }

    CollectionItem? nextItem;
    if (!nextOwned && !nextWish) {
      // Noté / lu sans possession : flags volume uniquement, pas d'item.
      nextItem = null;
    } else {
      nextItem = _fakeItem(cur, wishlist: nextWish, read: nextRead);
      if (clearRating) {
        nextItem = nextItem.copyWith(clearRating: true);
      } else if (applyRating) {
        nextItem = nextItem.copyWith(rating: rating, isRead: nextRead);
      } else if (nextOwned) {
        // Possédé après une note hors possession : reporter la note volume.
        final kept = cur.volume.metadata['personal_rating'];
        final keptN = kept is num
            ? kept.toDouble()
            : double.tryParse('$kept');
        if (keptN != null && nextItem.rating == null) {
          nextItem = nextItem.copyWith(rating: keptN, isRead: true);
          nextVolume = nextVolume.copyWithMetadata({'is_read': true});
        }
      }
    }

    final status = nextWish
        ? BookVolumeStatus.wishlist
        : (nextOwned ? BookVolumeStatus.owned : BookVolumeStatus.missing);

    final nextSlots = List<BookVolumeSlot>.of(_slots);
    nextSlots[idx] = BookVolumeSlot(
      volume: nextVolume,
      item: nextItem,
      status: status,
    );
    final nextVolumes = nextSlots.map((s) => s.volume).toList();
    final items =
        nextSlots.map((s) => s.item).whereType<CollectionItem>().toList();
    final stats = _service.computeStats(
      series: _series!,
      volumes: nextVolumes,
      items: items,
    );
    setState(() {
      _slots = nextSlots;
      _stats = stats;
    });
    // Sync immédiate : au retour sur la grille, _applySeriesFromMemoryCache
    // lit ce cache (sinon 0/6 + couverture grise restent figés).
    BooksCollectionCache.instance.updateSeries(
      seriesId: _series!.id,
      series: _series!,
      volumes: nextVolumes,
      items: items,
      stats: stats,
    );
  }

  CollectionItem _fakeItem(
    BookVolumeSlot cur, {
    required bool wishlist,
    required bool read,
  }) {
    final existing = cur.item;
    if (existing != null && !existing.id.startsWith('local-')) {
      return CollectionItem(
        id: existing.id,
        title: existing.title,
        category: existing.category,
        subcategory: existing.subcategory,
        seriesId: existing.seriesId,
        volumeId: existing.volumeId ?? cur.volume.id,
        isWishlist: wishlist,
        isRead: read,
        quantity: existing.quantity,
        addedBy: existing.addedBy,
        locationUserId: existing.locationUserId,
        metadata: existing.metadata,
        imageUrl: existing.imageUrl,
        rating: existing.rating,
        purchasePrice: existing.purchasePrice,
        isSold: existing.isSold,
      );
    }
    return CollectionItem(
      id: 'local-${cur.volume.id}',
      title: '${_series!.name} - Tome ${cur.volume.displayNumber}',
      category: CollectionCategory.book,
      subcategory: _series!.subcategory.dbValue,
      seriesId: _series!.id,
      volumeId: cur.volume.id,
      isWishlist: wishlist,
      isRead: read,
      quantity: 1,
      addedBy: '',
    );
  }

  Future<void> _toggleOwned(BookVolumeSlot slot) async {
    final next = !_slotOwned(slot);
    final ownedBefore = _stats?.ownedCount ?? 0;
    // Décocher Possédé : conserve Lu + Note (jamais clearRating / read:false).
    _patchSlotLocal(slot, owned: next, wishlist: false);
    await _runVolumeMutation(
      action: next
          ? 'Impossible de marquer le tome comme possédé'
          : 'Impossible de retirer la possession',
      persist: () async {
        final live = _liveSlot(slot);
        await _service.toggleVolumeOwned(
          series: _series!,
          slot: live,
          owned: next,
        );
      },
    );
    if (!mounted) return;
    if (!next && ownedBefore > 0 && (_stats?.ownedCount ?? 0) < 1) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Aucun tome possédé — la série revient dans Suivies · à découvrir',
          ),
          behavior: SnackBarBehavior.floating,
          duration: Duration(seconds: 3),
        ),
      );
    }
  }

  Future<void> _toggleRead(BookVolumeSlot slot) async {
    // Lu possible sans possession (scan / en ligne).
    final next = !_slotRead(slot);
    _patchSlotLocal(slot, read: next);
    await _runVolumeMutation(
      action: 'Impossible d\'enregistrer Lu',
      persist: () async {
        final refreshed = _slots.firstWhere((s) => s.volume.id == slot.volume.id);
        await _service.toggleVolumeRead(slot: refreshed, read: next);
      },
    );
  }

  Future<void> _setEditionLanguage(BookVolumeSlot slot, String language) async {
    _patchSlotLocal(slot, editionLanguage: language);
    await _runVolumeMutation(
      action: 'Impossible d\'enregistrer la langue',
      persist: () => _service.setVolumeEditionLanguage(
        volumeId: slot.volume.id,
        language: language,
      ),
    );
  }

  Future<void> _setEdition(BookVolumeSlot slot, BookVolumeEdition edition) async {
    _patchSlotLocal(slot, edition: edition);
    await _runVolumeMutation(
      action: 'Impossible d\'enregistrer l\'édition',
      persist: () => _service.setVolumeEdition(
        volumeId: slot.volume.id,
        edition: edition,
      ),
    );
  }

  Future<void> _markRangeOwned() async {
    final series = _series!;
    final total = series.expectedVolumeCount ?? _slots.length;
    final fromCtrl = TextEditingController(text: '1');
    final toCtrl = TextEditingController(text: '${total > 0 ? total : 1}');
    try {
      final action = await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Gestion rapide des tomes possédés'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: fromCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Du tome'),
              ),
              TextField(
                controller: toCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Au tome'),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Annuler'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, 'clear'),
              child: const Text('Tout réinitialiser'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, 'all'),
              child: Text('✓ Tout (1–$total)'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, 'remove'),
              child: const Text('✕ Retirer plage'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, 'own'),
              child: const Text('✓ Marquer Possédés'),
            ),
            FilledButton.tonal(
              onPressed: () => Navigator.pop(ctx, 'lend'),
              child: const Text('Prêter la sélection'),
            ),
          ],
        ),
      );
      if (action == null || !mounted) return;
      final from = int.tryParse(fromCtrl.text.trim()) ?? 1;
      final to = int.tryParse(toCtrl.text.trim()) ?? from;
      final ownedBefore = _stats?.ownedCount ?? 0;
      try {
        if (action == 'own') {
          await _service.markVolumesOwned(
            series: series,
            fromVolume: from,
            toVolume: to,
          );
        } else if (action == 'all') {
          await _service.markVolumesOwned(
            series: series,
            fromVolume: 1,
            toVolume: total > 0 ? total : 1,
          );
        } else if (action == 'remove') {
          await _service.markVolumesUnowned(
            series: series,
            fromVolume: from,
            toVolume: to,
          );
        } else if (action == 'clear') {
          await _service.markVolumesUnowned(
            series: series,
            fromVolume: 1,
            toVolume: total > 0 ? total : 1,
          );
        } else if (action == 'lend') {
          await _lendVolumeRange(from: from, to: to);
          return;
        }
        await _reloadAfterMutation();
        if (!mounted) return;
        if ((action == 'remove' || action == 'clear') &&
            ownedBefore > 0 &&
            (_stats?.ownedCount ?? 0) < 1) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Aucun tome possédé — la série revient dans Suivies · à découvrir',
              ),
              behavior: SnackBarBehavior.floating,
              duration: Duration(seconds: 3),
            ),
          );
        }
      } catch (e) {
        _showMutationError(e, 'Sélection par lot impossible');
        if (mounted) await _reloadAfterMutation();
      }
    } finally {
      fromCtrl.dispose();
      toCtrl.dispose();
    }
  }

  Future<void> _changeSubcategory() async {
    final series = _series!;
    final chosen = await showModalBottomSheet<BookSubcategory>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const ListTile(title: Text('Catégorie de la série')),
            for (final sub in BookSubcategory.filterChips)
              ListTile(
                leading: Icon(sub.icon, color: sub.color),
                title: Text(sub.label),
                selected: series.subcategory == sub,
                onTap: () => Navigator.pop(ctx, sub),
              ),
          ],
        ),
      ),
    );
    if (chosen == null || chosen == series.subcategory || !mounted) return;
    await _service.updateSeries(series.copyWith(subcategory: chosen));
    if (mounted) await _load(silent: true, force: true);
  }

  Future<void> _cleanupVolumes() async {
    final series = _series!;
    final choice = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('🧹 Réinitialiser / Nettoyer'),
        content: const Text(
          'Dédupliquer les tomes en double, ou tout remettre à « manquant » ?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Annuler'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, 'dedupe'),
            child: const Text('Nettoyer doublons'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, 'reset'),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('Tout décocher'),
          ),
        ],
      ),
    );
    if (choice == null || !mounted) return;
    if (choice == 'dedupe') {
      final r = await _service.cleanupSeriesVolumes(series.id);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '${r.removedDupes} doublon(s) retiré(s) · ${r.ownedLeft} possédé(s)',
            ),
          ),
        );
      }
    } else if (choice == 'reset') {
      final n = await _service.resetOwnedVolumes(series.id);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('$n tome(s) décoché(s)')),
        );
      }
    }
    if (mounted) await _load(silent: true, force: true);
  }

  Future<void> _setSeriesCoverFrom(BookVolumeSlot slot) async {
    final url = slot.volume.coverUrl ?? slot.item?.imageUrl;
    if (url == null || url.isEmpty || _series == null) return;
    final meta = Map<String, dynamic>.from(_series!.metadata);
    meta['cover_locked'] = true;
    final updated = _series!.copyWith(coverUrl: url, metadata: meta);
    setState(() => _series = updated);
    try {
      await _service.updateSeries(updated);
      if (!mounted) return;
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('$e')),
        );
      }
    }
  }

  Future<void> _setVolumeRating(BookVolumeSlot slot, double? rating) async {
    final owned = _slotOwned(slot);
    // setState immédiat dans le parent — avant toute écriture async.
    if (rating == null) {
      _patchSlotLocal(slot, clearRating: true);
    } else {
      _patchSlotLocal(slot, rating: rating, applyRating: true, read: true);
    }
    await _runVolumeMutation(
      action: 'Note non enregistrée',
      persist: () async {
        // Toujours persister la note sur le volume (survit à une fermeture rapide).
        await _service.patchVolumeMetadata(slot.volume.id, {
          'personal_rating': rating,
          if (rating != null) 'is_read': true,
          if (rating == null) 'is_read': _slotRead(slot),
        });
        if (rating != null) {
          await _service.setVolumeReadFlag(slot.volume.id, true);
        }
        if (!owned) return;
        var item = slot.item;
        if (item == null || item.id.startsWith('local-')) {
          await _service.toggleVolumeOwned(
            series: _series!,
            slot: slot,
            owned: true,
          );
        }
        final items = await _service.fetchSeriesItems(_series!.id, force: true);
        final real = items.cast<CollectionItem?>().firstWhere(
              (i) => i?.volumeId == slot.volume.id && !(i?.isWishlist ?? true),
              orElse: () => null,
            );
        if (real == null) {
          throw StateError('Exemplaire possédé introuvable après enregistrement');
        }
        if (rating != null) await _service.setItemRead(real.id, true);
        await _service.setItemRating(real.id, rating);
      },
    );
  }

  void _openCover(String? url) {
    if (url == null || url.isEmpty) return;
    showDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierColor: Colors.black54,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.all(12),
        child: SizedBox(
          width: MediaQuery.sizeOf(ctx).width - 24,
          height: MediaQuery.sizeOf(ctx).height * 0.86,
          child: Stack(
          children: [
            Positioned.fill(
              child: GestureDetector(
                onTap: () => Navigator.pop(ctx),
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
                  child: const ColoredBox(color: Colors.black87),
                ),
              ),
            ),
            Center(
              child: GestureDetector(
                onTap: () {},
                child: InteractiveViewer(
                  minScale: 0.8,
                  maxScale: 5,
                  child: CollectionCoverImage(
                    url: url,
                    bookCover: true,
                    largeSource: true,
                    width: 420,
                    height: 640,
                    fit: BoxFit.contain,
                  ),
                ),
              ),
            ),
            Positioned(
              top: 8,
              right: 8,
              child: IconButton(
                onPressed: () => Navigator.pop(ctx),
                icon: const Icon(Icons.close, color: Colors.white, size: 28),
              ),
            ),
          ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading && _series == null) {
      return PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _popWithDirtyFlag();
        },
        child: Scaffold(
          appBar: AppAppBar(
            title: 'Série',
            backgroundColor: BookAccent.primary,
            foregroundColor: Colors.white,
          ),
          body: const Center(child: CircularProgressIndicator()),
        ),
      );
    }

    final series = _series!;
    final stats = _stats!;
    final accent = BookAccent.primary;
    final physical = _physicalSlots;
    final chapters = _chapterSlots;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _popWithDirtyFlag();
      },
      child: Scaffold(
      appBar: AppAppBar(
        title: BookSeriesNormalizer.displaySeriesName(series.name),
        backgroundColor: accent,
        foregroundColor: Colors.white,
        actions: [
          PopupMenuButton<String>(
            onSelected: (v) async {
              if (v == 'refresh') await _refreshPublications();
              if (v == 'count') await _editExpectedCount();
              if (v == 'cleanup') await _cleanupVolumes();
              if (v == 'unfollow') await _unfollowFromWishlist(series);
              if (v == 'delete') await _confirmDelete(series);
            },
            itemBuilder: (_) => [
              PopupMenuItem(
                value: 'refresh',
                child: ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    Icons.sync,
                    color: _refreshingPubs ? Colors.grey : null,
                  ),
                  title: Text(
                    _refreshingPubs
                        ? 'Actualisation…'
                        : 'Actualiser les sorties',
                  ),
                ),
              ),
              const PopupMenuItem(
                value: 'count',
                child: ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.format_list_numbered),
                  title: Text('Ajuster le nombre de tomes'),
                ),
              ),
              const PopupMenuItem(
                value: 'cleanup',
                child: ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.restart_alt),
                  title: Text('Réinitialiser mes cochages'),
                ),
              ),
              if ((_stats?.ownedCount ?? 0) < 1)
                const PopupMenuItem(
                  value: 'unfollow',
                  child: ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(Icons.bookmark_remove_outlined),
                    title: Text('Retirer de la wishlist'),
                  ),
                ),
              const PopupMenuDivider(),
              const PopupMenuItem(
                value: 'delete',
                child: ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.delete_outline, color: Color(0xFFEF4444)),
                  title: Text(
                    'Supprimer la série',
                    style: TextStyle(color: Color(0xFFEF4444)),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () => _load(silent: true, force: true),
        color: accent,
        // CustomScrollView + SliverGrid : ne charge que les covers visibles
        // (évite 100+ catalog-proxy d’un coup sur One Piece → 502 + 9 Mo).
        child: CustomScrollView(
          controller: _scroll,
          slivers: [
            SliverToBoxAdapter(child: _buildHero(series, stats, accent)),
            SliverToBoxAdapter(child: _buildSynopsis(series)),
            if (_shouldShowSeriesFriends(series, stats))
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  child: BookFriendsWhoHave(seriesName: series.name),
                ),
              ),
            if (!_isOneShotView(series, physical)) ...[
              SliverToBoxAdapter(child: _buildFilterMenu(accent)),
              SliverToBoxAdapter(child: _buildHybridFrise(physical, accent)),
            ],
            _buildCoverGrid(physical, accent, asSliver: true),
            if (chapters.isNotEmpty)
              SliverToBoxAdapter(
                child: _buildChaptersSection(chapters, accent),
              ),
            const SliverToBoxAdapter(child: SizedBox(height: 32)),
          ],
        ),
      ),
      ),
    );
  }

  Widget _buildChaptersSection(List<BookVolumeSlot> chapters, Color accent) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 16, 12, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Material(
            color: Colors.red.shade900.withValues(alpha: 0.35),
            borderRadius: BorderRadius.circular(12),
            child: InkWell(
              onTap: () =>
                  setState(() => _chaptersExpanded = !_chaptersExpanded),
              borderRadius: BorderRadius.circular(12),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                child: Row(
                  children: [
                    const Text('🌐', style: TextStyle(fontSize: 18)),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Chapitres / Scans en ligne (${chapters.length})',
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 14,
                        ),
                      ),
                    ),
                    Icon(
                      _chaptersExpanded
                          ? Icons.expand_less
                          : Icons.expand_more,
                      color: Colors.red.shade200,
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (_chaptersExpanded) ...[
            const SizedBox(height: 8),
            Text(
              'Ces entrées ne comptent pas dans la numérotation des tomes reliés.',
              style: TextStyle(
                fontSize: 11,
                color: Colors.grey.shade500,
              ),
            ),
            const SizedBox(height: 8),
            _buildCoverGrid(chapters, accent, chapterBadge: true),
          ],
        ],
      ),
    );
  }

  Widget _buildHero(BookSeries series, BookSeriesStats stats, Color accent) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
            onTap: () => _openCover(series.coverUrl),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: series.coverUrl != null && series.coverUrl!.isNotEmpty
                  ? CollectionCoverImage(
                      url: series.coverUrl!,
                      width: 96,
                      height: 140,
                      bookCover: true,
                    )
                  : CoverImagePlaceholder(
                      bookCover: true,
                      width: 96,
                      height: 140,
                    ),
            ),
          ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                InkWell(
                  onTap: _changeSubcategory,
                  borderRadius: BorderRadius.circular(20),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: series.subcategory.color.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: series.subcategory.color.withValues(alpha: 0.5),
                      ),
                    ),
                    child: Text(
                      series.subcategory.label,
                      style: TextStyle(
                        color: series.subcategory.color,
                        fontWeight: FontWeight.w700,
                        fontSize: 12,
                      ),
                    ),
                  ),
                ),
                Builder(
                  builder: (_) {
                    final chip = _seriesRatingChip(series, stats);
                    return _ratingBadge(
                      chip.label,
                      chip.color,
                      onTap: () => _showSeriesRatingSheet(series, stats),
                    );
                  },
                ),
                Builder(
                  builder: (_) {
                    final value = BookSeriesValue.summarize(
                      series: series,
                      slots: _slots
                          .where((slot) => !slot.volume.isChapterOrScan)
                          .toList(),
                    );
                    if (value.ownedCount <= 0 || value.ownedValueNew <= 0) {
                      return const SizedBox.shrink();
                    }
                    return _ratingBadge(
                      '💶 ~${formatEuroChip(value.ownedValueNew)}',
                      const Color(0xFF059669),
                      onTap: () => _showSeriesValueSheet(series, value),
                    );
                  },
                ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  BookSeriesNormalizer.displaySeriesName(series.name),
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 18,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  _seriesStatsLine(stats),
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                  ),
                ),
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: LinearProgressIndicator(
                    value: stats.ownedProgress,
                    minHeight: 6,
                    backgroundColor: Colors.grey.shade800,
                    color: stats.isComplete
                        ? Colors.green.shade600
                        : const Color(0xFF26A69A),
                  ),
                ),
                const SizedBox(height: 8),
                if (stats.ownedCount < 1) ...[
                  Text(
                    'Série suivie · aucun tome possédé. Coche + Possédé pour l\'ajouter à ta Collection.',
                    style: TextStyle(
                      fontSize: 11,
                      color: Colors.grey.shade500,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: BookSeriesUnfollowButton(
                      onPressed: () => _unfollowFromWishlist(series),
                    ),
                  ),
                ] else
                  TextButton.icon(
                    onPressed: _openSeriesLocation,
                    icon: const Icon(Icons.place_outlined, size: 16),
                    label: const Text('Lieu / bibliothèque'),
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: EdgeInsets.zero,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  bool _shouldShowSeriesFriends(BookSeries series, BookSeriesStats stats) {
    if (series.wishlistEntireSeries) return true;
    if (stats.ownedCount < 1 || stats.ownedCount < stats.totalSlots) {
      return true;
    }
    return _slots.any(_slotWish);
  }

  bool _isOneShotView(BookSeries series, List<BookVolumeSlot> physical) {
    if (series.subcategory == BookSubcategory.manga ||
        series.subcategory == BookSubcategory.bd ||
        series.subcategory == BookSubcategory.comics) {
      return false;
    }
    if (series.isStandalone) return true;
    final expected = series.expectedVolumeCount ?? physical.length;
    return physical.length <= 1 && expected <= 1;
  }

  Widget _buildSynopsis(BookSeries series) {
    final text = BookVfEdition.cleanSynopsis(series.description) ?? '';
    if (text.length < 20) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              IconButton(
                visualDensity: VisualDensity.compact,
                tooltip: _synopsisVisible ? 'Masquer le synopsis' : 'Synopsis',
                onPressed: () =>
                    setState(() => _synopsisVisible = !_synopsisVisible),
                icon: const Text('💬', style: TextStyle(fontSize: 18)),
              ),
              if (!_synopsisVisible)
                Text(
                  'Synopsis',
                  style: TextStyle(color: Colors.grey.shade400, fontSize: 12),
                ),
            ],
          ),
          if (_synopsisVisible)
            Align(
              alignment: Alignment.centerLeft,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 900),
                child: LayoutBuilder(
              builder: (context, constraints) {
                final maxChars = BookVfEdition.synopsisMaxCharsForWidth(
                  constraints.maxWidth,
                );
                final pages = BookVfEdition.synopsisPages(
                  text,
                  maxCharsPerPage: maxChars,
                );
                if (pages.isEmpty) return const SizedBox.shrink();
                final page = _synopsisPage.clamp(0, pages.length - 1);
                final last = page >= pages.length - 1;
                return GestureDetector(
                  onTap: pages.length < 2
                      ? null
                      : () => setState(() {
                            _synopsisPage = last ? 0 : page + 1;
                          }),
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 7),
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: const Color(0xFF1E293B),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color:
                                  BookAccent.primary.withValues(alpha: 0.85),
                            ),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 12,
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                AnimatedSwitcher(
                                  duration: const Duration(milliseconds: 220),
                                  child: Text(
                                    pages[page],
                                    key: ValueKey('$page-$maxChars'),
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 13,
                                      height: 1.35,
                                    ),
                                  ),
                                ),
                                if (pages.length > 1) ...[
                                  const SizedBox(height: 6),
                                  Align(
                                    alignment: Alignment.centerRight,
                                    child: Text(
                                      last
                                          ? '↺ Début'
                                          : '▸ Suite (${page + 1}/${pages.length})',
                                      style: const TextStyle(
                                        color: Color(0xFF38BDF8),
                                        fontSize: 12,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ),
                      Positioned(
                        left: 18,
                        top: 0,
                        child: CustomPaint(
                          size: const Size(14, 8),
                          painter: _BubbleTailPainter(
                            fill: const Color(0xFF1E293B),
                            border:
                                BookAccent.primary.withValues(alpha: 0.85),
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              },
                ),
              ),
            ),
        ],
      ),
    );
  }

  List<(String, String)> _languageOptions(BookSubcategory? sub) {
    return switch (sub) {
      BookSubcategory.manga => const [
          ('fr', '🇫🇷 Français (VF)'),
          ('ja', '🇯🇵 Japonais (VO)'),
          ('en', '🇬🇧 Anglais'),
        ],
      BookSubcategory.bd => const [
          ('fr', '🇫🇷 Français (Original)'),
          ('en', '🇬🇧 Anglais'),
          ('other', '🌍 Autre'),
        ],
      _ => const [
          ('fr', '🇫🇷 Français (VF)'),
          ('en', '🇬🇧 Anglais (VO)'),
          ('other', '🌍 Autre'),
        ],
    };
  }

  String _filterLabel(_VolumeFilter f) => switch (f) {
        _VolumeFilter.all => 'Tous (${_countFilter(f)})',
        _VolumeFilter.owned => 'Possédés (${_countFilter(f)})',
        _VolumeFilter.missing => 'Manquants (${_countFilter(f)})',
        _VolumeFilter.toRead => 'À lire (${_countFilter(f)})',
        _VolumeFilter.wishlist => 'Wishlist (${_countFilter(f)})',
      };

  ({String label, Color color}) _seriesRatingChip(
    BookSeries series,
    BookSeriesStats stats,
  ) {
    final pref = SeriesRatingDisplayPref.fromMetadata(series.metadata);
    final global = series.userRating == null
        ? null
        : (series.userRating! > 5
            ? series.userRating! / 2
            : series.userRating!);
    final avg = stats.volumesAverageRating;
    final community = stats.communityRating;
    ({String label, Color color})? pick(SeriesRatingDisplayPref p) {
      switch (p) {
        case SeriesRatingDisplayPref.global:
          if (global == null) return null;
          return (
            label: '★ ${global.toStringAsFixed(1)}',
            color: const Color(0xFF38BDF8),
          );
        case SeriesRatingDisplayPref.average:
          if (avg == null) return null;
          return (
            label: '★ ${avg.toStringAsFixed(1)} (moy.)',
            color: const Color(0xFF38BDF8),
          );
        case SeriesRatingDisplayPref.community:
          if (community == null || community <= 0) return null;
          return (
            label: '★ ${community.toStringAsFixed(1)}',
            color: const Color(0xFFF59E0B),
          );
        case SeriesRatingDisplayPref.auto:
          return null;
      }
    }

    if (pref != SeriesRatingDisplayPref.auto) {
      return pick(pref) ??
          pick(SeriesRatingDisplayPref.global) ??
          pick(SeriesRatingDisplayPref.average) ??
          pick(SeriesRatingDisplayPref.community) ??
          (label: '★ Noter', color: const Color(0xFF38BDF8));
    }
    return pick(SeriesRatingDisplayPref.global) ??
        pick(SeriesRatingDisplayPref.average) ??
        pick(SeriesRatingDisplayPref.community) ??
        (label: '★ Noter', color: const Color(0xFF38BDF8));
  }

  Future<void> _showSeriesValueSheet(
    BookSeries series,
    BookSeriesValueSummary value,
  ) async {
    final title = BookSeriesNormalizer.displaySeriesName(series.name);
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Valeur — $title',
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 16,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  'Valeur de mes ${value.ownedCount} tomes possédés '
                  '(~${formatEuroChip(value.ownedValueNew, compact: false)})',
                ),
                const SizedBox(height: 6),
                Text(
                  'Valeur estimée en occasion (~60 %) : '
                  '~${formatEuroChip(value.ownedValueUsed, compact: false)}',
                ),
                const SizedBox(height: 6),
                Text(
                  value.missingCount == 0
                      ? 'Série complète — rien à compléter.'
                      : 'Budget pour compléter les ${value.missingCount} tomes '
                          'manquants (~${formatEuroChip(value.completeBudget, compact: false)})',
                ),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final e in [
                      ('Fnac', BookSeriesValue.fnacSearchUrl(title)),
                      ('Cultura', BookSeriesValue.culturaSearchUrl(title)),
                      ('Lireka', BookSeriesValue.lirekaSearchUrl(title)),
                      ('Vinted', BookSeriesValue.vintedSearchUrl(title)),
                    ])
                      ActionChip(
                        avatar: const Icon(Icons.open_in_new, size: 16),
                        label: Text(e.$1),
                        onPressed: () => launchUrl(
                          Uri.parse(e.$2),
                          mode: LaunchMode.externalApplication,
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _ratingBadge(String label, Color color, {VoidCallback? onTap}) {
    final child = Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontWeight: FontWeight.w800,
          fontSize: 12,
        ),
      ),
    );
    if (onTap == null) return child;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: child,
    );
  }

  Future<void> _showSeriesRatingSheet(
    BookSeries series,
    BookSeriesStats stats,
  ) async {
    final stored = series.userRating;
    var current = stored == null
        ? null
        : (stored > 5 ? stored / 2 : stored).clamp(0.0, 5.0);
    var pref = SeriesRatingDisplayPref.fromMetadata(series.metadata);
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
            child: StatefulBuilder(
              builder: (ctx, setModal) {
                Future<void> savePref(SeriesRatingDisplayPref next) async {
                  setModal(() => pref = next);
                  final meta = Map<String, dynamic>.from(series.metadata);
                  meta['preferred_rating_display'] = next.dbValue;
                  final updated = series.copyWith(metadata: meta);
                  setState(() => _series = updated);
                  await _service.updateSeries(updated);
                  if (!mounted) return;
                }

                Widget prefRadio(SeriesRatingDisplayPref value, String label) {
                  return RadioListTile<SeriesRatingDisplayPref>(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    value: value,
                    title: Text(label, style: const TextStyle(fontSize: 13)),
                  );
                }

                return SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'Note · ${BookSeriesNormalizer.displaySeriesName(series.name)}',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 16,
                        ),
                      ),
                      const SizedBox(height: 14),
                      const Text(
                        'Note globale',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 8),
                      PrecisionStarRatingBar(
                        rating: current,
                        onChanged: (v) {
                          setModal(() => current = v);
                          final updated = series.copyWith(
                            userRating: v,
                            clearUserRating: v == null,
                          );
                          setState(() => _series = updated);
                          // ignore: unawaited_futures
                          _service.updateSeries(updated);
                        },
                      ),
                      const SizedBox(height: 14),
                      Text(
                        stats.volumesAverageRating == null
                            ? 'Moyenne des tomes — aucune note'
                            : 'Moyenne des tomes : '
                                '${stats.volumesAverageRating!.toStringAsFixed(1)} / 5 '
                                '(${stats.ratedVolumeCount}/${stats.totalSlots})',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      if (stats.volumesAverageRating != null) ...[
                        const SizedBox(height: 6),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: OutlinedButton.icon(
                            onPressed: () {
                              final v = double.parse(
                                stats.volumesAverageRating!
                                    .toStringAsFixed(1),
                              );
                              setModal(() => current = v);
                              final updated =
                                  series.copyWith(userRating: v);
                              setState(() => _series = updated);
                              // ignore: unawaited_futures
                              _service.updateSeries(updated);
                            },
                            icon: const Icon(Icons.copy_rounded, size: 16),
                            label: const Text('Utiliser comme note globale'),
                          ),
                        ),
                      ],
                      const SizedBox(height: 12),
                      Text(
                        stats.communityRating == null
                            ? 'Note communauté — indisponible'
                            : 'Note communauté : ★ ${stats.communityRating!.toStringAsFixed(1)} / 5',
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          color: Color(0xFFF59E0B),
                        ),
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        'Afficher sur la puce ★',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                      RadioGroup<SeriesRatingDisplayPref>(
                        groupValue: pref,
                        onChanged: (v) {
                          if (v != null) savePref(v);
                        },
                        child: Column(
                          children: [
                            prefRadio(
                              SeriesRatingDisplayPref.auto,
                              'Auto (globale → moyenne → communauté)',
                            ),
                            prefRadio(
                              SeriesRatingDisplayPref.global,
                              'Note globale',
                            ),
                            prefRadio(
                              SeriesRatingDisplayPref.average,
                              'Moyenne des tomes',
                            ),
                            prefRadio(
                              SeriesRatingDisplayPref.community,
                              'Note communauté',
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        );
      },
    );
  }

  Widget _buildFilterMenu(Color accent) {
    final narrow = MediaQuery.sizeOf(context).width < 420;
    const emerald = Color(0xFF10B981);
    const pillBg = Color(0xFF1E293B);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          PopupMenuButton<_VolumeFilter>(
            initialValue: _filter,
            onSelected: (f) => setState(() => _filter = f),
            itemBuilder: (_) => [
              for (final f in _VolumeFilter.values)
                PopupMenuItem(
                  value: f,
                  child: Text(_filterLabel(f)),
                ),
            ],
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: pillBg,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: emerald),
              ),
              child: Text(
                narrow
                    ? 'Filtre ▾'
                    : 'Filtre : ${_filterLabel(_filter)} ▾',
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                  color: Colors.white,
                ),
              ),
            ),
          ),
          Material(
            color: pillBg,
            borderRadius: BorderRadius.circular(20),
            child: InkWell(
              onTap: _markRangeOwned,
              borderRadius: BorderRadius.circular(20),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: emerald),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.checklist_rtl,
                        size: 16, color: Colors.white),
                    const SizedBox(width: 6),
                    Text(
                      narrow ? 'Par lot' : 'Sélection par lot',
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox.shrink(),
        ],
      ),
    );
  }

  /// Frise hybride : barre statut 4px + corps note IMDb (ou gris).
  /// Au-delà de 14 tomes : aperçu 2 lignes + bouton étendre.
  Widget _buildHybridFrise(List<BookVolumeSlot> slots, Color accent) {
    if (slots.isEmpty) return const SizedBox.shrink();
    const previewLimit = 14;
    final collapsed = slots.length > previewLimit && !_friseExpanded;
    final shown = collapsed ? slots.take(previewLimit).toList() : slots;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Frise',
            style: TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: 12,
              color: Colors.grey.shade400,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 4,
            runSpacing: 4,
            children: [
              for (final slot in shown) _friseCell(slot),
            ],
          ),
          if (slots.length > previewLimit)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () =>
                    setState(() => _friseExpanded = !_friseExpanded),
                icon: Icon(
                  _friseExpanded
                      ? Icons.keyboard_arrow_up
                      : Icons.keyboard_arrow_down,
                  size: 18,
                ),
                label: Text(
                  _friseExpanded
                      ? '🔼 Réduire la frise'
                      : '🔽 Voir toute la frise (${slots.length} tomes)',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _friseCell(BookVolumeSlot slot) {
    final owned = _slotOwned(slot);
    final read = _slotRead(slot);
    final wish = _slotWish(slot);
    final loaned = _slotLoaned(slot);
    final note = _slotRating(slot);
    final centerBg = loaned
        ? const Color(0xFFF59E0B).withValues(alpha: 0.28)
        : owned
            ? const Color(0xFF047857) // Vert émeraude opaque — contraste Tx
            : const Color(0xFF1E293B);
    final border = wish
        ? const Color(0xFFA855F7)
        : loaned
            ? const Color(0xFFF59E0B)
            : owned
                ? const Color(0xFF10B981)
                : const Color(0xFF334155);
    return SizedBox(
      width: 46,
      height: 58,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: border, width: wish ? 2 : 1.5),
        ),
        child: Column(
          children: [
            // Zone haute = Lecture
            Material(
              color: read ? const Color(0xFFF59E0B) : const Color(0xFF334155),
              borderRadius: const BorderRadius.vertical(top: Radius.circular(4.5)),
              child: InkWell(
                onTap: () => _toggleRead(slot),
                borderRadius:
                    const BorderRadius.vertical(top: Radius.circular(4.5)),
                child: SizedBox(
                  height: 14,
                  width: double.infinity,
                  child: Icon(
                    Icons.remove_red_eye,
                    size: 10,
                    color: read ? Colors.white : Colors.white38,
                  ),
                ),
              ),
            ),
            // Zone centrale : clic = Possédé, appui long = fiche technique
            Expanded(
              child: Material(
                color: centerBg,
                child: InkWell(
                  onTap: () => _toggleOwned(slot),
                  onLongPress: () => _onCardTap(slot),
                  child: Center(
                    child: Text(
                      'T${slot.volume.displayNumber}',
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            // Zone basse = Note
            Material(
              color: note != null ? ratingColor(note) : const Color(0xFF0F172A),
              borderRadius:
                  const BorderRadius.vertical(bottom: Radius.circular(4.5)),
              child: InkWell(
                onTap: () => _openVolumeRatingPicker(slot),
                borderRadius:
                    const BorderRadius.vertical(bottom: Radius.circular(4.5)),
                child: SizedBox(
                  height: 14,
                  width: double.infinity,
                  child: Center(
                    child: note != null
                        ? Text(
                            note.toStringAsFixed(1),
                            style: const TextStyle(
                              fontSize: 8,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                            ),
                          )
                        : const Text(
                            '☆',
                            style: TextStyle(
                              fontSize: 9,
                              color: Colors.white38,
                            ),
                          ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openVolumeRatingPicker(BookVolumeSlot slot) async {
    var current = _slotRating(slot);
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          child: StatefulBuilder(
            builder: (ctx, setModal) {
              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Note · Tome ${slot.volume.displayNumber}',
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 16,
                    ),
                  ),
                  const SizedBox(height: 12),
                  PrecisionStarRatingBar(
                    rating: current,
                    onChanged: (v) {
                      setModal(() => current = v);
                      _setVolumeRating(slot, v);
                    },
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  ({int maxVf, int? firstUpcomingVf}) _vfExtent() {
    var maxVf = 0;
    int? firstUpcoming;
    for (final s in _slots) {
      if (s.volume.isHorsSerie || s.volume.isChapterOrScan) continue;
      final n = s.volume.volumeNumber.round();
      if (n < 1) continue;
      final md = BookSeriesService.isMangaDexCoverUrl(s.volume.coverUrl);
      if (s.volume.isUpcoming && !md) {
        if (firstUpcoming == null || n < firstUpcoming) firstUpcoming = n;
        if (n > maxVf) maxVf = n;
        continue;
      }
      if (!md && (s.volume.coverUrl != null || s.volume.publishedDate != null)) {
        if (n > maxVf) maxVf = n;
      }
    }
    return (maxVf: maxVf, firstUpcomingVf: firstUpcoming);
  }

  bool get _vfRunComplete =>
      _series?.subcategory == BookSubcategory.manga &&
      _series?.metadata['vf_complete'] == true;

  bool _slotNotYetInFrance(
    BookVolumeSlot slot, {
    required int maxVf,
    int? firstUpcomingVf,
  }) {
    if (slot.volume.isHorsSerie || slot.volume.isChapterOrScan) return false;
    final n = slot.volume.volumeNumber.round();
    if (_vfRunComplete) {
      final total = _series?.expectedVolumeCount;
      if (total == null || total < 1 || n <= total) return false;
    }
    if (firstUpcomingVf != null && n > firstUpcomingVf) return true;
    return maxVf > 0 && n > maxVf;
  }

  bool _slotShowsVoCover(
    BookVolumeSlot slot, {
    required int maxVf,
    int? firstUpcomingVf,
  }) {
    if (_slotNotYetInFrance(
      slot,
      maxVf: maxVf,
      firstUpcomingVf: firstUpcomingVf,
    )) {
      return false;
    }
    return BookSeriesService.isMangaDexCoverUrl(slot.volume.coverUrl);
  }

  Widget _buildCoverGrid(
    List<BookVolumeSlot> slots,
    Color accent, {
    bool chapterBadge = false,
    bool asSliver = false,
  }) {
    if (slots.isEmpty) {
      final empty = Padding(
        padding: const EdgeInsets.all(24),
        child: Text(
          'Aucun tome pour ce filtre.',
          style: TextStyle(color: Colors.grey.shade500),
          textAlign: TextAlign.center,
        ),
      );
      return asSliver ? SliverToBoxAdapter(child: empty) : empty;
    }

    const delegate = SliverGridDelegateWithMaxCrossAxisExtent(
      maxCrossAxisExtent: 150,
      childAspectRatio: 0.52,
      mainAxisSpacing: 12,
      crossAxisSpacing: 12,
    );

    Widget tileBuilder(BuildContext ctx, int i) {
        final vf = _vfExtent();
        final slot = slots[i];
        final owned = _slotOwned(slot);
        final read = _slotRead(slot);
        final wish = _slotWish(slot);
        final loaned = _slotLoaned(slot);
        final onFive = _slotRating(slot);
        final key = _slotKeys.putIfAbsent(slot.volume.id, GlobalKey.new);
        final coverUrl = slot.volume.coverUrl ?? slot.item?.imageUrl;
        final isChapter = chapterBadge || slot.volume.isChapterOrScan;
        final showJp = _series?.subcategory == BookSubcategory.manga;
        final japanOnly = showJp &&
            !isChapter &&
            _slotNotYetInFrance(
              slot,
              maxVf: vf.maxVf,
              firstUpcomingVf: vf.firstUpcomingVf,
            );
        final voCover = showJp &&
            !isChapter &&
            _slotShowsVoCover(
              slot,
              maxVf: vf.maxVf,
              firstUpcomingVf: vf.firstUpcomingVf,
            );
        final upcoming = !isChapter && slot.volume.isUpcoming;
        final jpBadge = upcoming
            ? (slot.volume.upcomingLabel ?? '⏳ À paraître')
            : japanOnly
                ? '🇯🇵 Paru au Japon'
                : (voCover ? '🇯🇵 Couv. VO (Japon)' : null);
        final editionBadge = slot.volume.editionBadge;
        final borderColor = isChapter
            ? Colors.red.shade400
            : wish
                ? const Color(0xFFA855F7)
                : loaned
                    ? const Color(0xFFF59E0B)
                    : owned
                        ? const Color(0xFF26A69A)
                        : Colors.transparent;

        return KeyedSubtree(
          key: key,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: () => _onCardTap(slot),
                    borderRadius: BorderRadius.circular(10),
                    child: Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: borderColor,
                          width: (wish || owned || isChapter || loaned) ? 2 : 0,
                        ),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          Builder(
                            builder: (context) {
                              // Couverture pleine couleur seulement si possédé
                              // (lu sans posséder reste grisé).
                              final cover = coverUrl != null &&
                                      coverUrl.isNotEmpty
                                  ? CollectionCoverImage(
                                      url: coverUrl,
                                      bookCover: true,
                                      compact: true,
                                      fit: BoxFit.cover,
                                    )
                                  : ColoredBox(
                                      color: Colors.grey.shade800,
                                      child: Center(
                                        child: Text(
                                          isChapter
                                              ? 'Ch.${slot.volume.displayNumber}'
                                              : 'T${slot.volume.displayNumber}',
                                          style: const TextStyle(
                                            fontWeight: FontWeight.bold,
                                            fontSize: 18,
                                          ),
                                        ),
                                      ),
                                    );
                              if (owned) return cover;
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
                          if (isChapter)
                            Positioned(
                              top: 6,
                              right: 6,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.red.shade700,
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: const Text(
                                  'SCAN',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 9,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                              ),
                            ),
                          if (!isChapter && onFive != null)
                            Positioned(
                              top: 6,
                              right: 6,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xE60F172A),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: ratingBadgeBorderColor(onFive),
                                    width: 1.5,
                                  ),
                                ),
                                child: Text.rich(
                                  TextSpan(
                                    children: [
                                      TextSpan(
                                        text: '★ ',
                                        style: TextStyle(
                                          fontSize: 10,
                                          fontWeight: FontWeight.w900,
                                          color: ratingBadgeStarColor(onFive),
                                        ),
                                      ),
                                      TextSpan(
                                        text: onFive.toStringAsFixed(1),
                                        style: const TextStyle(
                                          fontSize: 10,
                                          fontWeight: FontWeight.w700,
                                          color: Colors.white,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          if (jpBadge != null)
                            Positioned(
                              top: 6,
                              left: 6,
                              right: upcoming ? 6 : null,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: upcoming
                                      ? Colors.blueGrey.shade700
                                      : const Color(0xFF1B2838),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  jpBadge,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 9,
                                    fontWeight: FontWeight.w800,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                            ),
                          if (loaned && owned)
                            Positioned(
                              left: 4,
                              right: 4,
                              bottom: 4,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xE6B45309),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  'Prêté à ${slot.item?.loaneeDisplayName ?? '…'}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 9,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ),
                          if (editionBadge != null)
                            Positioned(
                              top: jpBadge != null ? 40 : 6,
                              left: 6,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFC9A227),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  editionBadge,
                                  style: const TextStyle(
                                    fontSize: 9,
                                    fontWeight: FontWeight.w900,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                            ),
                          if (loaned)
                            Positioned(
                              top: 6,
                              left: jpBadge != null ? null : 6,
                              right: jpBadge != null ? 6 : null,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFF59E0B)
                                      .withValues(alpha: 0.92),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: const Text(
                                  '🤝 Prêté',
                                  style: TextStyle(
                                    fontSize: 9,
                                    fontWeight: FontWeight.w900,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.fromLTRB(4, 6, 4, 4),
                decoration: const BoxDecoration(
                  color: Color(0xFF0F172A),
                  borderRadius: BorderRadius.vertical(
                    bottom: Radius.circular(8),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Tome ${slot.volume.displayNumber}',
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 11,
                              color: Colors.white,
                            ),
                          ),
                        ),
                        if (wish)
                          const Text(
                            '♡',
                            style: TextStyle(
                              color: Color(0xFFA855F7),
                              fontSize: 12,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Expanded(
                          child: BookVolumeActionChip(
                            label: owned ? '✓ Possédé' : '+ Possédé',
                            color: owned
                                ? const Color(0xFF26A69A)
                                : Colors.white12,
                            onTap: () => _toggleOwned(slot),
                          ),
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: BookVolumeActionChip(
                            label: read ? '👁 Lu' : '👁 Non lu',
                            color:
                                read ? Colors.amber.shade800 : Colors.white12,
                            onTap: () => _toggleRead(slot),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
    }

    if (asSliver) {
      return SliverPadding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
        sliver: SliverGrid(
          gridDelegate: delegate,
          delegate: SliverChildBuilderDelegate(
            tileBuilder,
            childCount: slots.length,
            addAutomaticKeepAlives: false,
          ),
        ),
      );
    }

    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: slots.length,
      gridDelegate: delegate,
      itemBuilder: tileBuilder,
    );
  }

  Widget _sheetActionButton({
    required bool active,
    required Color activeColor,
    required String activeLabel,
    required String idleLabel,
    required VoidCallback onTap,
  }) {
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(10),
    );
    if (active) {
      return FilledButton(
        onPressed: onTap,
        style: FilledButton.styleFrom(
          backgroundColor: activeColor,
          foregroundColor: Colors.white,
          visualDensity: VisualDensity.compact,
          shape: shape,
        ),
        child: Text(activeLabel),
      );
    }
    return OutlinedButton(
      onPressed: onTap,
      style: OutlinedButton.styleFrom(
        visualDensity: VisualDensity.compact,
        shape: shape,
      ),
      child: Text(idleLabel),
    );
  }

  List<CollectionItem> get _ownedVolumeItems => [
        for (final slot in _slots)
          if (_slotOwned(slot) &&
              slot.item != null &&
              !slot.item!.id.startsWith('local-'))
            slot.item!,
      ];

  Future<void> _openSeriesLocation() async {
    final owned = _ownedVolumeItems;
    if (owned.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Ajoute au moins un tome possédé pour définir un lieu',
          ),
        ),
      );
      return;
    }
    await showBookLocationSheet(
      context,
      ownedVolumes: owned,
      seriesName: _series?.name,
    );
    if (mounted) await _reloadAfterMutation();
  }

  Future<void> _openVolumeWhereabouts(BookVolumeSlot slot) async {
    final item = slot.item;
    if (item == null || item.id.startsWith('local-') || item.isWishlist) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Ajoute au moins un tome possédé pour définir un lieu',
          ),
        ),
      );
      return;
    }
    await showBookLocationSheet(
      context,
      ownedVolumes: [item],
      seriesName: slot.volume.displayTitle,
    );
    if (mounted) await _reloadAfterMutation();
  }

  Future<void> _lendSlots(List<BookVolumeSlot> slots) async {
    final lendable = lendableOwnedSlots(slots);
    if (lendable.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Aucun tome possédé à prêter.')),
      );
      return;
    }
    final title = lendable.length == 1
        ? lendable.first.volume.displayTitle
        : '${lendable.length} tomes';
    final target = await showLoanItemDialog(context: context, itemTitle: title);
    if (target == null || !mounted) return;
    try {
      final n = await lendBookSlots(
        slots: lendable,
        target: target,
        writer: LoanServiceBookWriter(),
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(n == 1 ? 'Tome prêté' : '$n tomes prêtés')),
      );
      await _reloadAfterMutation();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Prêt impossible : $e')),
      );
    }
  }

  Future<void> _lendVolumeRange({required int from, required int to}) {
    return _lendSlots(
      slotsInVolumeRange(_slots, fromVolume: from, toVolume: to),
    );
  }

  Future<void> _returnSlot(BookVolumeSlot slot) async {
    final item = slot.item;
    if (item == null || !item.isOnLoan) return;
    try {
      await LoanServiceBookWriter().returnItem(item.id);
      if (!mounted) return;
      await _reloadAfterMutation();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Retour impossible : $e')),
      );
    }
  }

  Widget _buildVolumeDrawer(
    BookVolumeSlot slot,
    Color accent, {
    bool inSheet = false,
    VoidCallback? onSheetChanged,
  }) {
    final owned = _slotOwned(slot);
    final read = _slotRead(slot);
    final loaned = _slotLoaned(slot);
    final wish = _slotWish(slot);
    final edition = slot.volume.edition;
    final upcoming = slot.volume.upcomingLabel;
    final vf = _vfExtent();
    final showJp = _series?.subcategory == BookSubcategory.manga;
    final japanOnly = showJp &&
        _slotNotYetInFrance(
      slot,
      maxVf: vf.maxVf,
      firstUpcomingVf: vf.firstUpcomingVf,
    );
    final voCover = showJp &&
        _slotShowsVoCover(
      slot,
      maxVf: vf.maxVf,
      firstUpcomingVf: vf.firstUpcomingVf,
    );
    final lang = slot.volume.editionLanguage;
    return Card(
      margin: inSheet
          ? EdgeInsets.zero
          : const EdgeInsets.fromLTRB(12, 12, 12, 0),
      elevation: inSheet ? 0 : null,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            GestureDetector(
              onTap: () => _openCover(slot.volume.coverUrl),
              child: ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: SizedBox(
                width: 72,
                height: 104,
                child: slot.volume.coverUrl != null
                    ? CollectionCoverImage(
                        url: slot.volume.coverUrl!,
                        bookCover: true,
                        fit: BoxFit.cover,
                      )
                    : ColoredBox(
                        color: Colors.grey.shade800,
                        child: Center(
                          child: Text(
                            'T${slot.volume.displayNumber}',
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                        ),
                      ),
              ),
            ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    slot.volume.displayTitle,
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 15,
                    ),
                  ),
                  if (upcoming != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      upcoming,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF90A4AE),
                      ),
                    ),
                  ] else if (japanOnly) ...[
                    const SizedBox(height: 4),
                    const Text(
                      '🇯🇵 Paru au Japon',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF90A4AE),
                      ),
                    ),
                  ] else if (voCover) ...[
                    const SizedBox(height: 4),
                    const Text(
                      '🇯🇵 Couv. VO (Japon)',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF90A4AE),
                      ),
                    ),
                  ],
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      _sheetActionButton(
                        active: owned,
                        activeColor: const Color(0xFF0D9488),
                        activeLabel: '✓ Possédé',
                        idleLabel: '+ Possédé',
                        onTap: () {
                          _toggleOwned(slot);
                          onSheetChanged?.call();
                        },
                      ),
                      _sheetActionButton(
                        active: read,
                        activeColor: const Color(0xFF1565C0),
                        activeLabel: '✓ Lu',
                        idleLabel: '👁 Non lu',
                        onTap: () {
                          _toggleRead(slot);
                          onSheetChanged?.call();
                        },
                      ),
                      _sheetActionButton(
                        active: wish,
                        activeColor: const Color(0xFF6A1B9A),
                        activeLabel: '♥ Wishlist',
                        idleLabel: '♡ Wishlist',
                        onTap: () {
                          _toggleWishlist(slot);
                          onSheetChanged?.call();
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Édition',
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.grey.shade400,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final e in BookVolumeEdition.values)
                        ChoiceChip(
                          label: Text(
                            e.label,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: edition == e
                                  ? FontWeight.w800
                                  : FontWeight.w500,
                              color: edition == e ? Colors.white : null,
                            ),
                          ),
                          selected: edition == e,
                          selectedColor: accent,
                          checkmarkColor: Colors.white,
                          onSelected: (_) {
                            _setEdition(slot, e);
                            onSheetChanged?.call();
                          },
                          visualDensity: VisualDensity.compact,
                          materialTapTargetSize:
                              MaterialTapTargetSize.shrinkWrap,
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Langue de l\'exemplaire',
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.grey.shade400,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final opt in _languageOptions(_series?.subcategory))
                        ChoiceChip(
                          label: Text(
                            opt.$2,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight:
                                  lang == opt.$1 ? FontWeight.w800 : FontWeight.w500,
                              color: lang == opt.$1 ? Colors.white : null,
                            ),
                          ),
                          selected: lang == opt.$1,
                          selectedColor: accent,
                          checkmarkColor: Colors.white,
                          onSelected: (_) {
                            _setEditionLanguage(slot, opt.$1);
                            onSheetChanged?.call();
                          },
                          visualDensity: VisualDensity.compact,
                          materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Note /5',
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.grey.shade400,
                    ),
                  ),
                  PrecisionStarRatingBar(
                    starSize: 28,
                    rating: _slotRating(slot),
                    onChanged: (v) {
                      _setVolumeRating(slot, v);
                      onSheetChanged?.call();
                    },
                  ),
                  if (owned) ...[
                    const SizedBox(height: 8),
                    if (loaned)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Text(
                          'Prêté à ${slot.item?.loaneeDisplayName ?? '…'}',
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            color: Color(0xFFF59E0B),
                          ),
                        ),
                      ),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        OutlinedButton.icon(
                          onPressed: () => _openVolumeWhereabouts(slot),
                          icon: const Icon(Icons.place_outlined, size: 16),
                          label: const Text('Lieu / bibliothèque'),
                        ),
                        if (loaned)
                          FilledButton.tonal(
                            onPressed: () => _returnSlot(slot),
                            child: const Text('Marquer rendu'),
                          )
                        else
                          FilledButton.tonal(
                            onPressed: () => _lendSlots([slot]),
                            child: const Text('Prêter'),
                          ),
                      ],
                    ),
                    if (_slotWish(slot) || !_slotOwned(slot))
                      BookFriendsWhoHave(
                        seriesName: _series?.name ?? '',
                        volumeItem: slot.item,
                        volumeNumber: slot.volume.volumeNumber.round(),
                      ),
                  ] else if (wish || !_slotOwned(slot))
                    BookFriendsWhoHave(
                      seriesName: _series?.name ?? '',
                      volumeItem: slot.item,
                      volumeNumber: slot.volume.volumeNumber.round(),
                    ),
                  TextButton.icon(
                    onPressed: () => _setSeriesCoverFrom(slot),
                    icon: const Icon(Icons.image, size: 16),
                    label: const Text('Définir comme couverture de la série'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _editExpectedCount() async {
    final series = _series!;
    final controller = TextEditingController(
      text: '${series.expectedVolumeCount ?? _slots.length}',
    );
    final result = await showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Nombre de tomes'),
        content: TextField(
          controller: controller,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'Total estimé'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () {
              final n = int.tryParse(controller.text.trim());
              Navigator.pop(ctx, n);
            },
            child: const Text('OK'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (result == null || result < 1 || !mounted) return;
    await _service.ensureVolumeSlots(series.id, result);
    if (!mounted) return;
    await _service.updateSeries(
      series.copyWith(expectedVolumeCount: result),
    );
    if (mounted) await _load(silent: true, force: true);
  }

  Future<void> _unfollowFromWishlist(BookSeries series) async {
    final ok = await confirmRemoveSeriesFromWishlist(
      context,
      seriesName: BookSeriesNormalizer.displaySeriesName(series.name),
    );
    if (!ok || !mounted) return;
    try {
      await _service.deleteSeriesAndOwnedVolumes(series.id);
      BooksCollectionCache.instance.clear();
      _markDirty();
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      _showMutationError(e, 'Impossible de retirer la série de la wishlist');
    }
  }

  Future<void> _confirmDelete(BookSeries series) async {
    final stats = _stats;
    final owned = stats?.ownedCount ?? 0;
    final readOrRated = (_slots.where((s) => _slotRead(s) || _slotRating(s) != null).length);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Supprimer la série ?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '« ${BookSeriesNormalizer.displaySeriesName(series.name)} »',
              textAlign: TextAlign.center,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            if (owned > 0 || readOrRated > 0) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFF7F1D1D).withValues(alpha: 0.35),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: const Color(0xFFEF4444)),
                ),
                child: Text(
                  '⚠️ Tu as $owned tome(s) possédé(s) et $readOrRated tome(s) '
                  'lu(s)/noté(s) dans « ${BookSeriesNormalizer.displaySeriesName(series.name)} ». '
                  'La suppression effacera définitivement ces données de ta collection.',
                  style: const TextStyle(fontSize: 13),
                ),
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Annuler'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(
              foregroundColor: const Color(0xFFEF4444),
            ),
            child: const Text('Supprimer'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await _service.deleteSeriesAndOwnedVolumes(series.id);
    if (!mounted) return;
    BooksCollectionCache.instance.clear();
    _markDirty();
    Navigator.pop(context, true);
  }
}

class _BubbleTailPainter extends CustomPainter {
  final Color fill;
  final Color border;

  const _BubbleTailPainter({required this.fill, required this.border});

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(0, size.height)
      ..lineTo(size.width * 0.25, 0)
      ..lineTo(size.width, size.height)
      ..close();
    canvas.drawPath(path, Paint()..color = fill);
    canvas.drawPath(
      path,
      Paint()
        ..color = border
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );
  }

  @override
  bool shouldRepaint(covariant _BubbleTailPainter oldDelegate) =>
      oldDelegate.fill != fill || oldDelegate.border != border;
}

/// Puce tome (Possédé / Lu) — curseur main et survol sur Web.
class BookVolumeActionChip extends StatefulWidget {
  final String label;
  final Color color;
  final VoidCallback onTap;

  const BookVolumeActionChip({
    super.key,
    required this.label,
    required this.color,
    required this.onTap,
  });

  @override
  State<BookVolumeActionChip> createState() => _BookVolumeActionChipState();
}

class _BookVolumeActionChipState extends State<BookVolumeActionChip> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: Material(
        color: Color.lerp(
          widget.color,
          Colors.white,
          _hover ? 0.12 : 0,
        ),
        borderRadius: BorderRadius.circular(6),
        child: InkWell(
          onTap: widget.onTap,
          borderRadius: BorderRadius.circular(6),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Text(
              widget.label,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 9,
                fontWeight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
