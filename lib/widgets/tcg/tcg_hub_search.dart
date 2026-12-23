import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../models/card_subcategory.dart';
import '../../models/collection_item.dart';
import '../../models/pokemon_card_lang.dart';
import '../../models/tcg_set_info.dart';
import '../../screens/tcg/tcg_global_search_screen.dart';
import '../../services/card_catalog_service.dart';
import '../../services/card_hub_preferences.dart';
import '../../services/collection_refresh.dart';
import '../../services/user_card_collection_service.dart';
import '../../utils/tcg_bulk_add.dart';
import '../../utils/tcg_search_ranking.dart';
import '../bgg_network_image.dart';
import '../cover_preview_sheet.dart';

typedef TcgHubSearchFn = Future<List<Map<String, String>>> Function(
  String query,
  CardSubcategory subcategory,
);
typedef TcgHubAddFn = Future<bool> Function(
  BuildContext context,
  CardSubcategory subcategory,
  TcgCatalogCard card,
);
typedef TcgHubWishlistFn = Future<bool> Function(
  BuildContext context,
  CardSubcategory subcategory,
  TcgCatalogCard card,
  bool currentlyInWishlist,
);

const tcgHubSearchDebounce = Duration(milliseconds: 350);

/// Univers interrogés par « Mes TCG » quand l'utilisateur n'a encore rien.
const _starterUniverses = [
  CardSubcategory.pokemon,
  CardSubcategory.magic,
  CardSubcategory.yugioh,
  CardSubcategory.onepiece,
];

enum _ScopeKind { mine, one, all }

class _Hit {
  final CardSubcategory subcategory;
  final Map<String, String> raw;
  final TcgCatalogCard card;

  _Hit(this.subcategory, this.raw)
      : card = CardCatalogService.catalogCardFromSearchHit(raw, subcategory);

  String get key => '${subcategory.dbValue}:'
      '${UserCardCollectionService.catalogKeyForTcgCard(card, subcategory)}';
}

/// Recherche catalogue multi-TCG directement dans le Hub Cartes.
class TcgHubSearch extends StatefulWidget {
  /// Univers présents dans la collection (ordre du hub).
  final List<CardSubcategory> activeUniverses;

  /// Collection actuelle, pour « possédée » et « wishlist ».
  final List<CollectionItem> items;

  /// Injections tests.
  final TcgHubSearchFn? search;
  final TcgHubAddFn? onAdd;
  final TcgHubWishlistFn? onToggleWishlist;

  const TcgHubSearch({
    super.key,
    required this.activeUniverses,
    required this.items,
    this.search,
    this.onAdd,
    this.onToggleWishlist,
  });

  @override
  State<TcgHubSearch> createState() => _TcgHubSearchState();
}

class _TcgHubSearchState extends State<TcgHubSearch> {
  final _controller = TextEditingController();
  final _scroll = ScrollController();
  Timer? _debounce;

  _ScopeKind _scope = _ScopeKind.mine;
  CardSubcategory? _only;

  /// Ignore les réponses d'une recherche dépassée.
  int _generation = 0;
  int _pending = 0;
  String _query = '';
  List<_Hit> _hits = [];
  bool _open = false;
  String? _error;
  String _pokemonLang = PokemonCardLang.fr;

  /// Retours immédiats avant rechargement de la collection.
  final _added = <String, int>{};
  final _wishOverride = <String, bool>{};
  final _busy = <String>{};

  @override
  void initState() {
    super.initState();
    _loadLang();
  }

  @override
  void didUpdateWidget(covariant TcgHubSearch oldWidget) {
    super.didUpdateWidget(oldWidget);
    // La collection rechargée fait foi.
    if (!identical(oldWidget.items, widget.items)) {
      _added.clear();
      _wishOverride.clear();
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _loadLang() async {
    final lang = await CardHubPreferences.loadPokemonLang();
    if (mounted) _pokemonLang = lang;
  }

  List<CardSubcategory> get _mine {
    final active = [
      for (final s in widget.activeUniverses)
        if (s.supportsCatalogSearch) s,
    ];
    return active.isEmpty ? _starterUniverses : active;
  }

  List<CardSubcategory> get _targets => switch (_scope) {
        _ScopeKind.mine => _mine,
        _ScopeKind.one => [_only!],
        _ScopeKind.all => [
            for (final s in CardSubcategory.hubOrder)
              if (s.supportsCatalogSearch) s,
          ],
      };

  Future<List<Map<String, String>>> _runSearch(
    String query,
    CardSubcategory sub,
  ) {
    final custom = widget.search;
    if (custom != null) return custom(query, sub);
    return CardCatalogService.search(
      query,
      subcategory: sub,
      pokemonLang: _pokemonLang,
    );
  }

  void _onChanged(String value) {
    _debounce?.cancel();
    final q = value.trim();
    if (q.length < 2) {
      _generation++;
      setState(() {
        _open = false;
        _hits = [];
        _pending = 0;
        _query = '';
      });
      return;
    }
    setState(() {});
    _debounce = Timer(tcgHubSearchDebounce, () => _search(q));
  }

  Future<void> _search(String q) async {
    _debounce?.cancel();
    if (!mounted || q.length < 2) return;
    final generation = ++_generation;
    final targets = _targets;
    final perUniverse = targets.length == 1 ? 30 : 8;
    setState(() {
      _query = q;
      _open = true;
      _hits = [];
      _error = null;
      _pending = targets.length;
    });
    if (_scroll.hasClients) _scroll.jumpTo(0);

    await Future.wait([
      for (final sub in targets)
        () async {
          var raw = const <Map<String, String>>[];
          String? error;
          try {
            raw = await _runSearch(q, sub);
            if (raw.isEmpty && targets.length == 1) {
              error = widget.search == null
                  ? CardCatalogService.lastSearchError
                  : null;
            }
          } catch (_) {
            error = 'Catalogue ${sub.label} indisponible.';
          }
          if (!mounted || generation != _generation) return;
          setState(() {
            // Ajout en fin de liste : rien ne bouge sous le curseur.
            _hits = [
              ..._hits,
              for (final h
                  in sortCatalogHitsPreferImage(raw).take(perUniverse))
                _Hit(sub, h),
            ];
            _error ??= error;
            _pending--;
          });
        }(),
    ]);
  }

  void _selectScope(_ScopeKind kind, [CardSubcategory? sub]) {
    setState(() {
      _scope = kind;
      _only = sub;
    });
    final q = _controller.text.trim();
    if (q.length >= 2) _search(q);
  }

  void _close() {
    _debounce?.cancel();
    _generation++;
    _controller.clear();
    setState(() {
      _open = false;
      _hits = [];
      _pending = 0;
      _query = '';
    });
  }

  Iterable<CollectionItem> _matching(_Hit hit) {
    final key = UserCardCollectionService.catalogKeyForTcgCard(
      hit.card,
      hit.subcategory,
    );
    return widget.items.where(
      (i) =>
          i.cardSubcategory == hit.subcategory &&
          UserCardCollectionService.catalogIdFromMetadata(
                i.metadata,
                hit.subcategory,
              ) ==
              key,
    );
  }

  int _ownedCount(_Hit hit) {
    var count = _added[hit.key] ?? 0;
    for (final item in _matching(hit)) {
      if (!item.isWishlist && !item.isSold) count += item.quantity;
    }
    return count;
  }

  bool _inWishlist(_Hit hit) =>
      _wishOverride[hit.key] ?? _matching(hit).any((i) => i.isWishlist);

  void _toast(String message) {
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 2),
        ),
      );
  }

  Future<void> _add(_Hit hit) async {
    if (!_busy.add('add:${hit.key}')) return;
    setState(() {});
    var ok = false;
    try {
      ok = await (widget.onAdd ??
          (context, sub, card) =>
              silentAddTcgCard(context, subcategory: sub, card: card))(
        context,
        hit.subcategory,
        hit.card,
      );
    } catch (_) {
      ok = false;
    }
    if (!mounted) return;
    setState(() {
      _busy.remove('add:${hit.key}');
      if (ok) _added[hit.key] = (_added[hit.key] ?? 0) + 1;
    });
    _toast(ok ? '${hit.card.name} ajoutée à ta collection' : 'Ajout impossible');
  }

  Future<void> _toggleWishlist(_Hit hit) async {
    if (!_busy.add('wish:${hit.key}')) return;
    final was = _inWishlist(hit);
    setState(() {});
    var ok = false;
    try {
      ok = await (widget.onToggleWishlist ??
          (context, sub, card, current) async {
            final done = await toggleTcgWishlist(
              context,
              subcategory: sub,
              card: card,
              currentlyInWishlist: current,
            );
            // Le retrait ne notifie pas les écrans de lui-même.
            if (done && current) CollectionRefresh.instance.bump();
            return done;
          })(context, hit.subcategory, hit.card, was);
    } catch (_) {
      ok = false;
    }
    if (!mounted) return;
    setState(() {
      _busy.remove('wish:${hit.key}');
      if (ok) _wishOverride[hit.key] = !was;
    });
    if (!ok) {
      _toast('Wishlist indisponible');
    } else {
      _toast(was ? 'Retirée de la wishlist' : 'Ajoutée à la wishlist');
    }
  }

  void _openFullResults(CardSubcategory sub) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => TcgGlobalSearchScreen(
          subcategory: sub,
          query: _query,
          pokemonLang: _pokemonLang,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): _close,
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            key: const ValueKey('hub_search_field'),
            controller: _controller,
            textInputAction: TextInputAction.search,
            onChanged: _onChanged,
            onSubmitted: (v) => _search(v.trim()),
            decoration: InputDecoration(
              hintText: 'Rechercher une carte…',
              isDense: true,
              prefixIcon: const Icon(Icons.search, size: 20),
              suffixIcon: _controller.text.isEmpty
                  ? null
                  : IconButton(
                      key: const ValueKey('hub_search_clear'),
                      tooltip: 'Fermer la recherche',
                      mouseCursor: SystemMouseCursors.click,
                      icon: const Icon(Icons.close),
                      onPressed: _close,
                    ),
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              _scopeChip(
                'Mes TCG',
                selected: _scope == _ScopeKind.mine,
                onTap: () => _selectScope(_ScopeKind.mine),
              ),
              for (final sub in widget.activeUniverses)
                if (sub.supportsCatalogSearch)
                  _scopeChip(
                    sub.label,
                    selected: _scope == _ScopeKind.one && _only == sub,
                    onTap: () => _selectScope(_ScopeKind.one, sub),
                  ),
              _scopeChip(
                'Tous',
                selected: _scope == _ScopeKind.all,
                onTap: () => _selectScope(_ScopeKind.all),
              ),
            ],
          ),
          if (_open) ...[
            const SizedBox(height: 8),
            _panel(context),
          ],
        ],
      ),
    );
  }

  Widget _scopeChip(
    String label, {
    required bool selected,
    required VoidCallback onTap,
  }) {
    return ChoiceChip(
      key: ValueKey('hub_scope_$label'),
      label: Text(label),
      selected: selected,
      showCheckmark: false,
      visualDensity: VisualDensity.compact,
      mouseCursor: SystemMouseCursors.click,
      onSelected: (_) => onTap(),
    );
  }

  Widget _panel(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final loading = _pending > 0;
    final status = loading
        ? (_hits.isEmpty
            ? 'Recherche en cours…'
            : '${_hits.length} résultats · recherche en cours…')
        : _hits.isEmpty
            ? (_error ?? 'Aucune carte trouvée pour « $_query ».')
            : '${_hits.length} résultat${_hits.length > 1 ? 's' : ''}';
    final maxHeight = (MediaQuery.sizeOf(context).height * 0.55)
        .clamp(240.0, 480.0)
        .toDouble();

    return Material(
      key: const ValueKey('hub_search_panel'),
      color: scheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: scheme.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 2, 4, 2),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    status,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: scheme.onSurfaceVariant,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                IconButton(
                  key: const ValueKey('hub_search_panel_close'),
                  tooltip: 'Fermer les résultats',
                  mouseCursor: SystemMouseCursors.click,
                  icon: const Icon(Icons.close, size: 18),
                  onPressed: _close,
                ),
              ],
            ),
          ),
          SizedBox(
            height: 2,
            child: loading ? const LinearProgressIndicator() : null,
          ),
          if (_hits.isNotEmpty)
            ConstrainedBox(
              constraints: BoxConstraints(maxHeight: maxHeight),
              child: ListView.builder(
                controller: _scroll,
                primary: false,
                shrinkWrap: true,
                physics: const ClampingScrollPhysics(),
                itemCount: _hits.length,
                itemBuilder: (context, i) => _row(context, _hits[i]),
              ),
            ),
          if (_scope == _ScopeKind.one && _hits.isNotEmpty)
            TextButton(
              onPressed: () => _openFullResults(_only!),
              style: const ButtonStyle(
                mouseCursor: WidgetStatePropertyAll(SystemMouseCursors.click),
              ),
              child: Text('Tous les résultats ${_only!.label}'),
            ),
        ],
      ),
    );
  }

  Widget _row(BuildContext context, _Hit hit) {
    final scheme = Theme.of(context).colorScheme;
    final owned = _ownedCount(hit);
    final wish = _inWishlist(hit);
    final image = hit.card.imageUrl;
    final subtitle = tcgSearchHitSubtitle(hit.raw);
    const buttonStyle = ButtonStyle(
      mouseCursor: WidgetStatePropertyAll(SystemMouseCursors.click),
      visualDensity: VisualDensity.compact,
    );

    final actions = Wrap(
      spacing: 6,
      runSpacing: 4,
      children: [
        FilledButton.tonalIcon(
          style: buttonStyle,
          onPressed:
              _busy.contains('add:${hit.key}') ? null : () => _add(hit),
          icon: Icon(owned > 0 ? Icons.check : Icons.add, size: 16),
          label: const Text('Collection'),
        ),
        OutlinedButton.icon(
          style: buttonStyle,
          onPressed: _busy.contains('wish:${hit.key}')
              ? null
              : () => _toggleWishlist(hit),
          icon: Icon(
            wish ? Icons.favorite : Icons.favorite_border,
            size: 16,
            color: wish ? Colors.redAccent : null,
          ),
          label: const Text('Wishlist'),
        ),
      ],
    );

    final info = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          hit.card.name,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        if (subtitle.isNotEmpty)
          Text(
            subtitle,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 12),
          ),
        const SizedBox(height: 4),
        Wrap(
          spacing: 6,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            _UniverseBadge(subcategory: hit.subcategory),
            if (owned > 0)
              Text(
                'Dans ta collection ×$owned',
                style: TextStyle(color: scheme.primary, fontSize: 11),
              ),
          ],
        ),
      ],
    );

    void preview() => showCoverPreview(
          context,
          imageUrl: image,
          title: hit.card.name,
        );

    return InkWell(
      key: ValueKey('hub_hit_${hit.key}'),
      mouseCursor: image == null
          ? SystemMouseCursors.basic
          : SystemMouseCursors.click,
      onTap: image == null ? null : preview,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final wide = constraints.maxWidth >= 560;
            return Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(5),
                  child: SizedBox(
                    width: 48,
                    height: 67,
                    child: image == null
                        ? ColoredBox(
                            color: scheme.surfaceContainerHighest,
                            child: Icon(hit.subcategory.icon, size: 20),
                          )
                        : BggNetworkImage(url: image, fit: BoxFit.cover),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: wide
                      ? info
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            info,
                            const SizedBox(height: 6),
                            actions,
                          ],
                        ),
                ),
                if (wide) ...[const SizedBox(width: 12), actions],
              ],
            );
          },
        ),
      ),
    );
  }
}

class _UniverseBadge extends StatelessWidget {
  final CardSubcategory subcategory;

  const _UniverseBadge({required this.subcategory});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: subcategory.color,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        subcategory.label,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 10,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}
