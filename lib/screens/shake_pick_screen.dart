import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:sensors_plus/sensors_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/collection_category.dart';
import '../models/collection_item.dart';
import '../utils/active_categories.dart';
import '../utils/boardgame_display.dart';
import '../utils/collection_item_filters.dart';
import '../utils/supabase_embeds.dart';
import '../utils/collection_item_scope.dart';
import '../utils/french_plural.dart';
import '../utils/holder_filter.dart';
import '../utils/shake_pick_filters.dart';
import '../widgets/app_app_bar.dart';
import '../widgets/bgg_network_image.dart';
import 'finger_team_pick_screen.dart';
import 'item_detail_screen.dart';

/// Secoue le téléphone (mobile) ou appuie sur le bouton pour tirer un jeu au hasard.
class ShakePickScreen extends StatefulWidget {
  final CollectionCategory? category;

  const ShakePickScreen({super.key, this.category});

  @override
  State<ShakePickScreen> createState() => _ShakePickScreenState();
}

class _ShakePickScreenState extends State<ShakePickScreen>
    with SingleTickerProviderStateMixin {
  final _random = Random();
  List<CollectionItem> _deck = [];
  String _deckKey = '';

  /// Mélange Fisher-Yates sur une instance de [Random] réutilisée,
  /// puis pioche sans remise jusqu'à épuisement du filtre.
  CollectionItem _drawFair(List<CollectionItem> pool) {
    final key = pool.map((e) => e.id).join('\u0001');
    if (_deck.isEmpty || _deckKey != key) {
      _deck = List<CollectionItem>.of(pool);
      _deckKey = key;
      for (var i = _deck.length - 1; i > 0; i--) {
        final j = _random.nextInt(i + 1);
        final swap = _deck[i];
        _deck[i] = _deck[j];
        _deck[j] = swap;
      }
    }
    return _deck.removeLast();
  }
  List<CollectionItem> _allCandidates = [];
  ShakePickFilters _filters = const ShakePickFilters();
  CollectionCategory? _categoryFilter;
  Set<CollectionCategory> _activeCategories = CollectionCategory.defaultActive;
  CollectionItem? _picked;
  bool _loading = true;
  bool _picking = false;
  StreamSubscription<UserAccelerometerEvent>? _accelSub;
  int _lastShakeMs = 0;

  late AnimationController _pulseController;

  List<CollectionItem> get _filtered => _allCandidates
      .where(_filters.matches)
      .toList();

  List<HolderFilterOption> get _holderOptions =>
      buildHolderFilterOptions(_allCandidates);

  @override
  void initState() {
    super.initState();
    _categoryFilter = widget.category;
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    )..repeat(reverse: true);
    _loadCandidates();
    if (!kIsWeb) _startShakeListener();
  }

  @override
  void dispose() {
    _accelSub?.cancel();
    _pulseController.dispose();
    super.dispose();
  }

  Future<void> _loadCandidates() async {
    setState(() => _loading = true);
    try {
      final userId = CollectionItemScope.currentUserId;
      if (userId == null) {
        _allCandidates = [];
        return;
      }

      var personalQuery = CollectionItemScope.personal(
        Supabase.instance.client
            .from('collection_items')
            .select(SupabaseEmbeds.collectionItemList)
            .eq('is_wishlist', false)
            .eq('is_sold', false)
            .eq('is_for_sale', false),
        userId: userId,
      );

      final cat = _categoryFilter;
      if (cat != null) {
        personalQuery = personalQuery.eq('category', cat.dbValue);
      }

      final allRows = <Map<String, dynamic>>[
        for (final r in await personalQuery as List)
          Map<String, dynamic>.from(r),
      ];

      final groupIds = await CollectionItemScope.myGroupIds(userId);
      if (groupIds.isNotEmpty) {
        var groupQuery = Supabase.instance.client
            .from('collection_items')
            .select(SupabaseEmbeds.collectionItemList)
            .inFilter('group_id', groupIds)
            .eq('is_wishlist', false)
            .eq('is_sold', false)
            .eq('is_for_sale', false);
        if (cat != null) {
          groupQuery = groupQuery.eq('category', cat.dbValue);
        }
        for (final r in await groupQuery as List) {
          allRows.add(Map<String, dynamic>.from(r));
        }
      }

      // Une catégorie explicitement ouverte reste tirable même si masquée du hub.
      final active = {...await ActiveCategories.load(), ?widget.category};
      _activeCategories = active;
      final seen = <String>{};
      _allCandidates = ActiveCategories.filterRows(allRows, active)
          .where((r) => seen.add(r['id'] as String))
          .map((r) => CollectionItem.fromJson(r))
          .where(isShakePickCandidate)
          .toList();
    } catch (_) {
      _allCandidates = [];
    }
    if (mounted) setState(() => _loading = false);
  }

  void _startShakeListener() {
    _accelSub = userAccelerometerEventStream().listen((event) {
      final shake = sqrt(
        event.x * event.x + event.y * event.y + event.z * event.z,
      );
      if (shake < 2.4) return;

      final now = DateTime.now().millisecondsSinceEpoch;
      if (now - _lastShakeMs < 1400) return;
      _lastShakeMs = now;
      _pickRandom();
    });
  }

  Future<void> _pickRandom() async {
    final pool = _filtered;
    if (_picking || pool.isEmpty) return;

    setState(() {
      _picking = true;
      _picked = null;
    });

    await Future<void>.delayed(const Duration(milliseconds: 400));

    final item = _drawFair(pool);
    if (mounted) {
      setState(() {
        _picked = item;
        _picking = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppAppBar(
        title: 'À quoi on joue ce soir ?',
        showCollectionsHome: false,
        actions: [
          TextButton.icon(
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => const FingerTeamPickScreen(),
              ),
            ),
            icon: const Icon(Icons.touch_app_outlined, size: 18),
            label: const Text('Jeu du doigt'),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _allCandidates.isEmpty
              ? _buildEmpty()
              : _buildContent(),
    );
  }

  Widget _buildEmpty() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.inbox_outlined, size: 64, color: Colors.grey.shade400),
            const SizedBox(height: 16),
            const Text(
              'Aucun jeu éligible',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            const Text(
              'Ajoute des jeux à ta collection ou à un groupe (hors wishlist et hors vente).',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.grey),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildContent() {
    final pool = _filtered;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.category == null) _buildCategoryPicker(),
        _buildFilters(),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
          child: Text(
            pool.isEmpty
                ? 'Aucun jeu ne correspond aux critères'
                : '${jeuxCountLabel(pool.length)} dans le tirage',
            style: TextStyle(color: Colors.grey.shade600),
            textAlign: TextAlign.center,
          ),
        ),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Center(child: _buildPickArea()),
          ),
        ),
        if (!kIsWeb)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Text(
              'Secoue le téléphone pour choisir',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w500,
                color: Colors.blueGrey.shade700,
              ),
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
          child: FilledButton.icon(
            onPressed: _picking || pool.isEmpty ? null : _pickRandom,
            icon: _picking
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.shuffle),
            label: Text(_picking ? 'Tirage…' : 'Tirer au sort'),
          ),
        ),
      ],
    );
  }

  Widget _buildCategoryPicker() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: DropdownButtonFormField<CollectionCategory?>(
        initialValue: _categoryFilter,
        decoration: const InputDecoration(
          labelText: 'Univers',
          border: OutlineInputBorder(),
          isDense: true,
        ),
        items: [
          const DropdownMenuItem(
            value: null,
            child: Text('Toutes les catégories'),
          ),
          for (final c in CollectionCategory.menuValues)
            if (_activeCategories.contains(c))
              DropdownMenuItem(value: c, child: Text(c.label)),
        ],
        onChanged: (c) {
          setState(() {
            _categoryFilter = c;
            _picked = null;
          });
          _loadCandidates();
        },
      ),
    );
  }

  Widget _buildFilters() {
    return Material(
      color: Theme.of(context).colorScheme.surfaceContainerLowest,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Critères',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                ),
                if (_filters.hasActive)
                  TextButton.icon(
                    onPressed: () => setState(() {
                      _filters = const ShakePickFilters();
                      _picked = null;
                    }),
                    icon: const Icon(Icons.filter_alt_off, size: 18),
                    label: const Text('Réinitialiser'),
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            DropdownButtonFormField<ShakePickPlayerMode>(
              initialValue: _filters.playerMode,
              decoration: const InputDecoration(
                labelText: 'Type de joueurs',
                border: OutlineInputBorder(),
                isDense: true,
              ),
              items: const [
                DropdownMenuItem(
                  value: ShakePickPlayerMode.capacity,
                  child: Text('Capacité (min–max)'),
                ),
                DropdownMenuItem(
                  value: ShakePickPlayerMode.recommended,
                  child: Text('Conseillé BGG'),
                ),
              ],
              onChanged: (v) {
                if (v == null) return;
                setState(() {
                  _filters = ShakePickFilters(
                    playerCount: _filters.playerCount,
                    playerMode: v,
                    duration: _filters.duration,
                    holderKey: _filters.holderKey,
                  );
                  _picked = null;
                });
              },
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<int?>(
              initialValue: _filters.playerCount,
              decoration: InputDecoration(
                labelText: _filters.playerMode == ShakePickPlayerMode.recommended
                    ? 'Joueurs conseillés'
                    : 'Nombre de joueurs',
                border: const OutlineInputBorder(),
                isDense: true,
              ),
              items: [
                const DropdownMenuItem(
                  value: null,
                  child: Text('Tous'),
                ),
                for (var n = 1; n <= 20; n++)
                  DropdownMenuItem(
                    value: n,
                    child: Text('$n joueur${n > 1 ? 's' : ''}'),
                  ),
              ],
              onChanged: (v) => setState(() {
                _filters = ShakePickFilters(
                  playerCount: v,
                  playerMode: _filters.playerMode,
                  duration: _filters.duration,
                  holderKey: _filters.holderKey,
                );
                _picked = null;
              }),
            ),
            const SizedBox(height: 8),
            if (_holderOptions.isNotEmpty)
              DropdownButtonFormField<String?>(
                initialValue: _filters.holderKey,
                decoration: const InputDecoration(
                  labelText: 'Localisation',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
                items: [
                  const DropdownMenuItem(
                    value: null,
                    child: Text('Toutes les localisations'),
                  ),
                  for (final o in _holderOptions)
                    DropdownMenuItem(value: o.key, child: Text(o.label)),
                ],
                onChanged: (v) => setState(() {
                  _filters = ShakePickFilters(
                    playerCount: _filters.playerCount,
                    playerMode: _filters.playerMode,
                    duration: _filters.duration,
                    holderKey: v,
                  );
                  _picked = null;
                }),
              ),
            if (_holderOptions.isNotEmpty) const SizedBox(height: 8),
            DropdownButtonFormField<ShakePickDuration>(
              initialValue: _filters.duration,
              decoration: const InputDecoration(
                labelText: 'Durée de partie',
                border: OutlineInputBorder(),
                isDense: true,
              ),
              items: const [
                DropdownMenuItem(
                  value: ShakePickDuration.any,
                  child: Text('Toute durée'),
                ),
                DropdownMenuItem(
                  value: ShakePickDuration.quick,
                  child: Text('Rapide · ≤ 30 min'),
                ),
                DropdownMenuItem(
                  value: ShakePickDuration.medium,
                  child: Text('Moyen · 30–60 min'),
                ),
                DropdownMenuItem(
                  value: ShakePickDuration.long,
                  child: Text('Long · 60+ min'),
                ),
              ],
              onChanged: (v) {
                if (v == null) return;
                setState(() {
                  _filters = ShakePickFilters(
                    playerCount: _filters.playerCount,
                    playerMode: _filters.playerMode,
                    duration: v,
                    holderKey: _filters.holderKey,
                  );
                  _picked = null;
                });
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPickArea() {
    if (_picked != null) {
      return _buildResultCard(_picked!);
    }

    return ScaleTransition(
      scale: Tween(begin: 0.92, end: 1.0).animate(
        CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.vibration,
            size: 72,
            color: Colors.blueGrey.shade300,
          ),
          const SizedBox(height: 12),
          Text(
            _picking ? '…' : '?',
            style: TextStyle(
              fontSize: 48,
              fontWeight: FontWeight.bold,
              color: Colors.blueGrey.shade200,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildResultCard(CollectionItem item) {
    final players = formatPlayerCount(item.minPlayers, item.maxPlayers);
    final time = formatPlayingTime(item.playingTime);

    return Card(
      elevation: 6,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(
            builder: (ctx) => ItemDetailScreen(item: item),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: SizedBox(
                width: 160,
                height: 160,
                child: item.imageUrl != null
                    ? BggNetworkImage(
                        url: item.imageUrl!,
                        fit: BoxFit.contain,
                        boxedCover: true,
                      )
                    : ColoredBox(
                        color: item.category.color.withValues(alpha: 0.2),
                        child: Icon(item.category.icon, size: 48),
                      ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              item.title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
              ),
            ),
            if (players != null || time != null) ...[
              const SizedBox(height: 6),
              Text(
                [?players, ?time].join(' · '),
                style: TextStyle(color: Colors.grey.shade600),
              ),
            ],
          ],
        ),
      ),
      ),
    );
  }
}
