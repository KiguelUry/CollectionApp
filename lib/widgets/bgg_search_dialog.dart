import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../services/bgg_service.dart';
import '../services/owned_catalog_index.dart';
import '../utils/boardgame_display.dart';
import '../utils/debounced_runner.dart';
import '../utils/dialog_layout.dart';
import '../utils/platform_input.dart';
import 'bgg_network_image.dart';
import 'catalog_presence_badge.dart';
import 'collection_cover_image.dart';

class BggSearchDialog extends StatefulWidget {
  final Function(Map<String, String>) onGameSelected;
  final VoidCallback? onManualAdd;

  const BggSearchDialog({
    super.key,
    required this.onGameSelected,
    this.onManualAdd,
  });

  @override
  State<BggSearchDialog> createState() => _BggSearchDialogState();
}

class _BggSearchDialogState extends State<BggSearchDialog> {
  final _controller = TextEditingController();
  final _focus = FocusNode(debugLabel: 'bgg_search');
  final _debounce = DebouncedRunner();
  List<Map<String, String>> _results = [];
  List<Map<String, String>> _hotGames = [];
  bool _isLoading = false;
  bool _loadingHot = true;
  String? _lastQuery;
  String? _statusMessage;
  String? _errorMessage;
  int _searchGeneration = 0;
  BggSearchSort _sort = BggSearchSort.smart;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onTextChanged);
    if (kSafeAutofocus) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _focus.requestFocus();
      });
    }
    _loadHotGames();
    unawaited(_warmPresenceIndex());
  }

  Future<void> _warmPresenceIndex() async {
    await OwnedCatalogIndex.ensureLoaded();
    if (mounted) setState(() {});
  }

  void _onFieldTap() {
    // Champ déjà focalisé mais clavier fermé (web) : on le rouvre.
    if (kIsWeb && _focus.hasFocus) {
      SystemChannels.textInput.invokeMethod<void>('TextInput.show');
    }
  }

  @override
  void dispose() {
    _controller.removeListener(_onTextChanged);
    _controller.dispose();
    _focus.dispose();
    _debounce.dispose();
    super.dispose();
  }

  Future<void> _loadHotGames() async {
    final hot = await BggService.fetchHotBoardgames();
    if (!mounted) return;
    // Le rebuild des tuiles Tendances ne doit pas voler le focus du champ.
    final keepFocus = _focus.hasFocus;
    setState(() {
      _hotGames = hot;
      _loadingHot = false;
    });
    if (keepFocus) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _controller.text.isEmpty) _focus.requestFocus();
      });
    }
  }

  void _onTextChanged() {
    final query = _controller.text.trim();
    if (query.isEmpty) {
      setState(() {
        _results = [];
        _isLoading = false;
        _lastQuery = null;
        _statusMessage = null;
        _errorMessage = null;
      });
      return;
    }
    _debounce.run(
      delay: const Duration(milliseconds: 550),
      action: () => _search(query),
    );
  }

  Future<void> _search(String query) async {
    if (query.isEmpty) return;

    final generation = ++_searchGeneration;
    setState(() {
      _isLoading = true;
      _lastQuery = query;
      _statusMessage = 'Recherche sur BoardGameGeek…';
      _errorMessage = null;
    });

    final statusPoll = Timer.periodic(const Duration(milliseconds: 400), (_) {
      if (!mounted || generation != _searchGeneration) return;
      final s = BggService.lastSearchStatus;
      if (s != null && s.isNotEmpty && s != _statusMessage) {
        setState(() => _statusMessage = s);
      }
    });

    final searched = await BggService.searchGames(query, sort: _sort);
    // Les réponses /search n'incluent pas toujours les statistiques. Complète
    // le lot visible via /thing?stats=1 avant de l'afficher.
    final res = await BggService.enrichGameMaps(searched);
    statusPoll.cancel();
    if (!mounted || generation != _searchGeneration) return;

    final err = BggService.lastSearchError;
    final status = BggService.lastSearchStatus;

    setState(() {
      _results = res;
      _isLoading = false;
      _statusMessage = status;
      _errorMessage = res.isEmpty ? err : null;
    });
  }

  void _setSort(BggSearchSort sort) {
    if (_sort == sort) return;
    setState(() => _sort = sort);
    final q = _controller.text.trim();
    if (q.isNotEmpty) _search(q);
  }

  bool get _showHot => _controller.text.trim().isEmpty;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Chercher sur BGG'),
      content: SizedBox(
        width: double.maxFinite,
        height: adaptiveDialogContentHeight(context),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              key: const ValueKey('bgg_search_field'),
              controller: _controller,
              focusNode: _focus,
              onTap: _onFieldTap,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: 'Tape pour chercher (ex: 7, Catan…)',
                suffixIcon: _isLoading
                    ? const Padding(
                        padding: EdgeInsets.all(12),
                        child: SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      )
                    : const Icon(Icons.search),
              ),
            ),
            if (!_showHot) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  _SortChip(
                    label: 'Pertinence',
                    selected: _sort == BggSearchSort.smart,
                    onTap: () => _setSort(BggSearchSort.smart),
                  ),
                  const SizedBox(width: 6),
                  _SortChip(
                    label: 'Plus récents',
                    selected: _sort == BggSearchSort.recent,
                    onTap: () => _setSort(BggSearchSort.recent),
                  ),
                ],
              ),
            ],
            if (_isLoading &&
                _statusMessage != null &&
                _statusMessage!.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Row(
                  children: [
                    SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.orange.shade800,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _statusMessage!,
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.orange.shade900,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            if (!_isLoading &&
                _statusMessage != null &&
                _statusMessage!.isNotEmpty &&
                _results.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  _statusMessage!,
                  style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
                ),
              ),
            if (_errorMessage != null && _errorMessage!.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.orange.shade50,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.orange.shade200),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.cloud_off_outlined,
                        size: 18,
                        color: Colors.orange.shade800,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _errorMessage!,
                          style: TextStyle(
                            fontSize: 12,
                            color: Colors.orange.shade900,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            if (_lastQuery != null && _lastQuery!.isNotEmpty && !_isLoading)
              Padding(
                padding: const EdgeInsets.only(top: 6, bottom: 4),
                child: Text(
                  _results.isEmpty && _errorMessage == null
                      ? 'Aucun résultat pour « $_lastQuery »'
                      : '${_results.length} résultat(s)',
                  style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
                ),
              ),
            Expanded(child: _buildList()),
            if (kIsWeb && !BggService.webBggAvailable)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  'Recherche BGG indisponible : déploie la fonction '
                  'Supabase « bgg-api » (voir supabase/functions/bgg-api).',
                  style: TextStyle(fontSize: 10, color: Colors.orange.shade800),
                ),
              ),
            if (widget.onManualAdd != null) ...[
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: widget.onManualAdd,
                icon: const Icon(Icons.edit_outlined, size: 18),
                label: const Text('Ajouter sans BGG'),
              ),
            ],
            const Divider(),
            const Text(
              'Powered by BoardGameGeek',
              style: TextStyle(fontSize: 9, color: Colors.grey),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildList() {
    if (_showHot) {
      if (_loadingHot) {
        return const Center(child: CircularProgressIndicator());
      }
      if (_hotGames.isEmpty) {
        return Center(
          child: Text(
            'Commence à taper pour chercher un jeu',
            style: TextStyle(color: Colors.grey.shade600),
          ),
        );
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 8, bottom: 4),
            child: Row(
              children: [
                Icon(
                  Icons.local_fire_department,
                  size: 18,
                  color: Colors.orange.shade700,
                ),
                const SizedBox(width: 6),
                Text(
                  'Tendances BGG',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                    color: Colors.grey.shade800,
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: ExcludeFocus(
              child: ListView.builder(
                itemCount: _hotGames.length,
                itemBuilder: (context, index) =>
                    _gameTile(_hotGames[index], isHot: true),
              ),
            ),
          ),
        ],
      );
    }

    if (_results.isEmpty && !_isLoading) {
      return Center(
        child: Text(
          'Aucun jeu trouvé',
          style: TextStyle(color: Colors.grey.shade600),
        ),
      );
    }

    return ListView.builder(
      itemCount: _results.length,
      itemBuilder: (context, index) => _gameTile(_results[index]),
    );
  }

  Widget _gameTile(Map<String, String> game, {bool isHot = false}) {
    final bggRank = game['bgg_rank'];
    final hotRank = game['hot_rank'];
    final year = game['year'];
    final imageUrl = game['image_url'];
    final avgRating = game['avg_rating'];

    final Widget? subtitle;
    if (isHot) {
      final line1 = [
        if (hotRank != null) 'Tendance #$hotRank',
        if (year != null && year.isNotEmpty) year,
      ].join(' · ');
      final star = formatBggRatingStarLabel(avgRating, placeholder: '');
      final line2 = star.isNotEmpty ? star : null;
      subtitle = line1.isEmpty && line2 == null
          ? null
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (line1.isNotEmpty)
                  Text(line1, style: TextStyle(color: Colors.grey.shade700)),
                if (line2 != null)
                  Text(
                    line2,
                    style: TextStyle(
                      color: Colors.amber.shade800,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
              ],
            );
    } else {
      final text = [
        if (game['bgg_type'] == 'rpgitem') 'Jeu de rôle narratif',
        formatBggRatingStarLabel(avgRating, placeholder: ''),
        if (bggRank != null) '#$bggRank sur BGG',
        if (year != null && year.isNotEmpty) year,
      ].where((s) => s.isNotEmpty).join(' · ');
      subtitle = text.isEmpty ? null : Text(text);
    }

    final presence = OwnedCatalogIndex.presenceFor(
      bggId: game['id'],
      title: game['title'],
    );

    return ListTile(
      leading: _buildLeading(
        imageUrl: imageUrl,
        isHot: isHot,
        hotRank: hotRank,
        bggRank: bggRank,
      ),
      title: Row(
        children: [
          Expanded(
            child: Text(
              game['title']!,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (presence != CatalogPresence.none) ...[
            const SizedBox(width: 8),
            CatalogPresenceBadge(presence: presence),
          ],
        ],
      ),
      subtitle: subtitle,
      onTap: () => widget.onGameSelected(game),
    );
  }

  Widget _buildLeading({
    String? imageUrl,
    required bool isHot,
    String? hotRank,
    String? bggRank,
  }) {
    if (imageUrl != null && imageUrl.isNotEmpty) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: SizedBox(
          width: 48,
          height: 48,
          child: BggNetworkImage(url: imageUrl),
        ),
      );
    }

    if (!isHot && bggRank == null) {
      return const ClipRRect(
        borderRadius: BorderRadius.all(Radius.circular(8)),
        child: CoverImagePlaceholder(width: 48, height: 48),
      );
    }

    if (isHot) {
      return CircleAvatar(
        backgroundColor: Colors.orange.shade50,
        child: Text(
          hotRank ?? '—',
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.bold,
            color: Colors.orange.shade800,
          ),
        ),
      );
    }

    if (bggRank != null) {
      return CircleAvatar(
        radius: 24,
        backgroundColor: Colors.blueGrey.shade50,
        child: Text(
          '#$bggRank',
          style: TextStyle(
            fontSize: 9,
            fontWeight: FontWeight.bold,
            color: Colors.blueGrey.shade700,
          ),
        ),
      );
    }

    return const Icon(Icons.casino_outlined);
  }
}

class _SortChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _SortChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return FilterChip(
      label: Text(label, style: const TextStyle(fontSize: 12)),
      selected: selected,
      onSelected: (_) => onTap(),
      showCheckmark: false,
      visualDensity: VisualDensity.compact,
    );
  }
}
