import 'package:flutter/material.dart';
import '../utils/platform_input.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/boardgame_score_grid.dart';
import '../models/collection_category.dart';
import '../models/collection_item.dart';
import '../models/rule_section.dart';
import '../services/community_rules_service.dart';
import '../services/community_score_templates_service.dart';
import '../services/inventory_service.dart';
import '../services/profile_cache_service.dart';
import '../utils/cover_image_url.dart';
import '../widgets/modular_rule_editor.dart';
import '../widgets/profile_avatar.dart';
import '../widgets/score_template_preview.dart';

enum ForumKind { templates, rules, contributors }

class CommunityForumScreen extends StatefulWidget {
  final String? gameKey;
  final String? gameTitle;
  final ForumKind initialKind;
  final CollectionItem? item;
  final ValueChanged<NamedScorePreset>? onImportTemplate;

  /// Permet d'ajouter les règles de ce jeu à la fiche de [item].
  final bool canAddRules;

  const CommunityForumScreen({
    super.key,
    this.gameKey,
    this.gameTitle,
    this.initialKind = ForumKind.templates,
    this.item,
    this.onImportTemplate,
    this.canAddRules = true,
  });

  @override
  State<CommunityForumScreen> createState() => _CommunityForumScreenState();
}

class _CommunityForumScreenState extends State<CommunityForumScreen> {
  ForumKind _kind = ForumKind.templates;
  String _sort = 'likes';
  String? _gameKey;
  String? _gameTitle;
  bool _monthOnly = false;
  bool _mineOnly = false;
  String _search = '';
  List<CommunityScoreTemplate> _templates = [];
  List<CommunityRuleEntry> _rules = [];
  Set<String> _pinnedIds = {};
  bool _loading = true;

  /// Jeux de la collection (clé forum → item), pour filtre + partage de templates.
  final Map<String, CollectionItem> _collectionByKey = {};

  @override
  void initState() {
    super.initState();
    _kind = widget.initialKind;
    _gameKey = widget.gameKey;
    _gameTitle = widget.gameTitle;
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final templates = await CommunityScoreTemplatesService.instance.all();
    final rules = await CommunityRulesService.instance.all();
    final pinned = widget.item == null
        ? const <CommunityRuleEntry>[]
        : await CommunityRulesService.instance.pinnedForItem(widget.item!.id);
    Map<String, CollectionItem> collection = {};
    try {
      final items = await InventoryService().fetchOwnedItems();
      for (final item in items) {
        if (item.category != CollectionCategory.boardgame) continue;
        if (item.isWishlist || item.isSold) continue;
        final key = CommunityRulesService.gameKeyFor(
          bggId: item.metadata?['bgg_id']?.toString(),
          title: item.title,
        );
        collection.putIfAbsent(key, () => item);
      }
    } catch (_) {}
    if (widget.item != null) {
      final item = widget.item!;
      final key = CommunityRulesService.gameKeyFor(
        bggId: item.metadata?['bgg_id']?.toString(),
        title: item.title,
      );
      collection[key] = item;
    }
    if (!mounted) return;
    setState(() {
      _templates = templates;
      _rules = rules;
      _pinnedIds = {for (final entry in pinned) entry.id};
      _collectionByKey
        ..clear()
        ..addAll(collection);
      _loading = false;
    });
  }

  List<String> get _collectionGameKeys {
    final keys = _collectionByKey.keys.toList()
      ..sort((a, b) => _gameLabel(a).toLowerCase().compareTo(
            _gameLabel(b).toLowerCase(),
          ));
    return keys;
  }

  List<String> get _communityOnlyKeys {
    final keys = <String>{
      for (final template in _templates) template.gameKey,
      for (final rule in _rules) rule.gameKey,
    }..removeAll(_collectionByKey.keys);
    final list = keys.toList()
      ..sort((a, b) => _gameLabel(a).toLowerCase().compareTo(
            _gameLabel(b).toLowerCase(),
          ));
    return list;
  }

  String get _title {
    if (_gameKey == null) return 'Forum communautaire';
    return 'Forum · ${_gameLabel(_gameKey!)}';
  }

  String _gameLabel(String key) {
    final fromCollec = _collectionByKey[key]?.title.trim();
    if (fromCollec != null && fromCollec.isNotEmpty) return fromCollec;
    if (_gameKey == key && (_gameTitle ?? '').trim().isNotEmpty) {
      return _gameTitle!.trim();
    }
    if (widget.gameKey == key && (widget.gameTitle ?? '').trim().isNotEmpty) {
      return widget.gameTitle!.trim();
    }
    final published = [
      for (final e in _templates)
        if (e.gameKey == key) e.gameTitle.trim(),
      for (final e in _rules)
        if (e.gameKey == key) e.gameTitle.trim(),
    ].where((t) => t.isNotEmpty).firstOrNull;
    if (published != null) return published;
    if (key.startsWith('title:')) {
      final raw = key.substring(6).trim();
      if (raw.isEmpty) return key;
      return raw[0].toUpperCase() + raw.substring(1);
    }
    if (key.startsWith('bgg:')) return 'BGG ${key.substring(4)}';
    return key;
  }

  bool _matchesSearch(String haystack) {
    final q = _search.trim().toLowerCase();
    if (q.isEmpty) return true;
    return haystack.toLowerCase().contains(q);
  }

  /// Seules les règles du jeu de la fiche ouverte peuvent y être ajoutées.
  bool _canAdd(CommunityRuleEntry entry) {
    final item = widget.item;
    return widget.canAddRules &&
        item != null &&
        entry.gameKey ==
            CommunityRulesService.gameKeyFor(
              bggId: item.metadata?['bgg_id']?.toString(),
              title: item.title,
            );
  }

  Future<void> _togglePinned(CommunityRuleEntry entry) async {
    final service = CommunityRulesService.instance;
    final itemId = widget.item!.id;
    final add = !_pinnedIds.contains(entry.id);
    if (add) {
      await service.pinToItem(itemId, entry.id);
    } else {
      await service.unpinFromItem(itemId, entry.id);
    }
    if (!mounted) return;
    setState(() {
      add ? _pinnedIds.add(entry.id) : _pinnedIds.remove(entry.id);
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          add ? 'Ajoutée à « Lire » sur la fiche' : 'Retirée de la fiche',
        ),
      ),
    );
  }

  String? get _meId =>
      Supabase.instance.client.auth.currentUser?.id ?? 'local';

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: Text(_title, maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          if (_gameKey != null)
            IconButton(
              tooltip: 'Tous les jeux',
              onPressed: () => setState(() {
                _gameKey = null;
                _gameTitle = null;
              }),
              icon: const Icon(Icons.close),
            ),
          IconButton(
            tooltip: 'Partager',
            onPressed: () => _share(asRule: _kind == ForumKind.rules),
            icon: const Icon(Icons.add_circle_outline),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _share(asRule: _kind == ForumKind.rules),
        icon: const Icon(Icons.add),
        label: Text(
          _kind == ForumKind.rules
              ? 'Partager une règle'
              : 'Partager un template',
        ),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
            child: _ForumTabs(
              kind: _kind,
              onChanged: (k) => setState(() {
                _kind = k;
                if (k != ForumKind.contributors) _monthOnly = false;
              }),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
            child: _FilterBar(
              gameKey: _gameKey,
              gameLabelOf: _gameLabel,
              sort: _sort,
              mineOnly: _mineOnly,
              monthOnly: _monthOnly,
              showSort: _kind != ForumKind.contributors,
              showMonth: _kind == ForumKind.contributors,
              search: _search,
              onSearch: (v) => setState(() => _search = v),
              onPickGame: _pickGameFilter,
              onSort: (s) => setState(() => _sort = s),
              onMineOnly: (v) => setState(() => _mineOnly = v),
              onMonthOnly: (v) => setState(() => _monthOnly = v),
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : RefreshIndicator(
                    onRefresh: _load,
                    child: _kind == ForumKind.templates
                        ? _buildTemplates(scheme)
                        : _kind == ForumKind.rules
                            ? _buildRules(scheme)
                            : _buildContributors(scheme),
                  ),
          ),
        ],
      ),
    );
  }

  List<CommunityScoreTemplate> _filteredTemplates() {
    final me = _meId;
    final list = [
      for (final entry in _templates)
        if ((_gameKey == null || entry.gameKey == _gameKey) &&
            (!_mineOnly || entry.authorId == me) &&
            _matchesSearch(
              '${entry.preset.name} ${entry.authorName} ${_gameLabel(entry.gameKey)}',
            ))
          entry,
    ];
    final points = _authorPoints(forMonth: false);
    list.sort((a, b) {
      if (_sort == 'recent') return b.createdAt.compareTo(a.createdAt);
      if (_sort == 'author') {
        return (points[b.authorId] ?? 0).compareTo(points[a.authorId] ?? 0);
      }
      return b.likes.compareTo(a.likes);
    });
    return list;
  }

  List<CommunityRuleEntry> _filteredRules() {
    final me = _meId;
    final list = [
      for (final entry in _rules)
        if ((_gameKey == null || entry.gameKey == _gameKey) &&
            (!_mineOnly || entry.authorId == me) &&
            _matchesSearch(
              '${entry.title} ${entry.authorName} ${_gameLabel(entry.gameKey)}',
            ))
          entry,
    ];
    final points = _authorPoints(forMonth: false);
    list.sort((a, b) {
      if (_sort == 'recent') return b.createdAt.compareTo(a.createdAt);
      if (_sort == 'author') {
        return (points[b.authorId] ?? 0).compareTo(points[a.authorId] ?? 0);
      }
      return b.likes.compareTo(a.likes);
    });
    return list;
  }

  Widget _buildTemplates(ColorScheme scheme) {
    final list = _filteredTemplates();
    if (list.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(24),
        children: [
          Text(
            'Aucun template pour ce filtre.',
            textAlign: TextAlign.center,
            style: TextStyle(color: scheme.onSurfaceVariant),
          ),
          const SizedBox(height: 12),
          Center(
            child: FilledButton.tonal(
              onPressed: () => _share(asRule: false),
              child: const Text('Partager un template'),
            ),
          ),
        ],
      );
    }
    return _BentoGrid(
      children: [
        for (final entry in list)
          _TemplateCard(
            entry: entry,
            gameLabel: _gameLabel(entry.gameKey),
            thumb: _thumb(entry.gameKey),
            badge: entry.localOnly
                ? 'Sur cet appareil'
                : _rankBadge(
                    _authorPoints(forMonth: false)[entry.authorId] ?? 0,
                  ),
            liked: entry.likedByMe(_meId),
            onAuthor: () => _openContributor(entry.authorId, entry.authorName),
            onOpen: () => _openTemplate(entry),
            onLike: () async {
              await CommunityScoreTemplatesService.instance.toggleLike(entry.id);
              await _load();
            },
            onImport: () => _importTemplate(entry),
          ),
      ],
    );
  }

  Widget _buildRules(ColorScheme scheme) {
    final list = _filteredRules();
    if (list.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(24),
        children: [
          Text(
            'Aucune règle pour ce filtre.',
            textAlign: TextAlign.center,
            style: TextStyle(color: scheme.onSurfaceVariant),
          ),
          const SizedBox(height: 12),
          Center(
            child: FilledButton.tonal(
              onPressed: () => _share(asRule: true),
              child: const Text('Partager une règle'),
            ),
          ),
        ],
      );
    }
    return _BentoGrid(
      // Hauteur fixe : le ratio écrasait la carte sur écran étroit.
      cardHeight: 240,
      children: [
        for (final entry in list)
          _RuleCard(
            entry: entry,
            gameLabel: _gameLabel(entry.gameKey),
            thumb: _thumb(entry.gameKey),
            badge: entry.localOnly
                ? 'Sur cet appareil'
                : _rankBadge(
                    _authorPoints(forMonth: false)[entry.authorId] ?? 0,
                  ),
            liked: entry.likedByMe(_meId),
            excerpt: _ruleExcerpt(entry.body),
            onAuthor: () => _openContributor(entry.authorId, entry.authorName),
            onOpen: () => _openRule(entry),
            added: _pinnedIds.contains(entry.id),
            onToggleAdded:
                _canAdd(entry) ? () => _togglePinned(entry) : null,
            onLike: () async {
              await CommunityRulesService.instance.toggleLike(entry.id);
              await _load();
            },
          ),
      ],
    );
  }

  Widget _buildContributors(ColorScheme scheme) {
    final stats = _contributorStats();
    if (stats.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(24),
        children: [
          Text(
            'Aucun contributeur pour l\'instant.',
            textAlign: TextAlign.center,
            style: TextStyle(color: scheme.onSurfaceVariant),
          ),
        ],
      );
    }
    final podium = stats.take(3).toList();
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 88),
      children: [
        if (podium.isNotEmpty) ...[
          Text(
            'Podium',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              for (var i = 0; i < podium.length; i++)
                Expanded(
                  child: _PodiumTile(
                    place: i + 1,
                    name: podium[i].name,
                    likes: podium[i].likes,
                    badge: _rankBadge(podium[i].likes),
                    onTap: () =>
                        _openContributor(podium[i].id, podium[i].name),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 16),
          Text(
            'Classement',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
          ),
          const SizedBox(height: 8),
        ],
        for (var i = 0; i < stats.length; i++)
          ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 4),
            leading: CircleAvatar(
              child: Text('${i + 1}'),
            ),
            title: Text(
              stats[i].name,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            subtitle: Text(
              '${stats[i].likes} likes · ${stats[i].templates} templates · ${stats[i].rules} règles · ${_rankBadge(stats[i].likes)}',
            ),
            onTap: () => _openContributor(stats[i].id, stats[i].name),
          ),
      ],
    );
  }

  Widget _thumb(String gameKey) {
    final raw = (widget.gameKey == gameKey || _gameKey == gameKey)
        ? (widget.item?.imageUrl ?? '')
        : '';
    final url = raw.trim().isEmpty ? '' : gridThumbnailUrl(raw, size: 96);
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: SizedBox(
        width: 44,
        height: 44,
        child: url.isEmpty
            ? ColoredBox(
                color: Theme.of(context).colorScheme.surfaceContainerHighest,
                child: const Icon(Icons.casino_outlined, size: 20),
              )
            : Image.network(
                url,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => ColoredBox(
                  color:
                      Theme.of(context).colorScheme.surfaceContainerHighest,
                  child: const Icon(Icons.casino_outlined, size: 20),
                ),
              ),
      ),
    );
  }

  Map<String, int> _authorPoints({required bool forMonth}) {
    final points = <String, int>{};
    bool keep(DateTime date) {
      if (!forMonth || !_monthOnly) return true;
      final now = DateTime.now();
      return date.year == now.year && date.month == now.month;
    }

    for (final entry in _templates) {
      if (!keep(entry.createdAt)) continue;
      if (_gameKey != null && entry.gameKey != _gameKey) continue;
      points[entry.authorId] = (points[entry.authorId] ?? 0) + entry.likes;
    }
    for (final entry in _rules) {
      if (!keep(entry.createdAt)) continue;
      if (_gameKey != null && entry.gameKey != _gameKey) continue;
      points[entry.authorId] = (points[entry.authorId] ?? 0) + entry.likes;
    }
    return points;
  }

  List<_ContributorStat> _contributorStats() {
    final names = <String, String>{};
    final likes = <String, int>{};
    final templates = <String, int>{};
    final rules = <String, int>{};

    bool keep(DateTime date) {
      if (!_monthOnly) return true;
      final now = DateTime.now();
      return date.year == now.year && date.month == now.month;
    }

    for (final entry in _templates) {
      if (!keep(entry.createdAt)) continue;
      if (_gameKey != null && entry.gameKey != _gameKey) continue;
      names[entry.authorId] = entry.authorName;
      likes[entry.authorId] = (likes[entry.authorId] ?? 0) + entry.likes;
      templates[entry.authorId] = (templates[entry.authorId] ?? 0) + 1;
    }
    for (final entry in _rules) {
      if (!keep(entry.createdAt)) continue;
      if (_gameKey != null && entry.gameKey != _gameKey) continue;
      names[entry.authorId] = entry.authorName;
      likes[entry.authorId] = (likes[entry.authorId] ?? 0) + entry.likes;
      rules[entry.authorId] = (rules[entry.authorId] ?? 0) + 1;
    }

    final me = ProfileCacheService.instance.profile;
    final ids = likes.keys.toList()
      ..sort((a, b) => (likes[b] ?? 0).compareTo(likes[a] ?? 0));
    return [
      for (final id in ids)
        _ContributorStat(
          id: id,
          name: id == me?.id ? me!.username : (names[id] ?? 'Anonyme'),
          likes: likes[id] ?? 0,
          templates: templates[id] ?? 0,
          rules: rules[id] ?? 0,
        ),
    ];
  }

  static String _rankBadge(int likes) {
    if (likes >= 50) return 'Créateur Or';
    if (likes >= 15) return 'Créateur Argent';
    if (likes >= 1) return 'Créateur Bronze';
    return 'Nouveau';
  }

  static String _ruleExcerpt(String body) {
    final sections = RuleBodyCodec.decode(body);
    if (sections.isEmpty) return body.trim();
    final buf = StringBuffer();
    for (final s in sections.take(2)) {
      final t = s.plainText.trim();
      if (t.isEmpty) continue;
      if (buf.isNotEmpty) buf.write(' · ');
      buf.write(t);
    }
    final out = buf.toString();
    if (out.length <= 140) return out;
    return '${out.substring(0, 137)}…';
  }

  Future<void> _pickGameFilter() async {
    final picked = await _showGamePickerSheet(
      selectedKey: _gameKey,
      allowAll: true,
    );
    if (!mounted || picked == null) return;
    setState(() {
      _gameKey = picked.key;
      _gameTitle = picked.title;
    });
  }

  Future<_PickedForumGame?> _showGamePickerSheet({
    String? selectedKey,
    bool allowAll = false,
  }) {
    return showModalBottomSheet<_PickedForumGame>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) {
        var query = '';
        return StatefulBuilder(
          builder: (ctx, setLocal) {
            bool match(String key) {
              final q = query.trim().toLowerCase();
              if (q.isEmpty) return true;
              return _gameLabel(key).toLowerCase().contains(q) ||
                  key.toLowerCase().contains(q);
            }

            final mine = _collectionGameKeys.where(match).toList();
            final others = _communityOnlyKeys.where(match).toList();
            return SafeArea(
              child: SizedBox(
                height: MediaQuery.sizeOf(ctx).height * 0.72,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                      child: Text(
                        'Choisir un jeu',
                        style: Theme.of(ctx).textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: TextField(
                        autofocus: kSafeAutofocus,
                        decoration: const InputDecoration(
                          hintText: 'Rechercher dans ta collec…',
                          prefixIcon: Icon(Icons.search),
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                        onChanged: (v) => setLocal(() => query = v),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Expanded(
                      child: ListView(
                        children: [
                          if (allowAll)
                            ListTile(
                              leading: const Icon(Icons.apps_rounded),
                              title: const Text('Tous les jeux'),
                              selected: selectedKey == null,
                              onTap: () => Navigator.pop(
                                ctx,
                                const _PickedForumGame(null, null),
                              ),
                            ),
                          if (mine.isNotEmpty) ...[
                            const Padding(
                              padding: EdgeInsets.fromLTRB(16, 8, 16, 4),
                              child: Text(
                                'Ma collection',
                                style: TextStyle(fontWeight: FontWeight.w700),
                              ),
                            ),
                            for (final key in mine)
                              ListTile(
                                leading: const Icon(Icons.casino_outlined),
                                title: Text(_gameLabel(key)),
                                selected: selectedKey == key,
                                onTap: () => Navigator.pop(
                                  ctx,
                                  _PickedForumGame(key, _gameLabel(key)),
                                ),
                              ),
                          ],
                          if (others.isNotEmpty) ...[
                            const Padding(
                              padding: EdgeInsets.fromLTRB(16, 8, 16, 4),
                              child: Text(
                                'Autres (forum)',
                                style: TextStyle(fontWeight: FontWeight.w700),
                              ),
                            ),
                            for (final key in others)
                              ListTile(
                                leading: const Icon(Icons.public_outlined),
                                title: Text(_gameLabel(key)),
                                selected: selectedKey == key,
                                onTap: () => Navigator.pop(
                                  ctx,
                                  _PickedForumGame(key, _gameLabel(key)),
                                ),
                              ),
                          ],
                          if (mine.isEmpty && others.isEmpty)
                            const Padding(
                              padding: EdgeInsets.all(24),
                              child: Text(
                                'Aucun jeu trouvé.',
                                textAlign: TextAlign.center,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  void _announce(bool shared) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          shared
              ? 'Partagé avec la communauté'
              : 'Forum en ligne indisponible : gardé sur cet appareil',
        ),
      ),
    );
  }

  Future<void> _share({bool asRule = false}) async {
    final titleCtrl = TextEditingController();
    final bodyCtrl = TextEditingController();
    final key = _gameKey ??
        widget.gameKey ??
        (widget.item == null
            ? null
            : CommunityRulesService.gameKeyFor(
                bggId: widget.item!.metadata?['bgg_id']?.toString(),
                title: widget.item!.title,
              )) ??
        (_collectionGameKeys.isNotEmpty ? _collectionGameKeys.first : null);

    String? selectedGameKey = key;
    NamedScorePreset? selectedPreset;
    var shareAsRule = asRule;
    if (!mounted) return;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setLocal) {
            final scheme = Theme.of(ctx).colorScheme;
            final item = selectedGameKey == null
                ? null
                : _collectionByKey[selectedGameKey];
            final presets = NamedScorePreset.shareable(item?.metadata);
            final bottom = MediaQuery.viewInsetsOf(ctx).bottom;

            Future<void> publishPreset(NamedScorePreset preset) async {
              if (selectedGameKey == null) return;
              final shared =
                  await CommunityScoreTemplatesService.instance.publish(
                gameKey: selectedGameKey!,
                gameTitle: _gameLabel(selectedGameKey!),
                preset: preset,
              );
              if (ctx.mounted) Navigator.pop(ctx);
              _announce(shared);
              await _load();
              if (!mounted) return;
              setState(() {
                _gameKey = selectedGameKey;
                _gameTitle = _gameLabel(selectedGameKey!);
                _kind = ForumKind.templates;
                _mineOnly = false;
                _sort = 'recent';
              });
            }

            return Padding(
              padding: EdgeInsets.fromLTRB(16, 4, 16, 16 + bottom),
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      shareAsRule
                          ? 'Partager une règle'
                          : 'Partager un template',
                      style: Theme.of(ctx).textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      shareAsRule
                          ? 'Choisis le jeu puis rédige ta règle.'
                          : 'Choisis un jeu de ta collec, puis un de tes modèles.',
                      style: TextStyle(color: scheme.onSurfaceVariant),
                    ),
                    const SizedBox(height: 14),
                    SegmentedButton<bool>(
                      showSelectedIcon: false,
                      segments: const [
                        ButtonSegment(
                          value: false,
                          label: Text('Template'),
                          icon: Icon(Icons.grid_view_rounded, size: 16),
                        ),
                        ButtonSegment(
                          value: true,
                          label: Text('Règle'),
                          icon: Icon(Icons.menu_book_outlined, size: 16),
                        ),
                      ],
                      selected: {shareAsRule},
                      onSelectionChanged: (v) =>
                          setLocal(() => shareAsRule = v.first),
                    ),
                    const SizedBox(height: 14),
                    Material(
                      color: scheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(12),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: () async {
                          final picked = await _showGamePickerSheet(
                            selectedKey: selectedGameKey,
                          );
                          if (picked == null || picked.key == null) return;
                          setLocal(() {
                            selectedGameKey = picked.key;
                            selectedPreset = null;
                          });
                        },
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 14,
                          ),
                          child: Row(
                            children: [
                              Icon(Icons.casino_outlined, color: scheme.primary),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  selectedGameKey == null
                                      ? 'Choisir un jeu…'
                                      : _gameLabel(selectedGameKey!),
                                  style: TextStyle(
                                    fontWeight: FontWeight.w700,
                                    color: selectedGameKey == null
                                        ? scheme.onSurfaceVariant
                                        : scheme.onSurface,
                                  ),
                                ),
                              ),
                              Icon(
                                Icons.expand_more,
                                color: scheme.onSurfaceVariant,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    if (!shareAsRule) ...[
                      const SizedBox(height: 16),
                      Text(
                        'Tes modèles',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 8),
                      if (selectedGameKey == null)
                        Text(
                          'Sélectionne un jeu pour voir tes templates.',
                          style: TextStyle(color: scheme.onSurfaceVariant),
                        )
                      else if (presets.isEmpty)
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: scheme.outlineVariant),
                          ),
                          child: Text(
                            'Aucun template enregistré pour « ${_gameLabel(selectedGameKey!)} ».\n'
                            'Crées-en un depuis une partie (Enregistrer le template).',
                            style: TextStyle(
                              color: scheme.onSurfaceVariant,
                              height: 1.35,
                            ),
                          ),
                        )
                      else
                        for (final preset in presets)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Material(
                              color: selectedPreset?.name == preset.name
                                  ? scheme.primaryContainer
                                  : scheme.surfaceContainerLow,
                              borderRadius: BorderRadius.circular(12),
                              child: InkWell(
                                borderRadius: BorderRadius.circular(12),
                                onTap: () =>
                                    setLocal(() => selectedPreset = preset),
                                child: Padding(
                                  padding: const EdgeInsets.all(12),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Expanded(
                                            child: Text(
                                              preset.name,
                                              style: const TextStyle(
                                                fontWeight: FontWeight.w800,
                                              ),
                                            ),
                                          ),
                                          if (selectedPreset?.name ==
                                              preset.name)
                                            Icon(
                                              Icons.check_circle,
                                              color: scheme.primary,
                                              size: 20,
                                            ),
                                        ],
                                      ),
                                      const SizedBox(height: 6),
                                      Wrap(
                                        spacing: 6,
                                        runSpacing: 6,
                                        children: [
                                          for (final name
                                              in preset.template.lineNames.take(4))
                                            ScoreCategoryChip(
                                              name: name,
                                              compact: true,
                                            ),
                                        ],
                                      ),
                                      const SizedBox(height: 6),
                                      ScoreRuleBadges(
                                        template: preset.template,
                                        compact: true,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                      const SizedBox(height: 8),
                      FilledButton.icon(
                        onPressed: selectedGameKey == null ||
                                selectedPreset == null
                            ? null
                            : () => publishPreset(selectedPreset!),
                        icon: const Icon(Icons.publish_outlined),
                        label: const Text('Publier ce template'),
                      ),
                    ] else ...[
                      const SizedBox(height: 16),
                      TextField(
                        controller: titleCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Titre de la règle',
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: bodyCtrl,
                        minLines: 4,
                        maxLines: 8,
                        decoration: const InputDecoration(
                          labelText: 'Texte de la règle',
                          alignLabelWithHint: true,
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 12),
                      FilledButton.icon(
                        onPressed: selectedGameKey == null
                            ? null
                            : () async {
                                final title = titleCtrl.text.trim();
                                if (title.isEmpty) return;
                                final entry = await CommunityRulesService
                                    .instance
                                    .publish(
                                  gameKey: selectedGameKey!,
                                  gameTitle: _gameLabel(selectedGameKey!),
                                  language: 'fr',
                                  title: title,
                                  body: bodyCtrl.text.trim(),
                                );
                                if (ctx.mounted) Navigator.pop(ctx);
                                _announce(!entry.localOnly);
                                await _load();
                                if (!mounted) return;
                                setState(() {
                                  _gameKey = selectedGameKey;
                                  _gameTitle = _gameLabel(selectedGameKey!);
                                  _kind = ForumKind.rules;
                                  _mineOnly = false;
                                  _sort = 'recent';
                                });
                              },
                        icon: const Icon(Icons.publish_outlined),
                        label: const Text('Publier la règle'),
                      ),
                    ],
                    TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('Annuler'),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
    titleCtrl.dispose();
    bodyCtrl.dispose();
  }

  Future<void> _importTemplate(CommunityScoreTemplate entry) async {
    final renamed = NamedScorePreset(
      name: '${entry.preset.name} de ${entry.authorName}',
      confrontation: entry.preset.confrontation,
      template: entry.preset.template,
      sourceAuthor: entry.authorName,
      imported: true,
      conditions: entry.preset.conditions,
    );
    if (widget.onImportTemplate != null) {
      widget.onImportTemplate!(renamed);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Importé : ${renamed.name}')),
      );
      return;
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Ouvre le Forum depuis la fiche d\'un jeu pour importer ce template.',
        ),
      ),
    );
  }

  Future<void> _openTemplate(CommunityScoreTemplate entry) async {
    final isAuthor = entry.authorId == _meId || entry.authorId == 'local';
    await showScoreTemplatePreview(
      context,
      preset: entry.preset,
      gameTitle: _gameLabel(entry.gameKey),
      authorName: entry.authorName,
      onImport: () => _importTemplate(entry),
      onUnpublish: isAuthor
          ? () async {
              await CommunityScoreTemplatesService.instance.unpublish(entry.id);
              await _load();
            }
          : null,
    );
  }

  void _openRule(CommunityRuleEntry entry) {
    final isAuthor = entry.authorId == _meId ||
        entry.authorId == 'anon' ||
        entry.authorId == 'local';
    final sections = RuleBodyCodec.decode(entry.body);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) {
        return Padding(
          padding: EdgeInsets.fromLTRB(
            16,
            4,
            16,
            16 + MediaQuery.viewInsetsOf(ctx).bottom,
          ),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  entry.title,
                  style: Theme.of(ctx).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                ),
                const SizedBox(height: 4),
                Text(_gameLabel(entry.gameKey)),
                TextButton(
                  onPressed: () {
                    Navigator.pop(ctx);
                    _openContributor(entry.authorId, entry.authorName);
                  },
                  child: Text('@${entry.authorName}'),
                ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Chip(
                    label: Text(entry.language.toUpperCase()),
                    visualDensity: VisualDensity.compact,
                  ),
                ),
                const SizedBox(height: 8),
                if (sections.isEmpty)
                  Text(entry.body)
                else
                  ModularRuleBodyView(sections: sections),
                if (_canAdd(entry)) ...[
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: () {
                      Navigator.pop(ctx);
                      _togglePinned(entry);
                    },
                    icon: Icon(
                      _pinnedIds.contains(entry.id) ? Icons.close : Icons.add,
                    ),
                    label: Text(
                      _pinnedIds.contains(entry.id)
                          ? 'Retirer de mes règles'
                          : 'Ajouter à mes règles',
                    ),
                  ),
                ],
                if (isAuthor) ...[
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: () async {
                      await CommunityRulesService.instance
                          .unpublish(entry.id);
                      if (ctx.mounted) Navigator.pop(ctx);
                      await _load();
                    },
                    icon: const Icon(Icons.delete_outline),
                    label: const Text('Retirer du forum'),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  void _openContributor(String authorId, String authorName) {
    final templates = [
      for (final e in _templates)
        if (e.authorId == authorId) e,
    ]..sort((a, b) => b.likes.compareTo(a.likes));
    final rules = [
      for (final e in _rules)
        if (e.authorId == authorId) e,
    ]..sort((a, b) => b.likes.compareTo(a.likes));
    final likes = _authorPoints(forMonth: false)[authorId] ?? 0;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) {
        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.7,
          minChildSize: 0.4,
          maxChildSize: 0.95,
          builder: (ctx, scroll) {
            return ListView(
              controller: scroll,
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
              children: [
                Text(
                  '@$authorName',
                  style: Theme.of(ctx).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                ),
                Text(
                  '${_rankBadge(likes)} · $likes likes · ${templates.length} templates · ${rules.length} règles',
                ),
                const SizedBox(height: 12),
                Text(
                  'Templates',
                  style: Theme.of(ctx).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                ),
                if (templates.isEmpty)
                  const Text('Aucun template.')
                else
                  for (final e in templates)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(e.preset.name),
                      subtitle: Text('${e.likes} likes · ${_gameLabel(e.gameKey)}'),
                      trailing: IconButton(
                        tooltip: 'Liker',
                        onPressed: () async {
                          await CommunityScoreTemplatesService.instance
                              .toggleLike(e.id);
                          await _load();
                          if (ctx.mounted) Navigator.pop(ctx);
                          _openContributor(authorId, authorName);
                        },
                        icon: const Icon(Icons.favorite_border),
                      ),
                      onTap: () {
                        Navigator.pop(ctx);
                        _openTemplate(e);
                      },
                    ),
                const SizedBox(height: 8),
                Text(
                  'Règles',
                  style: Theme.of(ctx).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                ),
                if (rules.isEmpty)
                  const Text('Aucune règle.')
                else
                  for (final e in rules)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(e.title),
                      subtitle: Text('${e.likes} likes · ${_gameLabel(e.gameKey)}'),
                      onTap: () {
                        Navigator.pop(ctx);
                        _openRule(e);
                      },
                    ),
              ],
            );
          },
        );
      },
    );
  }
}

class _ContributorStat {
  final String id;
  final String name;
  final int likes;
  final int templates;
  final int rules;

  const _ContributorStat({
    required this.id,
    required this.name,
    required this.likes,
    required this.templates,
    required this.rules,
  });
}

class _ForumTabs extends StatelessWidget {
  final ForumKind kind;
  final ValueChanged<ForumKind> onChanged;

  const _ForumTabs({required this.kind, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    Widget tab(ForumKind value, String label) {
      final selected = kind == value;
      return Expanded(
        child: Material(
          color: selected
              ? scheme.surfaceContainerHighest
              : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          child: InkWell(
            onTap: () => onChanged(value),
            borderRadius: BorderRadius.circular(10),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Text(
                label,
                textAlign: TextAlign.center,
                maxLines: 1,
                softWrap: false,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                  color: selected ? scheme.onSurface : scheme.onSurfaceVariant,
                ),
              ),
            ),
          ),
        ),
      );
    }

    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          tab(ForumKind.templates, '📐 Templates'),
          tab(ForumKind.rules, '📖 Règles'),
          tab(ForumKind.contributors, '🏆 Contributeurs'),
        ],
      ),
    );
  }
}

class _PickedForumGame {
  final String? key;
  final String? title;
  const _PickedForumGame(this.key, this.title);
}

class _FilterBar extends StatelessWidget {
  final String? gameKey;
  final String Function(String) gameLabelOf;
  final String sort;
  final bool mineOnly;
  final bool monthOnly;
  final bool showSort;
  final bool showMonth;
  final String search;
  final ValueChanged<String> onSearch;
  final VoidCallback onPickGame;
  final ValueChanged<String> onSort;
  final ValueChanged<bool> onMineOnly;
  final ValueChanged<bool> onMonthOnly;

  const _FilterBar({
    required this.gameKey,
    required this.gameLabelOf,
    required this.sort,
    required this.mineOnly,
    required this.monthOnly,
    required this.showSort,
    required this.showMonth,
    required this.search,
    required this.onSearch,
    required this.onPickGame,
    required this.onSort,
    required this.onMineOnly,
    required this.onMonthOnly,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final gameLabel =
        gameKey == null ? 'Tous les jeux' : gameLabelOf(gameKey!);
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: SizedBox(
                height: 40,
                child: TextField(
                  decoration: const InputDecoration(
                    hintText: 'Rechercher…',
                    isDense: true,
                    prefixIcon: Icon(Icons.search, size: 18),
                    border: OutlineInputBorder(),
                    contentPadding: EdgeInsets.symmetric(horizontal: 8),
                  ),
                  onChanged: onSearch,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Material(
              color: scheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(10),
              child: InkWell(
                onTap: onPickGame,
                borderRadius: BorderRadius.circular(10),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minWidth: 132, maxWidth: 180),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 10,
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.casino_outlined,
                          size: 16,
                          color: scheme.primary,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            gameLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        Icon(
                          Icons.expand_more,
                          size: 16,
                          color: scheme.onSurfaceVariant,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
        if (showSort) ...[
          const SizedBox(height: 6),
          SizedBox(
            height: 40,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                _SortChip(
                  label: '🔥 Plus likés',
                  selected: sort == 'likes' && !mineOnly,
                  onTap: () {
                    onMineOnly(false);
                    onSort('likes');
                  },
                ),
                _SortChip(
                  label: '🕒 Plus récents',
                  selected: sort == 'recent' && !mineOnly,
                  onTap: () {
                    onMineOnly(false);
                    onSort('recent');
                  },
                ),
                _SortChip(
                  label: '⭐ Top créateurs',
                  selected: sort == 'author' && !mineOnly,
                  onTap: () {
                    onMineOnly(false);
                    onSort('author');
                  },
                ),
                _SortChip(
                  label: '👤 Mes partages',
                  selected: mineOnly,
                  onTap: () => onMineOnly(!mineOnly),
                ),
              ],
            ),
          ),
        ],
        if (showMonth) ...[
          const SizedBox(height: 6),
          SegmentedButton<bool>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: false, label: Text('Toujours')),
              ButtonSegment(value: true, label: Text('Ce mois-ci')),
            ],
            selected: {monthOnly},
            onSelectionChanged: (v) => onMonthOnly(v.first),
          ),
        ],
      ],
    );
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
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Material(
        color: selected
            ? scheme.secondaryContainer
            : Colors.transparent,
        borderRadius: BorderRadius.circular(999),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(999),
          child: Container(
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(999),
              border: Border.all(
                color: selected
                    ? scheme.secondaryContainer
                    : scheme.outlineVariant.withValues(alpha: 0.7),
              ),
            ),
            child: Text(
              label,
              softWrap: false,
              style: TextStyle(
                fontSize: 12.5,
                height: 1.2,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: selected
                    ? scheme.onSecondaryContainer
                    : scheme.onSurface,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _BentoGrid extends StatelessWidget {
  final List<Widget> children;
  final double? cardHeight;

  const _BentoGrid({required this.children, this.cardHeight});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        final columns = w >= 1100 ? 3 : (w >= 720 ? 2 : 1);
        return GridView.builder(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 96),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: columns,
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            // Cartes compactes : plus larges que hautes (évite le vide).
            childAspectRatio: columns == 1 ? 2.05 : 1.75,
            mainAxisExtent: cardHeight,
          ),
          itemCount: children.length,
          itemBuilder: (_, i) => children[i],
        );
      },
    );
  }
}

class _TemplateCard extends StatelessWidget {
  final CommunityScoreTemplate entry;
  final String gameLabel;
  final Widget thumb;
  final String badge;
  final bool liked;
  final VoidCallback onAuthor;
  final VoidCallback onOpen;
  final VoidCallback onLike;
  final VoidCallback onImport;

  const _TemplateCard({
    required this.entry,
    required this.gameLabel,
    required this.thumb,
    required this.badge,
    required this.liked,
    required this.onAuthor,
    required this.onOpen,
    required this.onLike,
    required this.onImport,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final template = entry.preset.template;
    return Material(
      color: scheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: scheme.outlineVariant),
      ),
      child: InkWell(
        onTap: onOpen,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 10, 10, 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  thumb,
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: scheme.primary.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            gameLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 11,
                              color: scheme.primary,
                            ),
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          entry.preset.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 15,
                          ),
                        ),
                      ],
                    ),
                  ),
                  GestureDetector(
                    onTap: onAuthor,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        ProfileAvatar(
                          fallbackInitial: entry.authorName,
                          radius: 12,
                        ),
                        const SizedBox(width: 6),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              entry.authorName,
                              style: TextStyle(
                                color: scheme.primary,
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              badge,
                              style: TextStyle(
                                fontSize: 10,
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Expanded(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      flex: 3,
                      child: SingleChildScrollView(
                        physics: const NeverScrollableScrollPhysics(),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              spacing: 4,
                              runSpacing: 4,
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 7,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: scheme.surfaceContainerHighest,
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: Text(
                                    entry.preset.confrontation.label,
                                    style: const TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                for (final name
                                    in template.lineNames.take(5))
                                  ScoreCategoryChip(
                                    name: name,
                                    compact: true,
                                  ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            ScoreRuleBadges(
                              template: template,
                              compact: true,
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      flex: 2,
                      child: ScoreTemplateMiniGrid(
                        template: template,
                        players: 2,
                      ),
                    ),
                  ],
                ),
              ),
              Row(
                children: [
                  IconButton(
                    tooltip: 'Liker',
                    visualDensity: VisualDensity.compact,
                    onPressed: onLike,
                    icon: Icon(
                      liked ? Icons.favorite : Icons.favorite_border,
                      size: 18,
                      color: liked ? Colors.redAccent : null,
                    ),
                  ),
                  Text('${entry.likes}'),
                  const Spacer(),
                  TextButton.icon(
                    onPressed: onOpen,
                    icon: const Icon(Icons.visibility_outlined, size: 16),
                    label: const Text('Voir le tableau'),
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                    ),
                  ),
                  TextButton(
                    onPressed: onImport,
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                    ),
                    child: const Text('+ Importer'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RuleCard extends StatelessWidget {
  final CommunityRuleEntry entry;
  final String gameLabel;
  final Widget thumb;
  final String badge;
  final bool liked;
  final String excerpt;
  final VoidCallback onAuthor;
  final VoidCallback onOpen;
  final VoidCallback onLike;
  final bool added;
  final VoidCallback? onToggleAdded;

  const _RuleCard({
    required this.entry,
    required this.gameLabel,
    required this.thumb,
    required this.badge,
    required this.liked,
    required this.excerpt,
    required this.onAuthor,
    required this.onOpen,
    required this.onLike,
    required this.added,
    this.onToggleAdded,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: scheme.outlineVariant),
      ),
      child: InkWell(
        onTap: onOpen,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  thumb,
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          gameLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 13,
                          ),
                        ),
                        Text(
                          entry.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              GestureDetector(
                onTap: onAuthor,
                child: Text(
                  '@${entry.authorName} · $badge',
                  style: TextStyle(color: scheme.primary, fontSize: 12),
                ),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 4,
                children: [
                  Chip(
                    visualDensity: VisualDensity.compact,
                    label: Text(
                      entry.language.toUpperCase(),
                      style: const TextStyle(fontSize: 11),
                    ),
                  ),
                  const Chip(
                    visualDensity: VisualDensity.compact,
                    label: Text('Règle', style: TextStyle(fontSize: 11)),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Expanded(
                child: Text(
                  excerpt,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
              Row(
                children: [
                  IconButton(
                    tooltip: 'Liker',
                    onPressed: onLike,
                    icon: Icon(
                      liked ? Icons.favorite : Icons.favorite_border,
                      size: 18,
                      color: liked ? Colors.redAccent : null,
                    ),
                  ),
                  Text('${entry.likes}'),
                  const Spacer(),
                  if (onToggleAdded == null)
                    TextButton(
                      onPressed: onOpen,
                      child: const Text('👁 Aperçu'),
                    )
                  else
                    TextButton.icon(
                      onPressed: onToggleAdded,
                      icon: Icon(added ? Icons.check : Icons.add, size: 16),
                      label: Text(added ? 'Ajoutée' : 'Ajouter'),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PodiumTile extends StatelessWidget {
  final int place;
  final String name;
  final int likes;
  final String badge;
  final VoidCallback onTap;

  const _PodiumTile({
    required this.place,
    required this.name,
    required this.likes,
    required this.badge,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final medal = switch (place) {
      1 => '🥇',
      2 => '🥈',
      _ => '🥉',
    };
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Material(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Column(
              children: [
                Text(medal, style: const TextStyle(fontSize: 22)),
                const SizedBox(height: 4),
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                Text('$likes likes', style: const TextStyle(fontSize: 11)),
                Text(badge, style: const TextStyle(fontSize: 10)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
