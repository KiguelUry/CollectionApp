import 'dart:math' show max, min;
import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/material.dart';

import '../bgg_network_image.dart';

/// Recherche de jeu + filtres « Joueurs » (se déplie vers la droite) et
/// « Jeux » (bande de jaquettes).
class PlayFilterBar extends StatefulWidget {
  final TextEditingController search;
  final List<String> players;
  final List<({String title, String? imageUrl})> games;
  final String? player;
  final String? game;
  final ValueChanged<String?> onPlayer;
  final ValueChanged<String?> onGame;

  const PlayFilterBar({
    super.key,
    required this.search,
    required this.players,
    required this.games,
    required this.player,
    required this.game,
    required this.onPlayer,
    required this.onGame,
  });

  @override
  State<PlayFilterBar> createState() => _PlayFilterBarState();
}

class _PlayFilterBarState extends State<PlayFilterBar> {
  bool _playersOpen = false;
  bool _gamesOpen = false;

  Widget _strip(List<Widget> children) => _ArrowStrip(children: children);

  Widget _playersButton(ColorScheme scheme) {
    final picked = widget.player;
    return FilledButton.tonalIcon(
      key: const ValueKey('filter_players'),
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, 44),
        padding: const EdgeInsets.symmetric(horizontal: 14),
        backgroundColor: picked == null ? null : scheme.primaryContainer,
      ),
      onPressed: () => setState(() => _playersOpen = !_playersOpen),
      icon: Icon(
        _playersOpen
            ? Icons.chevron_left_rounded
            : Icons.people_alt_outlined,
        size: 18,
      ),
      label: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 90),
        child: Text(picked ?? 'Joueurs', overflow: TextOverflow.ellipsis),
      ),
    );
  }

  Widget _searchField() => TextField(
        controller: widget.search,
        textInputAction: TextInputAction.search,
        decoration: InputDecoration(
          hintText: 'Chercher un jeu',
          prefixIcon: const Icon(Icons.search),
          suffixIcon: widget.search.text.isEmpty
              ? null
              : IconButton(
                  icon: const Icon(Icons.clear),
                  onPressed: () {
                    widget.search.clear();
                    FocusScope.of(context).unfocus();
                  },
                ),
          isDense: true,
        ),
        onSubmitted: (_) => FocusScope.of(context).unfocus(),
      );

  Widget _gameTile(({String title, String? imageUrl}) game) {
    final scheme = Theme.of(context).colorScheme;
    final on = widget.game == game.title;
    final url = game.imageUrl;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => widget.onGame(on ? null : game.title),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          width: 86,
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            color: on ? scheme.primaryContainer : null,
            border: Border.all(
              color: on ? scheme.primary : scheme.outlineVariant,
            ),
          ),
          child: Column(
            children: [
              SizedBox(
                width: 56,
                height: 56,
                child: url == null || url.isEmpty
                    ? const Icon(Icons.extension_outlined, size: 32)
                    : ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: BggNetworkImage(url: url, fit: BoxFit.contain),
                      ),
              ),
              const SizedBox(height: 4),
              Text(
                game.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 11),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            _playersButton(scheme),
            const SizedBox(width: 8),
            Expanded(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 220),
                // Les noms partent du bouton « Joueurs », pas du centre.
                layoutBuilder: (current, previous) => Stack(
                  alignment: Alignment.centerLeft,
                  children: [...previous, ?current],
                ),
                transitionBuilder: (child, animation) => SizeTransition(
                  sizeFactor: animation,
                  axis: Axis.horizontal,
                  alignment: Alignment.centerLeft,
                  child: FadeTransition(opacity: animation, child: child),
                ),
                child: _playersOpen
                    ? _strip([
                        for (final name in widget.players)
                          Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: ChoiceChip(
                              label: Text(name),
                              showCheckmark: false,
                              selected: widget.player == name,
                              onSelected: (on) {
                                widget.onPlayer(on ? name : null);
                                setState(() => _playersOpen = false);
                              },
                            ),
                          ),
                      ])
                    : _searchField(),
              ),
            ),
            const SizedBox(width: 4),
            IconButton(
              tooltip: 'Jeux',
              isSelected: _gamesOpen || widget.game != null,
              onPressed: () => setState(() => _gamesOpen = !_gamesOpen),
              icon: const Icon(Icons.grid_view_outlined),
              selectedIcon: const Icon(Icons.grid_view_rounded),
            ),
          ],
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 200),
          alignment: Alignment.topCenter,
          child: !_gamesOpen
              ? const SizedBox(width: double.infinity)
              : Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: _strip([for (final g in widget.games) _gameTile(g)]),
                ),
        ),
      ],
    );
  }
}

/// Bande horizontale : glisser au doigt ou à la souris, et flèches sur grand
/// écran quand tout ne tient pas.
class _ArrowStrip extends StatefulWidget {
  final List<Widget> children;

  const _ArrowStrip({required this.children});

  @override
  State<_ArrowStrip> createState() => _ArrowStripState();
}

class _ArrowStripState extends State<_ArrowStrip> {
  final _controller = ScrollController();
  bool _before = false;
  bool _after = false;

  void _update(ScrollMetrics metrics) {
    final before = metrics.pixels > 1;
    final after = metrics.pixels < metrics.maxScrollExtent - 1;
    if (before == _before && after == _after) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      setState(() {
        _before = before;
        _after = after;
      });
    });
  }

  void _slide(int direction) {
    final position = _controller.position;
    final target = position.pixels + direction * position.viewportDimension * .8;
    _controller.animateTo(
      max(0, min(target, position.maxScrollExtent)),
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOut,
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Widget _arrow(bool on, int direction) => IconButton(
        visualDensity: VisualDensity.compact,
        tooltip: direction < 0 ? 'Précédents' : 'Suivants',
        onPressed: on ? () => _slide(direction) : null,
        icon: Icon(
          direction < 0
              ? Icons.chevron_left_rounded
              : Icons.chevron_right_rounded,
        ),
      );

  @override
  Widget build(BuildContext context) {
    final arrows =
        MediaQuery.sizeOf(context).width >= 600 && (_before || _after);
    return Row(
      children: [
        if (arrows) _arrow(_before, -1),
        Expanded(
          child: NotificationListener<ScrollMetricsNotification>(
            onNotification: (n) {
              _update(n.metrics);
              return false;
            },
            child: NotificationListener<ScrollUpdateNotification>(
              onNotification: (n) {
                _update(n.metrics);
                return false;
              },
              child: ScrollConfiguration(
                behavior: ScrollConfiguration.of(context).copyWith(
                  dragDevices: PointerDeviceKind.values.toSet(),
                ),
                child: SingleChildScrollView(
                  controller: _controller,
                  scrollDirection: Axis.horizontal,
                  child: Row(children: widget.children),
                ),
              ),
            ),
          ),
        ),
        if (arrows) _arrow(_after, 1),
      ],
    );
  }
}
