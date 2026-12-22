import 'package:flutter/material.dart';
import '../utils/platform_input.dart';

import '../models/card_subcategory.dart';
import '../models/pokemon_card_lang.dart';
import '../services/card_catalog_service.dart';
import '../services/card_hub_preferences.dart';
import '../services/card_search_history.dart';
import '../utils/tcg_search_ranking.dart';
import 'bgg_network_image.dart';
import 'cover_preview_sheet.dart';
import 'ui/empty_state.dart';

/// Recherche rapide carte : univers + résultats (bottom sheet).
Future<Map<String, String>?> showCardQuickSearchSheet(
  BuildContext context, {
  CardSubcategory initialSub = CardSubcategory.pokemon,
  String? initialPokemonLang,
  /// Si false, restaure le dernier univers / langue du hub.
  bool lockUniverse = false,
  VoidCallback? onManualEntry,
}) {
  return showModalBottomSheet<Map<String, String>>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    builder: (ctx) => _CardQuickSearchSheet(
      initialSub: initialSub,
      initialPokemonLang: initialPokemonLang,
      lockUniverse: lockUniverse,
      onManualEntry: onManualEntry,
    ),
  );
}

class _CardQuickSearchSheet extends StatefulWidget {
  final CardSubcategory initialSub;
  final String? initialPokemonLang;
  final bool lockUniverse;
  final VoidCallback? onManualEntry;

  const _CardQuickSearchSheet({
    required this.initialSub,
    this.initialPokemonLang,
    this.lockUniverse = false,
    this.onManualEntry,
  });

  @override
  State<_CardQuickSearchSheet> createState() => _CardQuickSearchSheetState();
}

class _CardQuickSearchSheetState extends State<_CardQuickSearchSheet> {
  late CardSubcategory _sub = widget.initialSub.supportsCatalogSearch
      ? widget.initialSub
      : CardSubcategory.pokemon;
  late String _pokemonLang =
      widget.initialPokemonLang ?? PokemonCardLang.fr;
  final _controller = TextEditingController();
  List<Map<String, String>> _results = [];
  List<String> _history = [];
  bool _loading = false;
  bool _searched = false;
  bool _prefsReady = false;

  @override
  void initState() {
    super.initState();
    _bootstrap();
  }

  Future<void> _bootstrap() async {
    final sub = await CardHubPreferences.loadSubcategory();
    final lang = await CardHubPreferences.loadPokemonLang();
    final history = await CardSearchHistory.load();
    if (!mounted) return;
    setState(() {
      if (!widget.lockUniverse) {
        _sub = sub;
        _pokemonLang = widget.initialPokemonLang ?? lang;
      } else if (widget.initialPokemonLang == null) {
        _pokemonLang = lang;
      }
      _history = history;
      _prefsReady = true;
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _persistHubChoice() {
    return CardHubPreferences.save(
      subcategory: _sub,
      pokemonLang: _pokemonLang,
    );
  }

  Future<void> _search([String? raw]) async {
    final q = (raw ?? _controller.text).trim();
    if (q.length < 2) return;
    if (raw != null) _controller.text = q;

    setState(() {
      _loading = true;
      _searched = true;
    });

    await _persistHubChoice();
    final res = await CardCatalogService.search(
      q,
      subcategory: _sub,
      pokemonLang: _sub.hasCatalogLanguageFilter
          ? _pokemonLang
          : PokemonCardLang.fr,
    );
    final history = await CardSearchHistory.add(q);

    if (!mounted) return;
    setState(() {
      _results = res;
      _history = history;
      _loading = false;
    });
  }

  void _pickResult(Map<String, String> card) {
    Navigator.pop(context, {
      ...card,
      'subcategory': _sub.dbValue,
    });
  }

  @override
  Widget build(BuildContext context) {
    final height = MediaQuery.sizeOf(context).height * 0.88;
    final catalog = CardCatalogService.catalogLabel(_sub);

    return SizedBox(
      height: height,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
            child: Text(
              'Trouver une carte',
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
            ),
          ),
          SizedBox(
            height: 44,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              children: [
                for (final s in CardSubcategory.values.where(
                  (c) => c.supportsCatalogSearch,
                ))
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: FilterChip(
                      label: Text(s.label, style: const TextStyle(fontSize: 12)),
                      selected: _sub == s,
                      onSelected: (_) {
                        setState(() => _sub = s);
                        _persistHubChoice();
                        if (_controller.text.trim().length >= 2) _search();
                      },
                      avatar: Icon(s.icon, size: 16, color: s.color),
                      showCheckmark: false,
                    ),
                  ),
              ],
            ),
          ),
          if (_sub.hasCatalogLanguageFilter)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
              child: Row(
                children: [
                  Text(
                    'Langue du catalogue',
                    style: TextStyle(
                      fontSize: 11,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(width: 8),
                  for (final lang in PokemonCardLang.all)
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: FilterChip(
                        label: Text(
                          PokemonCardLang.shortLabel(lang),
                          style: const TextStyle(fontSize: 11),
                        ),
                        selected: _pokemonLang == lang,
                        visualDensity: VisualDensity.compact,
                        onSelected: (_) {
                          setState(() => _pokemonLang = lang);
                          _persistHubChoice();
                          if (_controller.text.trim().length >= 2) _search();
                        },
                        showCheckmark: false,
                      ),
                    ),
                ],
              ),
            ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: TextField(
              controller: _controller,
              autofocus: kSafeAutofocus,
              textInputAction: TextInputAction.search,
              onSubmitted: (_) => _search(),
              decoration: InputDecoration(
                hintText: _sub == CardSubcategory.pokemon
                    ? 'Dracaufeu, Pikachu…'
                    : 'Nom de la carte…',
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: _loading
                    ? const Padding(
                        padding: EdgeInsets.all(12),
                        child: SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      )
                    : IconButton(
                        icon: const Icon(Icons.arrow_forward_rounded),
                        onPressed: _search,
                      ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 6, 20, 8),
            child: Text(
              CardCatalogService.lastSearchError ?? catalog,
              style: TextStyle(
                fontSize: 11,
                color: CardCatalogService.lastSearchError != null
                    ? Theme.of(context).colorScheme.error
                    : Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          Expanded(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 220),
              child: _buildBody(),
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Row(
                children: [
                  if (widget.onManualEntry != null)
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () {
                          Navigator.pop(context);
                          widget.onManualEntry!();
                        },
                        icon: const Icon(Icons.edit_outlined, size: 18),
                        label: const Text('Saisie manuelle'),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBody() {
    if (!_searched) {
      if (_prefsReady && _history.isNotEmpty) {
        return ListView(
          key: const ValueKey('history'),
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          children: [
            Text(
              'Récentes',
              style: Theme.of(context).textTheme.labelLarge?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final q in _history)
                  ActionChip(
                    label: Text(q),
                    onPressed: () => _search(q),
                  ),
              ],
            ),
          ],
        );
      }
      return EmptyState(
        key: const ValueKey('hint'),
        icon: Icons.style_outlined,
        title: 'Tape au moins 2 lettres',
        message: 'Choisis l\'univers puis lance la recherche.',
        iconColor: _sub.color,
      );
    }
    if (_loading) {
      return const Center(
        key: ValueKey('load'),
        child: CircularProgressIndicator(),
      );
    }
    if (_results.isEmpty) {
      return EmptyState(
        key: const ValueKey('empty'),
        icon: Icons.sentiment_dissatisfied_outlined,
        title: 'Aucun résultat',
        message: 'Essaie un autre nom ou passe en saisie manuelle.',
        iconColor: _sub.color,
      );
    }
    return ListView.separated(
      key: const ValueKey('list'),
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      itemCount: _results.length,
      separatorBuilder: (_, _) => const SizedBox(height: 6),
      itemBuilder: (context, i) {
        final c = _results[i];
        final img = c['image_url'];
        return Material(
          color: Theme.of(context).colorScheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(14),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => _pickResult(c),
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: img != null && img.isNotEmpty
                        ? SizedBox(
                            width: 48,
                            height: 66,
                            child: BggNetworkImage(url: img),
                          )
                        : Container(
                            width: 48,
                            height: 66,
                            color: _sub.color.withValues(alpha: 0.12),
                            child: Icon(Icons.style, color: _sub.color),
                          ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          c['title'] ?? '',
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          tcgSearchHitSubtitle(c).isEmpty
                              ? 'Série inconnue'
                              : tcgSearchHitSubtitle(c),
                          style: TextStyle(
                            fontSize: 12,
                            color: Theme.of(context)
                                .colorScheme
                                .onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Aperçu',
                    icon: const Icon(Icons.zoom_in),
                    onPressed: () => showCoverPreview(
                      context,
                      imageUrl: img,
                      title: c['title'],
                    ),
                  ),
                  Icon(
                    Icons.add_circle_outline,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
