import 'dart:async';

import 'package:flutter/material.dart';

import '../constants/book_accent.dart';
import '../coordinators/book_item_add_coordinator.dart';
import '../models/collection_category.dart';
import '../services/book_series_service.dart';
import '../services/books_collection_cache.dart';
import '../services/books_migration_service.dart';
import '../services/collection_refresh.dart';
import '../services/image_resume_service.dart';
import '../widgets/books_hub/books_hub_common.dart';
import '../widgets/books_hub/books_hub_data.dart';
import '../widgets/books_hub/books_hub_view.dart';
import '../widgets/books_hub/books_library_page.dart';
import '../widgets/category_hub_header.dart';
import 'book/book_discover_screen.dart';
import 'book/book_hub_screen.dart';
import 'book/book_reading_pile_screen.dart';
import 'book/user_lists_hub_screen.dart';
import 'book_series_detail_screen.dart';
import 'collection_change_history_screen.dart';

/// Accueil Livres — la bibliothèque : lecture en cours, pile, étagère.
class BooksCollectionScreen extends StatefulWidget {
  const BooksCollectionScreen({
    super.key,
    this.debugEntries,
    this.debugOnOpen,
  });

  /// Injection tests : collection locale, sans Supabase.
  final List<CachedSeriesEntry>? debugEntries;

  /// Injection tests : reçoit la cible au lieu de l'ouvrir
  /// (`collection`, `series:<id>`, `search:<texte>`, `scan`, `read:<id>:<n>`).
  final ValueChanged<String>? debugOnOpen;

  @override
  State<BooksCollectionScreen> createState() => _BooksCollectionScreenState();
}

class _BooksCollectionScreenState extends State<BooksCollectionScreen> {
  BooksHubData? _data;
  bool _loading = true;
  bool _failed = false;
  int _request = 0;
  Timer? _refreshDebounce;

  bool get _injected => widget.debugEntries != null;

  @override
  void initState() {
    super.initState();
    final injected = widget.debugEntries;
    if (injected != null) {
      _data = BooksHubData.fromEntries(injected);
      _loading = false;
      return;
    }
    // Affichage immédiat depuis la mémoire, puis relecture.
    final cached = BooksCollectionCache.instance.entries;
    if (cached != null && cached.isNotEmpty) {
      _data = BooksHubData.fromEntries(cached);
    }
    CollectionRefresh.instance.addListener(_onCollectionRefresh);
    _load(force: !BooksCollectionCache.instance.isFresh);
    unawaited(_migrate());
  }

  @override
  void didUpdateWidget(BooksCollectionScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    final injected = widget.debugEntries;
    if (injected != null && injected != oldWidget.debugEntries) {
      _data = BooksHubData.fromEntries(injected);
    }
  }

  @override
  void dispose() {
    _refreshDebounce?.cancel();
    if (!_injected) {
      CollectionRefresh.instance.removeListener(_onCollectionRefresh);
    }
    super.dispose();
  }

  Future<void> _migrate() async {
    try {
      final changed = await BooksMigrationService.runIfNeeded();
      if (changed > 0 && mounted) await _load(force: true);
    } catch (e) {
      debugPrint('Migration livres: $e');
    }
  }

  void _onCollectionRefresh() {
    _refreshDebounce?.cancel();
    _refreshDebounce = Timer(const Duration(milliseconds: 350), () {
      if (!mounted) return;
      // Cache livres déjà à jour : reconstruire l'UI sans PostgREST.
      if (BooksCollectionCache.instance.isFresh) {
        final cached = BooksCollectionCache.instance.entries;
        if (cached != null) {
          setState(() => _data = BooksHubData.fromEntries(cached));
        }
        return;
      }
      _load();
    });
  }

  Future<void> _load({bool force = false}) async {
    if (_injected) return;
    final request = ++_request;
    if (!force && BooksCollectionCache.instance.isFresh) {
      final cached = BooksCollectionCache.instance.entries;
      if (cached != null && mounted) {
        setState(() {
          _data = BooksHubData.fromEntries(cached);
          _loading = false;
          _failed = false;
        });
      }
      return;
    }
    if (mounted) setState(() => _loading = _data == null);
    try {
      final service = BookSeriesService();
      final bundle = await service.fetchCollectionBundle(force: force);
      final entries = [
        for (final series in bundle.series)
          CachedSeriesEntry(
            series: series,
            volumes: bundle.volumesBySeries[series.id] ?? const [],
            items: bundle.itemsBySeries[series.id] ?? const [],
            stats: service.computeStats(
              series: series,
              volumes: bundle.volumesBySeries[series.id] ?? const [],
              items: bundle.itemsBySeries[series.id] ?? const [],
            ),
          ),
      ];
      if (!mounted || request != _request) return;
      BooksCollectionCache.instance.put(entries);
      setState(() {
        _data = BooksHubData.fromEntries(entries);
        _loading = false;
        _failed = false;
      });
    } catch (e) {
      debugPrint('Accueil livres: $e');
      if (!mounted || request != _request) return;
      setState(() {
        _loading = false;
        _failed = true;
      });
    }
  }

  Future<void> _refresh() async {
    if (_injected) return;
    await ImageResumeService.instance.retryFailedCovers();
    await _load(force: true);
  }

  Future<void> _push(Widget page) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => page));
    if (mounted) await _load();
  }

  Future<void> _open(BooksHubDestination destination) async {
    final debug = widget.debugOnOpen;
    if (debug != null) return debug(destination.name);
    await _push(
      switch (destination) {
        BooksHubDestination.collection => const BooksLibraryPage(),
        BooksHubDestination.wishlist => const BooksLibraryPage(initialTab: 1),
        BooksHubDestination.readingPile =>
          const BookReadingPileScreen(initialTab: 0),
        BooksHubDestination.holes =>
          const BookReadingPileScreen(initialTab: 1),
        BooksHubDestination.discover => const BookDiscoverScreen(),
        BooksHubDestination.readingHub => const BookHubScreen(),
        BooksHubDestination.lists => const UserListsHubScreen(),
        BooksHubDestination.history => const CollectionChangeHistoryScreen(
            category: CollectionCategory.book,
          ),
      },
    );
  }

  Future<void> _openSeries(BooksHubSeries series) async {
    final debug = widget.debugOnOpen;
    if (debug != null) return debug('series:${series.id}');
    final mutated = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => BookSeriesDetailScreen(seriesId: series.id),
      ),
    );
    if (!mounted) return;
    if (mutated == true) {
      await _load(force: true);
    } else {
      await _load();
    }
  }

  Future<void> _searchCatalog(String? query) async {
    final debug = widget.debugOnOpen;
    if (debug != null) return debug('search:${query ?? ''}');
    await BookItemAddCoordinator(context).openSearch(initialQuery: query);
    if (mounted) await _load();
  }

  Future<void> _scanIsbn() async {
    final debug = widget.debugOnOpen;
    if (debug != null) return debug('scan');
    await BookItemAddCoordinator(context).scanIsbn();
    if (mounted) await _load();
  }

  Future<void> _markRead(BooksHubSeries series, int number) async {
    final debug = widget.debugOnOpen;
    if (debug != null) return debug('read:${series.id}:$number');
    final messenger = ScaffoldMessenger.of(context);
    try {
      await BookSeriesService().markVolumesRead(
        series: series.series,
        fromVolume: number,
        toVolume: number,
      );
      CollectionRefresh.instance.bump(category: 'book');
      messenger.showSnackBar(
        SnackBar(content: Text('${series.title} · tome $number marqué lu')),
      );
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(content: Text('Impossible de marquer le tome lu : $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final actions = BooksHubActions(
      open: _open,
      openSeries: _openSeries,
      searchCatalog: _searchCatalog,
      scanIsbn: _scanIsbn,
      markRead: _markRead,
    );
    return Scaffold(
      backgroundColor: Theme.of(context).brightness == Brightness.dark
          ? const Color(0xFF121214)
          : null,
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _searchCatalog(null),
        mouseCursor: SystemMouseCursors.click,
        backgroundColor: BookAccent.primary,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: const Text('Ajouter'),
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const CategoryHubHeader(
            title: 'Mes livres',
            accentColor: BookAccent.primary,
            alwaysShowNavigation: true,
          ),
          Expanded(
            child: BooksHubView(
              data: _data,
              loading: _loading,
              failed: _failed,
              actions: actions,
              onRefresh: _refresh,
            ),
          ),
        ],
      ),
    );
  }
}
