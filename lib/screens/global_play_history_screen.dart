import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import '../utils/platform_input.dart';
import 'package:intl/intl.dart';

import '../models/boardgame_play_session.dart';
import '../models/collection_category.dart';
import '../models/collection_item.dart';
import '../services/bgg_service.dart';
import '../services/global_play_history_service.dart';
import '../services/play_share_service.dart';
import '../services/player_alias_service.dart';
import '../utils/player_sheet_stats.dart';
import '../widgets/boardgame/player_sheet_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../widgets/boardgame/play_filter_bar.dart';
import '../widgets/boardgame/play_result_tags.dart';
import '../widgets/boardgame/player_face.dart';
import '../widgets/boardgame/ranking_overview.dart';
import '../widgets/boardgame/play_v2_test_page.dart';
import '../widgets/boardgame_play_history_panel.dart';
import '../widgets/boardgame_ranking_panel.dart';
import '../widgets/bgg_network_image.dart';
import '../widgets/empty_state_view.dart';
import '../utils/collection_pick_dedupe.dart';
import '../widgets/orphan_attach_sheet.dart';
import '../widgets/player_alias_linker_sheet.dart';
import 'item_detail_screen.dart';
import 'shake_pick_screen.dart';

/// Historique global des parties (tous jeux confondus).
class GlobalPlayHistoryScreen extends StatefulWidget {
  /// Pseudos (lower) : ne garder que les parties où l'un d'eux joue.
  final List<String>? playerNameFilter;
  final String? filterTitle;
  /// Ouvre déjà en « toutes les parties » (filtre ami désactivé).
  final bool startShowAllPlays;
  /// Parties préchargées (ex. collection d'un ami) — ne recharge pas les tiennes.
  final List<GlobalPlayHistoryEntry>? initialEntries;
  /// Lecture seule (profil ami) : pas de FAB / suppression.
  final bool readOnly;

  /// Essai « Parties 2.0 » : mêmes écrans, mais aucune partie n'est écrite.
  final bool trial;

  const GlobalPlayHistoryScreen({
    super.key,
    this.playerNameFilter,
    this.filterTitle,
    this.startShowAllPlays = false,
    this.initialEntries,
    this.readOnly = false,
    this.trial = false,
  });

  @override
  State<GlobalPlayHistoryScreen> createState() =>
      _GlobalPlayHistoryScreenState();
}

class _GlobalPlayHistoryScreenState extends State<GlobalPlayHistoryScreen> {
  late final _service = GlobalPlayHistoryService();
  final _searchController = TextEditingController();
  bool _loading = true;
  int _tabIndex = 0;
  List<GlobalPlayHistoryEntry> _entries = [];
  List<GlobalPlayHistoryGroup> _groups = [];
  final _expanded = <String>{};
  String? _rankingGame;
  String? _playerPick;
  Map<String, PlayerPhoto> _photos = const {};
  Map<String, int> _favourites = const {};
  String? _gamePick;
  bool _mobileActionsCompact = false;
  /// false = filtre ami actif ; true = toutes les parties.
  late bool _showAllPlays = widget.startShowAllPlays;

  Set<String> get _nameFilter {
    final raw = widget.playerNameFilter;
    if (raw == null || raw.isEmpty || _showAllPlays) return const {};
    return {
      for (final n in raw)
        if (n.trim().isNotEmpty) n.trim().toLowerCase(),
    };
  }

  bool get _hasFriendFilter =>
      widget.playerNameFilter != null &&
      widget.playerNameFilter!.any((n) => n.trim().isNotEmpty);

  bool get _friendScoped =>
      widget.initialEntries != null || widget.readOnly;

  @override
  void initState() {
    super.initState();
    _searchController.addListener(() => setState(() {}));
    PlayerAliasService.instance.ensureLoaded().then((_) {
      if (mounted) setState(() {});
    });
    if (widget.trial) unawaited(_loadFaces());
    final seeded = widget.initialEntries;
    if (seeded != null) {
      _entries = List<GlobalPlayHistoryEntry>.from(seeded);
      _groups = groupPlayHistoryEntries(_entries);
      _loading = false;
      return;
    }
    final cached = _service.cachedEntries;
    if (cached != null && cached.isNotEmpty) {
      _entries = _applyPlayerFilter(cached);
      _groups = groupPlayHistoryEntries(_entries);
      _loading = false;
    }
    unawaited(_load(silent: cached != null && cached.isNotEmpty));
  }

  /// Couleurs préférées (essai) puis photos des comptes reliés.
  Future<void> _loadFaces() async {
    final prefs = await SharedPreferences.getInstance();
    try {
      final raw = prefs.getString('parties_v2_favcolors');
      if (raw != null && mounted) {
        setState(
          () => _favourites = Map<String, int>.from(jsonDecode(raw) as Map),
        );
      }
    } catch (_) {}
    final faces = await loadPlayerPhotos();
    if (mounted) setState(() => _photos = faces.photos);
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<GlobalPlayHistoryEntry> _applyPlayerFilter(
    List<GlobalPlayHistoryEntry> all,
  ) {
    final filter = _nameFilter;
    if (filter.isEmpty) return all;
    return [
      for (final e in all)
        if (e.session.players.any(
          (p) => filter.contains(p.trim().toLowerCase()),
        ))
          e,
    ];
  }

  String _personKey(String name) =>
      PlayerAliasService.instance.canonical(name).trim().toLowerCase();

  List<GlobalPlayHistoryGroup> get _visibleGroups {
    final q = _searchController.text.trim().toLowerCase();
    var groups = _groups;
    final player = _playerPick;
    if (player != null) {
      final wanted = _personKey(player);
      groups = groupPlayHistoryEntries([
        for (final e in _entries)
          if (e.session.players.any((p) => _personKey(p) == wanted)) e,
      ]);
    }
    if (_gamePick != null) {
      groups = groups.where((g) => g.title == _gamePick).toList();
    }
    if (q.isEmpty) return groups;
    return groups.where((g) => g.title.toLowerCase().contains(q)).toList();
  }

  /// Joueurs de l'historique, les plus fréquents d'abord.
  List<String> get _pickablePlayers {
    final counts = <String, int>{};
    for (final e in _entries) {
      for (final p in e.session.players) {
        if (p.trim().isEmpty) continue;
        final name = PlayerAliasService.instance.canonical(p.trim());
        counts[name] = (counts[name] ?? 0) + 1;
      }
    }
    return counts.keys.toList()
      ..sort((a, b) => counts[b]!.compareTo(counts[a]!));
  }

  List<({String title, String? imageUrl})> get _pickableGames {
    final seen = <String>{};
    return [
      for (final g in _groups)
        if (seen.add(g.title)) (title: g.title, imageUrl: g.imageUrl),
    ];
  }

  Future<void> _openTrial(
    CollectionItem item, {
    BoardgamePlaySession? initial,
    BoardgamePlaySession? rematch,
  }) async {
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => PlayV2TestPage(
          item: item,
          initial: initial,
          rematch: rematch,
        ),
      ),
    );
    if (mounted) await _loadFaces();
  }

  Future<void> _load({bool silent = false}) async {
    if (widget.initialEntries != null) {
      if (!mounted) return;
      setState(() {
        _entries = List<GlobalPlayHistoryEntry>.from(widget.initialEntries!);
        _groups = groupPlayHistoryEntries(_entries);
        _loading = false;
      });
      return;
    }
    if (!silent) setState(() => _loading = true);
    final all = await _service.loadAllEntries();
    if (!mounted) return;
    final entries = _applyPlayerFilter(all);
    setState(() {
      _entries = entries;
      _groups = groupPlayHistoryEntries(entries);
      _loading = false;
    });
  }

  bool _onScrollCompact(ScrollNotification notification) {
    if (MediaQuery.sizeOf(context).width >= 600) return false;
    if (notification.metrics.axis != Axis.vertical) return false;
    final compact = notification.metrics.pixels > 40;
    if (compact != _mobileActionsCompact) {
      setState(() => _mobileActionsCompact = compact);
    }
    return false;
  }

  Future<void> _openGameDetail(GlobalPlayHistoryEntry entry) async {
    final item = await _itemForEntry(entry);
    if (!mounted) return;
    await Navigator.push<void>(
      context,
      MaterialPageRoute(builder: (_) => ItemDetailScreen(item: item)),
    );
  }

  Future<void> _deleteEntry(GlobalPlayHistoryEntry entry) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Supprimer cette partie ?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Supprimer'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await _service.deleteEntry(entry);
    _load();
  }

  Future<CollectionItem> _itemForEntry(GlobalPlayHistoryEntry entry) async {
    if (entry.itemId != null) {
      final items = await _service.fetchBoardgameItems();
      return items.firstWhere(
        (i) => i.id == entry.itemId,
        orElse: () => _fallbackItem(entry),
      );
    }
    return _fallbackItem(entry);
  }

  Future<void> _openEntry(GlobalPlayHistoryEntry entry) async {
    final item = await _itemForEntry(entry);
    if (!mounted) return;
    if (widget.trial) return _openTrial(item, initial: entry.session);
    final edited = await Navigator.push<BoardgamePlaySession>(
      context,
      MaterialPageRoute(
        builder: (_) => BoardgamePlaySessionPage(
          item: item,
          initial: entry.session,
        ),
        fullscreenDialog: true,
      ),
    );
    if (edited != null) {
      await _service.replaceSession(entry, edited);
      await _maybeShareSession(edited, entry);
    }
    if (mounted) _load();
  }

  Future<void> _relaunchEntry(GlobalPlayHistoryEntry entry) async {
    final item = await _itemForEntry(entry);
    if (!mounted) return;
    if (widget.trial) return _openTrial(item, rematch: entry.session);
    final session = await Navigator.push<BoardgamePlaySession>(
      context,
      MaterialPageRoute(
        builder: (_) => BoardgamePlaySessionPage(
          item: item,
          template: entry.session,
        ),
        fullscreenDialog: true,
      ),
    );
    if (session == null) return;

    if (entry.itemId != null) {
      final fresh = await _itemForEntry(entry);
      final sessions = parseBoardgamePlays(fresh.metadata);
      await _service.saveSessionToItem(fresh, [session, ...sessions]);
    } else {
      await _service.addOrphan(
        OrphanBoardgamePlay(
          id: 'orphan_${DateTime.now().microsecondsSinceEpoch}',
          title: entry.title,
          bggId: entry.bggId,
          imageUrl: entry.imageUrl,
          session: session,
        ),
      );
    }
    await _maybeShareSession(session, entry);
    if (mounted) _load();
  }

  Future<void> _attachOrphan(GlobalPlayHistoryEntry entry) async {
    final orphanId = entry.orphanId;
    if (orphanId == null) return;
    final items = rankOrphanAttachCandidates(
      await _service.fetchBoardgameItems(),
      orphanTitle: entry.title,
      orphanBggId: entry.bggId,
    );
    if (!mounted) return;
    if (items.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Aucun jeu dans ta collection.')),
      );
      return;
    }
    final target = await showModalBottomSheet<CollectionItem>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => OrphanAttachSheet(
        orphanTitle: entry.title,
        candidates: items,
      ),
    );
    if (target == null || !mounted) return;
    final ok = await _service.attachOrphanToItem(
      orphanId: orphanId,
      item: target,
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? 'Partie rattachée à « ${target.title} »'
              : 'Partie introuvable (déjà rattachée ?)',
        ),
      ),
    );
    _load();
  }

  CollectionItem _fallbackItem(GlobalPlayHistoryEntry entry) {
    return CollectionItem(
      id: entry.itemId ?? 'orphan_${entry.bggId ?? entry.title}',
      title: entry.title,
      category: CollectionCategory.boardgame,
      imageUrl: entry.imageUrl,
      isWishlist: false,
      metadata: {
        if (entry.bggId != null) 'bgg_id': entry.bggId,
      },
    );
  }

  Future<void> _addSession() async {
    final picked = await _pickGame();
    if (picked == null || !mounted) return;
    if (widget.trial) {
      return _openTrial(picked.owned ? picked.item! : picked.orphanItem);
    }

    final session = await Navigator.push<BoardgamePlaySession>(
      context,
      MaterialPageRoute(
        builder: (_) => BoardgamePlaySessionPage(
          item: picked.owned ? picked.item! : picked.orphanItem,
        ),
        fullscreenDialog: true,
      ),
    );
    if (session == null) return;

    if (picked.owned) {
      final sessions = parseBoardgamePlays(picked.item!.metadata);
      await _service.saveSessionToItem(
        picked.item!,
        [session, ...sessions],
      );
      await _maybeShareSession(
        session,
        GlobalPlayHistoryEntry(
          itemId: picked.item!.id,
          title: picked.item!.title,
          imageUrl: picked.item!.imageUrl,
          bggId: picked.item!.metadata?['bgg_id']?.toString(),
          session: session,
          sessionIndex: 0,
        ),
      );
    } else {
      await _service.addOrphan(
        OrphanBoardgamePlay(
          id: 'orphan_${DateTime.now().microsecondsSinceEpoch}',
          title: picked.title!,
          bggId: picked.bggId,
          imageUrl: picked.imageUrl,
          session: session,
        ),
      );
      await _maybeShareSession(
        session,
        GlobalPlayHistoryEntry(
          title: picked.title!,
          imageUrl: picked.imageUrl,
          bggId: picked.bggId,
          session: session,
          sessionIndex: 0,
          isOrphan: true,
        ),
      );
    }
    _load();
  }

  Future<void> _maybeShareSession(
    BoardgamePlaySession session,
    GlobalPlayHistoryEntry entry,
  ) async {
    await PlayShareService.instance.shareFinishedPlay(
      session: session,
      gameTitle: entry.title,
      bggId: entry.bggId,
      imageUrl: entry.imageUrl,
    );
  }

  Future<void> _openAliasLinker() async {
    await PlayerAliasService.instance.ensureLoaded();
    final names = <String>{};
    for (final e in _entries) {
      for (final p in e.session.players) {
        final t = p.trim();
        if (t.isNotEmpty) names.add(t);
      }
      final grid = e.session.scoreGrid;
      if (grid != null) {
        for (final n in grid.players) {
          final t = n.trim();
          if (t.isNotEmpty) names.add(t);
        }
      }
    }
    if (!mounted) return;
    var changed = false;
    await showPlayerAliasLinkerSheet(
      context,
      knownNames: names.toList()
        ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase())),
      onMutated: () => changed = true,
    );
    if (changed && mounted) await _load();
  }

  void _openDraw() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) =>
            const ShakePickScreen(category: CollectionCategory.boardgame),
      ),
    );
  }

  Future<_GamePick?> _pickGame() async {
    final items = await _service.fetchBoardgameItems();
    if (!mounted) return null;

    return showModalBottomSheet<_GamePick>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => _PickGameBottomSheet(items: items),
    );
  }

  @override
  Widget build(BuildContext context) {
    final dateFmt = DateFormat('d MMM yyyy', 'fr_FR');
    final allSessions = _entries.map((e) => e.session).toList();

    final playCounts = <String, _PlayHistoryTopGame>{};
    for (final group in _groups) {
      final previous = playCounts[group.groupKey];
      playCounts[group.groupKey] = _PlayHistoryTopGame(
        group.title,
        (previous?.plays ?? 0) + group.entries.length,
      );
    }
    final topPlayed = playCounts.values.toList()
      ..sort((a, b) => b.plays.compareTo(a.plays));
    final wide = MediaQuery.sizeOf(context).width > 900;

    final compactActions = MediaQuery.sizeOf(context).width <= 1100;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          !_showAllPlays && widget.filterTitle != null
              ? widget.filterTitle!
              : widget.trial
                  ? 'Parties 2.0 · essai'
                  : 'Historique des parties',
        ),
        actions: [
          if (compactActions) ...[
            IconButton(
              tooltip: 'Tirage au sort',
              icon: const Icon(Icons.casino_outlined),
              onPressed: _openDraw,
            ),
            IconButton(
              tooltip: 'Identités joueurs',
              icon: const Icon(Icons.people_alt_outlined),
              onPressed: _openAliasLinker,
            ),
          ],
        ],
      ),
      floatingActionButton: _tabIndex == 0 && !_friendScoped
          ? FloatingActionButton.extended(
              onPressed: _addSession,
              icon: const Icon(Icons.add_rounded, size: 26),
              label: const Text(
                'Nouvelle partie',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
              ),
              extendedPadding: const EdgeInsets.symmetric(horizontal: 28),
            )
          : null,
      floatingActionButtonLocation: wide
          ? FloatingActionButtonLocation.centerFloat
          : FloatingActionButtonLocation.endFloat,
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _GlobalPlayHistoryLayout(
              gameCount: _groups.length,
              playCount: allSessions.length,
              gamesTitle: widget.trial ? 'Jeux joués' : 'Jeux distincts',
              topPlayed: topPlayed.take(5).toList(),
              onOpenTopGame: (title) {
                setState(() {
                  _rankingGame = title;
                  if (widget.trial) _gamePick = title;
                  _tabIndex = 1;
                });
              },
              onOpenIdentities: _openAliasLinker,
              onOpenDraw: _openDraw,
              child: Column(
              children: [
                if (_hasFriendFilter)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: FilterChip(
                        selected: !_showAllPlays,
                        avatar: Icon(
                          _showAllPlays
                              ? Icons.people_outline
                              : Icons.person_outline,
                          size: 18,
                        ),
                        label: Text(
                          _showAllPlays
                              ? 'Voir toutes les parties'
                              : (widget.filterTitle ?? 'Filtre ami'),
                        ),
                        onSelected: (_) {
                          setState(() => _showAllPlays = !_showAllPlays);
                          unawaited(_load(silent: true));
                        },
                      ),
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                  child: SegmentedButton<int>(
              showSelectedIcon: false,
                    segments: const [
                      ButtonSegment(
                        value: 0,
                        label: Text('Historique'),
                        icon: Icon(Icons.history_edu, size: 18),
                      ),
                      ButtonSegment(
                        value: 1,
                        label: Text('Classement'),
                        icon: Icon(Icons.emoji_events_outlined, size: 18),
                      ),
                    ],
                    selected: {_tabIndex},
                    onSelectionChanged: (s) =>
                        setState(() => _tabIndex = s.first),
                  ),
                ),
                if (widget.trial && _groups.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                    child: PlayFilterBar(
                      search: _searchController,
                      players: _pickablePlayers,
                      games: _pickableGames,
                      player: _playerPick,
                      game: _gamePick,
                      onPlayer: (v) => setState(() => _playerPick = v),
                      onGame: (v) => setState(() => _gamePick = v),
                    ),
                  )
                else if (_tabIndex == 0 && _groups.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                    child: TextField(
                      controller: _searchController,
                      textInputAction: TextInputAction.search,
                      decoration: InputDecoration(
                        labelText: 'Rechercher un jeu',
                        prefixIcon: const Icon(Icons.search),
                        suffixIcon: _searchController.text.isEmpty
                            ? null
                            : IconButton(
                                icon: const Icon(Icons.clear),
                                onPressed: () {
                                  _searchController.clear();
                                  FocusScope.of(context).unfocus();
                                },
                              ),
                        isDense: true,
                      ),
                      onSubmitted: (_) => FocusScope.of(context).unfocus(),
                    ),
                  ),
                Expanded(
                  child: NotificationListener<ScrollNotification>(
                    onNotification: _onScrollCompact,
                    child: _tabIndex == 1
                        ? _buildAllTimeRanking(allSessions)
                        : _buildHistoryList(dateFmt),
                  ),
                ),
              ],
            ),
            ),
    );
  }

  void _openPlayer(String name) {
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => PlayerSheetPage(
          name: name,
          stats: PlayerSheetStats.of(
            name,
            [for (final e in _entries) (title: e.title, session: e.session)],
            PlayerAliasService.instance.canonical,
          ),
        ),
      ),
    );
  }

  Widget _buildAllTimeRanking(List<BoardgamePlaySession> sessions) {
    if (sessions.isEmpty) {
      return EmptyStateView(
        icon: Icons.emoji_events_outlined,
        title: 'Aucune partie enregistrée',
        subtitle: 'Ajoute une partie depuis un jeu ou l\'historique global.',
        action: FilledButton.icon(
          onPressed: _addSession,
          icon: const Icon(Icons.add),
          label: const Text('Nouvelle partie'),
        ),
      );
    }
    final ranked = <GlobalPlayHistoryEntry>[
      if (widget.trial)
        for (final group in _visibleGroups) ...group.entries
      else
        for (final entry in _entries)
          if (_rankingGame == null || entry.title == _rankingGame) entry,
    ];
    final rankedGame = widget.trial ? _gamePick : _rankingGame;
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  rankedGame == null
                      ? 'Classement général'
                      : 'Classement · $rankedGame',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                ),
              ),
            ],
          ),
          if (!widget.trial) ...[
          const SizedBox(height: 8),
          DropdownButtonFormField<String>(
            initialValue: ranked.any((entry) => entry.title == _rankingGame)
                ? _rankingGame
                : '',
            isExpanded: true,
            decoration: const InputDecoration(
              isDense: true,
              labelText: 'Jeu',
            ),
            items: [
              const DropdownMenuItem(value: '', child: Text('Tous les jeux')),
              for (final title in {
                for (final entry in _entries) entry.title,
              })
                DropdownMenuItem(value: title, child: Text(title)),
            ],
            onChanged: (value) {
              setState(() {
                _rankingGame = value == null || value.isEmpty ? null : value;
              });
            },
          ),
          ],
          const SizedBox(height: 16),
          if (widget.trial)
            RankingOverview(
              sessions: [for (final e in ranked) e.session],
              gameTitles: [for (final e in ranked) e.title],
              photos: _photos,
              favourites: _favourites,
              onPlayer: _openPlayer,
              onOpenSession: (index) {
                if (index >= 0 && index < ranked.length) {
                  _openEntry(ranked[index]);
                }
              },
            )
          else
          BoardgameRankingPanel(
            sessions: ranked.map((entry) => entry.session).toList(),
            gameTitles: ranked.map((entry) => entry.title).toList(),
            onOpenSession: (index) {
              if (index >= 0 && index < ranked.length) {
                _openEntry(ranked[index]);
              }
            },
          ),
        ],
      ),
    );
  }

  Widget _buildHistoryList(DateFormat dateFmt) {
    if (_groups.isEmpty) {
      return EmptyStateView(
        icon: Icons.history_edu_outlined,
        title: 'Historique vide',
        subtitle:
            'Tes parties apparaîtront ici — même pour les jeux que tu ne possèdes pas encore.',
        action: FilledButton.icon(
          onPressed: _addSession,
          icon: const Icon(Icons.add),
          label: const Text('Enregistrer une partie'),
        ),
      );
    }
    if (_visibleGroups.isEmpty) {
      return Center(
        child: Text(
          _searchController.text.trim().isEmpty
              ? 'Aucune partie avec ces filtres.'
              : 'Aucun jeu ne correspond à « ${_searchController.text.trim()} ».',
          textAlign: TextAlign.center,
          style: TextStyle(color: Colors.grey.shade600),
        ),
      );
    }
    final groups = _visibleGroups;
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.builder(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 88),
        itemCount: groups.length,
        itemBuilder: (context, index) {
          final group = groups[index];
          final expanded = _expanded.contains(group.streakKey);
          Widget dated(Widget child) {
            if (!widget.trial) return child;
            final date = group.entries.first.session.date;
            final previous =
                index == 0 ? null : groups[index - 1].entries.first.session.date;
            if (previous != null &&
                previous.year == date.year &&
                previous.month == date.month) {
              return child;
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 8, 4, 8),
                  child: Text(
                    DateFormat('MMMM yyyy', 'fr_FR').format(date),
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                child,
              ],
            );
          }

          if (!expanded) {
            return dated(
              _StreakTile(
                group: group,
                onTap: () => setState(() => _expanded.add(group.streakKey)),
                onOpenGame: () => _openGameDetail(group.entries.first),
              ),
            );
          }

          if (expanded) {
            return dated(Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _StreakTile(
                  group: group,
                  expanded: true,
                  onTap: () =>
                      setState(() => _expanded.remove(group.streakKey)),
                  onOpenGame: () => _openGameDetail(group.entries.first),
                ),
                for (final entry in group.entries)
                  _EntryTile(
                    entry: entry,
                    dateFmt: dateFmt,
                    title: group.title,
                    imageUrl: group.imageUrl,
                    nested: true,
                    result: widget.trial
                        ? PlayResultTags(
                            session: entry.session,
                            photos: _photos,
                            favourites: _favourites,
                            onPlayer: _openPlayer,
                          )
                        : null,
                    onTap: () => _openEntry(entry),
                    onRelaunch:
                        _friendScoped ? null : () => _relaunchEntry(entry),
                    onAttach: _friendScoped || widget.trial
                        ? null
                        : (entry.isOrphan
                            ? () => _attachOrphan(entry)
                            : null),
                    onDelete: _friendScoped || widget.trial
                        ? null
                        : () => _deleteEntry(entry),
                    onOpenGame: () => _openGameDetail(entry),
                  ),
              ],
            ));
          }
          return const SizedBox.shrink();
        },
      ),
    );
  }
}

class _PickGameBottomSheet extends StatefulWidget {
  final List<CollectionItem> items;

  const _PickGameBottomSheet({required this.items});

  @override
  State<_PickGameBottomSheet> createState() => _PickGameBottomSheetState();
}

class _PickGameBottomSheetState extends State<_PickGameBottomSheet> {
  final _searchController = TextEditingController();
  List<Map<String, String>> _bggResults = [];
  bool _searching = false;
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _searchController.addListener(_onQueryChanged);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  String get _query => _searchController.text.trim();

  List<CollectionItem> get _filteredCollection {
    final q = _query.toLowerCase();
    final base = q.length < 2
        ? widget.items
        : widget.items.where((i) => i.title.toLowerCase().contains(q));
    return dedupeCollectionItemsForPick(base);
  }

  void _onQueryChanged() {
    _debounce?.cancel();
    final q = _query;
    if (q.length < 2) {
      setState(() => _bggResults = []);
      return;
    }
    setState(() {});
    _debounce = Timer(const Duration(milliseconds: 450), () => _searchBgg(q));
  }

  Future<void> _searchBgg(String q) async {
    setState(() => _searching = true);
    try {
      final r = await BggService.searchGames(q, lightweight: true);
      if (mounted) setState(() => _bggResults = r);
    } catch (_) {
      if (mounted) setState(() => _bggResults = []);
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final collection = _filteredCollection;
    final showBgg = _query.length >= 2;

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: SizedBox(
          height: MediaQuery.sizeOf(context).height * 0.7,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  'Pour quel jeu ?',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: TextField(
                  controller: _searchController,
                  autofocus: kSafeAutofocus,
                  textInputAction: TextInputAction.search,
                  decoration: InputDecoration(
                    labelText: 'Rechercher (collection ou BGG)',
                    prefixIcon: const Icon(Icons.search),
                    suffixIcon: _query.isEmpty
                        ? null
                        : IconButton(
                            icon: const Icon(Icons.clear),
                            onPressed: () {
                              _searchController.clear();
                              setState(() => _bggResults = []);
                            },
                          ),
                  ),
                  onSubmitted: (_) => FocusScope.of(context).unfocus(),
                ),
              ),
              if (_searching)
                const Padding(
                  padding: EdgeInsets.all(12),
                  child: LinearProgressIndicator(minHeight: 2),
                ),
              Expanded(
                child: ListView(
                  children: [
                    ListTile(
                      title: Text(
                        showBgg ? 'Ma collection' : 'Ma collection',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      subtitle: showBgg && collection.isEmpty
                          ? const Text(
                              'Aucun jeu correspondant dans ta collection',
                              style: TextStyle(fontSize: 12),
                            )
                          : null,
                    ),
                    for (final item in collection)
                      ListTile(
                        key: ValueKey('pick-owned-${item.id}'),
                        leading: _historyThumb(
                          item.imageUrl,
                          size: _thumbSize(context),
                          key: ValueKey('pick-thumb-${item.id}'),
                        ),
                        title: Text(item.title),
                        onTap: () => Navigator.pop(
                          context,
                          _GamePick.owned(item),
                        ),
                      ),
                    if (showBgg && _bggResults.isNotEmpty) ...[
                      const ListTile(
                        title: Text(
                          'Résultats BGG (jeu non possédé)',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                      for (final g in _bggResults)
                        ListTile(
                          key: ValueKey('pick-bgg-${g['id']}'),
                          leading: _historyThumb(
                            g['image_url']?.toString(),
                            key: ValueKey('pick-bgg-thumb-${g['id']}'),
                            size: _thumbSize(context),
                          ),
                          title: Text(g['title'] ?? 'Jeu'),
                          subtitle: const Text(
                            'Partie sans ajouter à la collection',
                            style: TextStyle(fontSize: 11),
                          ),
                          onTap: () => Navigator.pop(
                            context,
                            _GamePick.bgg(
                              bggId: g['id'],
                              title: g['title'] ?? 'Jeu',
                              imageUrl: g['image_url'],
                            ),
                          ),
                        ),
                    ],
                    if (showBgg && !_searching && _bggResults.isEmpty)
                      Padding(
                        padding: const EdgeInsets.all(16),
                        child: Text(
                          'Aucun résultat BGG pour « $_query ».',
                          style: TextStyle(
                            color: Colors.grey.shade600,
                            fontSize: 13,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _GamePick {
  final CollectionItem? item;
  final String? bggId;
  final String? title;
  final String? imageUrl;
  final bool owned;

  const _GamePick._({
    this.item,
    this.bggId,
    this.title,
    this.imageUrl,
    required this.owned,
  });

  factory _GamePick.owned(CollectionItem item) =>
      _GamePick._(item: item, owned: true);

  factory _GamePick.bgg({
    required String? bggId,
    required String title,
    String? imageUrl,
  }) =>
      _GamePick._(
        bggId: bggId,
        title: title,
        imageUrl: imageUrl,
        owned: false,
      );

  CollectionItem get orphanItem => CollectionItem(
        id: 'orphan_$bggId',
        title: title ?? 'Jeu',
        category: CollectionCategory.boardgame,
        imageUrl: imageUrl,
        isWishlist: false,
        metadata: {if (bggId != null) 'bgg_id': bggId},
      );
}

Widget _historyThumb(
  String? url, {
  Key? key,
  double size = 40,
  VoidCallback? onTap,
}) {
  Widget thumb;
  if (url == null || url.isEmpty) {
    thumb = Icon(Icons.extension_outlined, size: size * 0.7);
  } else {
    thumb = ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: SizedBox(
        width: size,
        height: size,
        child: BggNetworkImage(url: url, boxedCover: true, compact: true),
      ),
    );
  }
  if (onTap == null) {
    return KeyedSubtree(key: key, child: thumb);
  }
  return KeyedSubtree(
    key: key,
    child: Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: thumb,
      ),
    ),
  );
}

String _genderedWinner(String? line) {
  if (line == null || line.trim().isEmpty) return '';
  final match = RegExp(r'^Gagnants? : (.+)$').firstMatch(line.trim());
  if (match == null) return line;
  final names = match.group(1)!.split('&').map((name) => name.trim()).toList();
  final genders = [
    for (final name in names) PlayerAliasService.instance.identityFor(name)?.gender,
  ];
  final feminine = genders.isNotEmpty &&
      genders.every((gender) => gender == PlayerGender.feminine);
  final title = names.length > 1
      ? (feminine ? 'Gagnantes' : 'Gagnants')
      : (feminine ? 'Gagnante' : 'Gagnant');
  return '$title : ${match.group(1)}';
}

double _thumbSize(BuildContext context) =>
    MediaQuery.sizeOf(context).width > 1100 ? 64 : 40;

class _StreakTile extends StatelessWidget {
  final GlobalPlayHistoryGroup group;
  final VoidCallback onTap;
  final VoidCallback? onOpenGame;
  final bool expanded;

  const _StreakTile({
    required this.group,
    required this.onTap,
    this.onOpenGame,
    this.expanded = false,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: ListTile(
        leading: _historyThumb(
          group.imageUrl,
          size: _thumbSize(context),
          onTap: onOpenGame,
        ),
        title: Text(group.title),
        subtitle: Text(
          group.entries.length == 1
              ? '1 partie jouée'
              : '${group.entries.length} parties jouées d\'affilée !',
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        trailing: Icon(expanded ? Icons.expand_less : Icons.expand_more),
        onTap: onTap,
      ),
      ),
    );
  }
}

class _EntryTile extends StatefulWidget {
  final GlobalPlayHistoryEntry entry;
  final DateFormat dateFmt;
  final String title;
  final VoidCallback onTap;
  final VoidCallback? onRelaunch;
  final VoidCallback? onAttach;
  final VoidCallback? onDelete;
  final VoidCallback? onOpenGame;
  final String? imageUrl;
  final bool nested;

  /// Remplace les scores, le gagnant et « x joueurs » (essai 2.0).
  final Widget? result;

  const _EntryTile({
    this.result,
    required this.entry,
    required this.dateFmt,
    required this.title,
    required this.onTap,
    this.onRelaunch,
    this.onAttach,
    this.onDelete,
    this.onOpenGame,
    this.imageUrl,
    this.nested = false,
  });

  @override
  State<_EntryTile> createState() => _EntryTileState();
}

class _EntryTileState extends State<_EntryTile> {
  bool _playersExpanded = false;

  @override
  Widget build(BuildContext context) {
    final session = widget.entry.session;
    final scores = session.scoresLine;
    final winner = session.winnerLine;
    final hasWinner = winner != null && winner.trim().isNotEmpty;
    final scheme = Theme.of(context).colorScheme;
    final players = session.players.where((p) => p.trim().isNotEmpty).toList();

    final shownWinner = _genderedWinner(winner);
    return Container(
      margin: EdgeInsets.only(bottom: 8, left: widget.nested ? 16 : 0),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: InkWell(
        onTap: widget.onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (!widget.nested) ...[
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    _historyThumb(
                      widget.imageUrl,
                      size: _thumbSize(context),
                      onTap: widget.onOpenGame,
                    ),
                    if (session.isInProgress)
                      Positioned(
                        right: -2,
                        bottom: -2,
                        child: Container(
                          width: 10,
                          height: 10,
                          decoration: BoxDecoration(
                            color: Colors.orange.shade700,
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 1.5),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(width: 12),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            widget.nested
                                ? widget.dateFmt.format(session.date)
                                : widget.title,
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                        if (session.isInProgress)
                          Container(
                            margin: const EdgeInsets.only(left: 6),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.orange.withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              'En cours',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                color: Colors.orange.shade800,
                              ),
                            ),
                          ),
                      ],
                    ),
                    if (!widget.nested) ...[
                      const SizedBox(height: 2),
                      Text(
                        widget.dateFmt.format(session.date),
                        style: TextStyle(
                          fontSize: 12,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                    if (widget.result != null) ...[
                      const SizedBox(height: 8),
                      widget.result!,
                    ],
                    if (widget.result == null &&
                        scores != null &&
                        scores.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        scores,
                        style: const TextStyle(fontSize: 13),
                      ),
                    ],
                    if (widget.result == null && hasWinner) ...[
                      const SizedBox(height: 6),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Container(
                          constraints: const BoxConstraints(maxWidth: 420),
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFB45309).withValues(alpha: 0.22),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: const Color(0xFFE8B86D),
                            ),
                          ),
                          child: Text(
                            shownWinner.startsWith('🏆')
                                ? shownWinner
                                : '🏆 $shownWinner',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFFE8B86D),
                              height: 1.25,
                            ),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                    ],
                    if (widget.result == null && players.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      if (_playersExpanded)
                        Wrap(
                          spacing: 4,
                          runSpacing: 4,
                          children: [
                            for (final name in players)
                              ActionChip(
                                visualDensity: VisualDensity.compact,
                                materialTapTargetSize:
                                    MaterialTapTargetSize.shrinkWrap,
                                label: Text(
                                  name,
                                  style: const TextStyle(fontSize: 11),
                                ),
                                onPressed: () => showPlayerAliasLinkerSheet(
                                  context,
                                  knownNames: [name],
                                ),
                              ),
                          ],
                        )
                      else
                        InkWell(
                          onTap: () =>
                              setState(() => _playersExpanded = true),
                          borderRadius: BorderRadius.circular(8),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: scheme.surfaceContainerHighest
                                  .withValues(alpha: 0.6),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              players.length == 1
                                  ? '1 joueur'
                                  : '${players.length} joueurs',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: scheme.primary,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ],
                ),
              ),
              if (widget.onRelaunch != null)
                Padding(
                  padding: const EdgeInsets.only(right: 4),
                  child: FilledButton.tonalIcon(
                    style: FilledButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                      shape: const StadiumBorder(),
                    ),
                    onPressed: widget.onRelaunch,
                    icon: const Icon(Icons.add, size: 18),
                    label: const Text('Partie'),
                  ),
                ),
              if (widget.onAttach != null)
                IconButton(
                  key: const ValueKey('attach_orphan'),
                  icon: const Icon(Icons.link),
                  tooltip: 'Rattacher à un jeu de ma collection',
                  onPressed: widget.onAttach,
                ),
              if (widget.onDelete != null)
                IconButton(
                  icon: const Icon(Icons.delete_outline),
                  tooltip: 'Supprimer',
                  onPressed: widget.onDelete,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PlayHistoryTopGame {
  final String title;
  final int plays;

  const _PlayHistoryTopGame(this.title, this.plays);
}

/// Contenu centré (max 950 px) + panneaux latéraux sur grand écran.
class _GlobalPlayHistoryLayout extends StatelessWidget {
  static const maxContentWidth = 950.0;

  final int gameCount;
  final int playCount;
  final String gamesTitle;
  final List<_PlayHistoryTopGame> topPlayed;
  final VoidCallback onOpenIdentities;
  final VoidCallback onOpenDraw;
  final ValueChanged<String>? onOpenTopGame;
  final Widget child;

  const _GlobalPlayHistoryLayout({
    required this.gameCount,
    required this.playCount,
    required this.gamesTitle,
    required this.topPlayed,
    required this.onOpenIdentities,
    required this.onOpenDraw,
    this.onOpenTopGame,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return LayoutBuilder(
      builder: (context, constraints) {
        final showSide = constraints.maxWidth > 1100;
        final center = ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: maxContentWidth),
          child: child,
        );

        if (!showSide) {
          return Align(alignment: Alignment.topCenter, child: center);
        }

        Widget statCard({
          required String title,
          required String value,
          required IconData icon,
          String? caption,
        }) {
          return Card(
            elevation: 0,
            color: scheme.surfaceContainerHighest.withValues(alpha: 0.5),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(icon, size: 20, color: scheme.primary),
                  const SizedBox(height: 6),
                  Text(
                    title,
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 13,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    value,
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  if (caption != null && caption.isNotEmpty)
                    Text(
                      caption,
                      style: TextStyle(
                        fontSize: 12,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                ],
              ),
            ),
          );
        }

        Widget identitiesCard() {
          return Card(
            elevation: 0,
            color: scheme.primaryContainer.withValues(alpha: 0.45),
            child: InkWell(
              onTap: onOpenIdentities,
              borderRadius: BorderRadius.circular(12),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    Icon(Icons.people_alt_outlined, color: scheme.primary),
                    const SizedBox(width: 10),
                    const Expanded(
                      child: Text(
                        'Identités joueurs',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 13,
                        ),
                      ),
                    ),
                    Icon(
                      Icons.chevron_right,
                      color: scheme.onSurfaceVariant,
                    ),
                  ],
                ),
              ),
            ),
          );
        }

        Widget topPlayedCard() {
          if (topPlayed.isEmpty) return const SizedBox.shrink();
          return Card(
            elevation: 0,
            color: scheme.surfaceContainerHighest.withValues(alpha: 0.5),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.emoji_events_outlined, color: scheme.primary),
                      const SizedBox(width: 8),
                      const Text(
                        'Top jeux joués',
                        style: TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  for (var i = 0; i < topPlayed.length; i++)
                    InkWell(
                      onTap: onOpenTopGame == null
                          ? null
                          : () => onOpenTopGame!(topPlayed[i].title),
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Row(
                          children: [
                            Text(
                              '#${i + 1}',
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                topPlayed[i].title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            Text(
                              '${topPlayed[i].plays}',
                              style: const TextStyle(fontWeight: FontWeight.w800),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          );
        }

        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Align(
                alignment: Alignment.topCenter,
                child: SizedBox(
                  width: 420,
                  child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 56, 12, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: statCard(
                            title: 'Parties enregistrées',
                            value: '$playCount',
                            icon: Icons.history_edu_outlined,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            children: [
                              Card(
                                elevation: 0,
                                color: scheme.secondaryContainer
                                    .withValues(alpha: 0.55),
                                child: InkWell(
                                  onTap: onOpenDraw,
                                  borderRadius: BorderRadius.circular(12),
                                  child: Padding(
                                    padding: const EdgeInsets.all(12),
                                    child: Row(
                                      children: [
                                        Icon(
                                          Icons.casino_outlined,
                                          color: scheme.primary,
                                          size: 18,
                                        ),
                                        const SizedBox(width: 8),
                                        const Expanded(
                                          child: Text(
                                            'Tirage au sort',
                                            style: TextStyle(
                                              fontWeight: FontWeight.w700,
                                              fontSize: 12,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 8),
                              identitiesCard(),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    statCard(
                      title: gamesTitle,
                      value: '$gameCount',
                      icon: Icons.extension_outlined,
                      caption: 'Historique global',
                    ),
                    const SizedBox(height: 12),
                    topPlayedCard(),
                  ],
                ),
              ),
                ),
              ),
            ),
            Flexible(child: center),
            const Expanded(child: SizedBox.shrink()),
          ],
        );
      },
    );
  }
}
