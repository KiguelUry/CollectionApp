import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models/boardgame_play_session.dart';
import '../models/boardgame_score_grid.dart';
import '../models/collection_item.dart';
import '../services/global_play_history_service.dart';
import '../services/player_alias_service.dart';
import '../widgets/bgg_network_image.dart';
import '../widgets/boardgame/play_v2_test_page.dart';
import '../widgets/player_alias_linker_sheet.dart';

/// Une partie affichée dans le menu 2.0 ([item] null : jeu non possédé).
class PartyV2Entry {
  final CollectionItem? item;
  final String title;
  final String? imageUrl;
  final BoardgamePlaySession session;

  const PartyV2Entry({
    this.item,
    required this.title,
    this.imageUrl,
    required this.session,
  });
}

typedef PartiesV2Data = ({
  List<CollectionItem> games,
  List<PartyV2Entry> plays,
});

/// Lecture seule des parties existantes : rien n'est copié ni modifié.
Future<PartiesV2Data> loadPartiesV2() async {
  await PlayerAliasService.instance.ensureLoaded();
  final history = GlobalPlayHistoryService();
  final games = await history.fetchBoardgameItems();
  final plays = <PartyV2Entry>[
    for (final game in games)
      for (final session in parseBoardgamePlays(game.metadata))
        PartyV2Entry(
          item: game,
          title: game.title,
          imageUrl: game.imageUrl,
          session: session,
        ),
    for (final orphan in await history.loadOrphans())
      PartyV2Entry(
        title: orphan.title,
        imageUrl: orphan.imageUrl,
        session: orphan.session,
      ),
  ]..sort(
      (a, b) => compareBoardgamePlaySessions(a.session, 0, b.session, 0),
    );
  return (games: games, plays: plays);
}

/// Aperçu du menu « Parties 2.0 » : journal, classement et jeux.
class PartiesV2Screen extends StatefulWidget {
  /// Injectable pour les tests.
  final Future<PartiesV2Data> Function() load;

  const PartiesV2Screen({super.key, this.load = loadPartiesV2});

  @override
  State<PartiesV2Screen> createState() => _PartiesV2ScreenState();
}

class _PartiesV2ScreenState extends State<PartiesV2Screen> {
  late Future<PartiesV2Data> _data = widget.load();
  String _query = '';
  String? _player;

  String _name(String raw) => PlayerAliasService.instance.canonical(raw);

  List<String> _players(PartyV2Entry e) =>
      {for (final p in e.session.players) _name(p)}.toList();

  /// Camps d'une partie : un joueur seul, ou une équipe et ses membres.
  List<({String label, List<String> members, int? score})> _sides(
    PartyV2Entry e,
  ) {
    final s = e.session;
    final grid = s.scoreGrid;
    if (s.useTeams && grid != null && grid.hasTeams) {
      final members = <String, List<String>>{};
      for (var i = 0; i < grid.players.length; i++) {
        final team = i < grid.teams.length ? grid.teams[i]?.trim() ?? '' : '';
        final name = grid.players[i].trim();
        if (team.isEmpty || name.isEmpty) continue;
        members.putIfAbsent(team, () => []).add(_name(name));
      }
      // Score commun : un seul total par équipe, pas un par joueur.
      final totals =
          s.trackScores && grid.hasScores ? grid.teamTotals() : const {};
      return [
        for (final team in members.entries)
          (label: team.key, members: team.value, score: totals[team.key]),
      ];
    }
    final scores = <String, int>{
      for (final entry in (s.scores ?? const <String, int>{}).entries)
        _name(entry.key): entry.value,
    };
    return [
      for (final p in _players(e))
        (label: p, members: [p], score: scores[p]),
    ];
  }

  /// Camps gagnants (noms de joueurs, ou d'équipes).
  Set<String> _winningSides(PartyV2Entry e) {
    if (e.session.isCooperative) {
      return e.session.coopVictory == true
          ? {for (final side in _sides(e)) side.label}
          : const {};
    }
    final w = e.session.effectiveWinner?.trim() ?? '';
    final sides = _sides(e);
    if (sides.any((side) => side.label == w)) return {w};
    return {
      for (final part in w.split('&'))
        if (part.trim().isNotEmpty) _name(part.trim()),
    };
  }

  /// Personnes gagnantes, équipes dépliées.
  Set<String> _winners(PartyV2Entry e) {
    final winning = _winningSides(e);
    return {
      for (final side in _sides(e))
        if (winning.contains(side.label)) ...side.members,
    };
  }

  Widget _avatar(String name, {double radius = 16, bool first = false}) {
    final scheme = Theme.of(context).colorScheme;
    return CircleAvatar(
      radius: radius,
      backgroundColor:
          first ? scheme.primaryContainer : scheme.surfaceContainerHighest,
      foregroundColor:
          first ? scheme.onPrimaryContainer : scheme.onSurfaceVariant,
      child: Text(
        name.isEmpty ? '?' : name.substring(0, 1).toUpperCase(),
        style: TextStyle(fontSize: radius * 0.8, fontWeight: FontWeight.w800),
      ),
    );
  }

  /// Boîte entière, jamais rognée.
  Widget _cover(String? url, double size) => SizedBox(
        width: size,
        height: size,
        child: url == null || url.isEmpty
            ? const Icon(Icons.casino_outlined)
            : ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: BggNetworkImage(url: url, fit: BoxFit.contain),
              ),
      );

  Future<void> _open(PartyV2Entry e) async {
    final item = e.item;
    if (item == null) {
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(e.title),
          content: Text(e.session.summaryLine()),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Fermer'),
            ),
          ],
        ),
      );
      return;
    }
    await Navigator.push(
      context,
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => PlayV2TestPage(item: item, initial: e.session),
      ),
    );
  }

  Future<void> _newPlay(List<CollectionItem> games) async {
    var query = '';
    final game = await showModalBottomSheet<CollectionItem>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => Padding(
          padding: EdgeInsets.only(
            left: 16,
            right: 16,
            bottom: MediaQuery.viewInsetsOf(ctx).bottom,
          ),
          child: SizedBox(
            height: MediaQuery.sizeOf(ctx).height * 0.75,
            child: Column(
              children: [
                TextField(
                  decoration: const InputDecoration(
                    hintText: 'À quoi on joue ?',
                    prefixIcon: Icon(Icons.search_rounded),
                  ),
                  onChanged: (v) => setSheet(() => query = v.toLowerCase()),
                ),
                const SizedBox(height: 8),
                Expanded(
                  child: ListView(
                    children: [
                      for (final g in games)
                        if (g.title.toLowerCase().contains(query))
                          ListTile(
                            leading: _cover(g.imageUrl, 44),
                            title: Text(g.title),
                            onTap: () => Navigator.pop(ctx, g),
                          ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (game == null || !mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => PlayV2TestPage(item: game),
      ),
    );
  }

  Future<void> _openIdentities(List<PartyV2Entry> all) async {
    var changed = false;
    await showPlayerAliasLinkerSheet(
      context,
      knownNames: {
        for (final e in all) ...e.session.players.map((p) => p.trim()),
      }.where((n) => n.isNotEmpty).toList()
        ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase())),
      onMutated: () => changed = true,
    );
    if (changed && mounted) setState(() => _data = widget.load());
  }

  Widget _stat(String value, String label) => Expanded(
        child: Column(
          children: [
            Text(
              value,
              style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w900),
            ),
            Text(label, style: const TextStyle(fontSize: 12)),
          ],
        ),
      );

  /// Liste centrée, sur plusieurs colonnes quand la place le permet.
  Widget _page(List<Widget> Function(double cardWidth) children) =>
      LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth.clamp(0, 1100).toDouble() - 24;
          final columns = width >= 900 ? 3 : (width >= 600 ? 2 : 1);
          final card = (width - 10 * (columns - 1)) / columns;
          return ListView(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 96),
            children: [
              for (final child in children(card))
                Center(child: SizedBox(width: width, child: child)),
            ],
          );
        },
      );

  Widget _playCard(PartyV2Entry e) {
    final scheme = Theme.of(context).colorScheme;
    final s = e.session;
    final winning = _winningSides(e);
    final lowest = s.winCondition == BoardgameWinCondition.lowest;
    final sides = _sides(e)
      ..sort((a, b) {
        final wa = winning.contains(a.label), wb = winning.contains(b.label);
        if (wa != wb) return wa ? -1 : 1;
        final x = a.score ?? 0, y = b.score ?? 0;
        return lowest ? x.compareTo(y) : y.compareTo(x);
      });
    const limit = 5;

    Widget line(({String label, List<String> members, int? score}) side) {
      final won = winning.contains(side.label);
      final team = side.members.length > 1 || side.label != side.members.first;
      final style = TextStyle(
        fontSize: 13,
        fontWeight: won ? FontWeight.w800 : FontWeight.w400,
        color: won ? scheme.onSurface : scheme.onSurfaceVariant,
      );
      return Padding(
        padding: const EdgeInsets.only(top: 3),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 20,
              child: won
                  ? const Icon(
                      Icons.emoji_events_rounded,
                      size: 15,
                      color: Color(0xFFFFC928),
                    )
                  : null,
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    side.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: style,
                  ),
                  if (team)
                    Text(
                      side.members.join(', '),
                      style: TextStyle(
                        fontSize: 11,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                ],
              ),
            ),
            if (side.score != null) Text('${side.score}', style: style),
          ],
        ),
      );
    }

    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _open(e),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _cover(e.imageUrl, 64),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            e.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          DateFormat('d MMM', 'fr_FR').format(s.date),
                          style: TextStyle(
                            fontSize: 12,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                    if (s.isCooperative)
                      Text(
                        s.coopVictory == false
                            ? 'Coopératif · défaite'
                            : 'Coopératif · victoire',
                        style: TextStyle(fontSize: 12, color: scheme.primary),
                      ),
                    for (final side in sides.take(limit)) line(side),
                    if (sides.length > limit)
                      Padding(
                        padding: const EdgeInsets.only(left: 20, top: 3),
                        child: Text(
                          '+ ${sides.length - limit} autres',
                          style: TextStyle(
                            fontSize: 12,
                            color: scheme.onSurfaceVariant,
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

  Widget _journal(List<PartyV2Entry> all) {
    final query = _query.toLowerCase();
    final plays = [
      for (final e in all)
        if ((query.isEmpty || e.title.toLowerCase().contains(query)) &&
            (_player == null || _players(e).contains(_player)))
          e,
    ];
    final people = <String, int>{};
    for (final e in all) {
      for (final p in _players(e)) {
        people[p] = (people[p] ?? 0) + 1;
      }
    }
    final ordered = people.keys.toList()
      ..sort((a, b) => people[b]!.compareTo(people[a]!));
    final months = <String, List<PartyV2Entry>>{};
    for (final e in plays) {
      months
          .putIfAbsent(
            DateFormat('MMMM yyyy', 'fr_FR').format(e.session.date),
            () => [],
          )
          .add(e);
    }
    return _page(
      (card) => [
        Card(
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 14),
            child: Row(
              children: [
                _stat('${plays.length}', 'parties'),
                _stat('${plays.map((e) => e.title).toSet().length}', 'jeux'),
                _stat(
                  '${plays.expand(_players).toSet().length}',
                  'joueurs',
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        TextField(
          decoration: const InputDecoration(
            hintText: 'Chercher un jeu',
            prefixIcon: Icon(Icons.search_rounded),
            isDense: true,
          ),
          onChanged: (v) => setState(() => _query = v),
        ),
        SizedBox(
          height: 52,
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: [
              for (final p in ordered)
                Padding(
                  padding: const EdgeInsets.only(right: 8, top: 8),
                  child: FilterChip(
                    label: Text(p),
                    selected: _player == p,
                    onSelected: (on) =>
                        setState(() => _player = on ? p : null),
                  ),
                ),
            ],
          ),
        ),
        for (final month in months.entries) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
            child: Text(
              '${month.key} · ${month.value.length}',
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
          ),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final e in month.value)
                SizedBox(width: card, child: _playCard(e)),
            ],
          ),
        ],
        if (plays.isEmpty)
          const Padding(
            padding: EdgeInsets.all(32),
            child: Text('Aucune partie.', textAlign: TextAlign.center),
          ),
      ],
    );
  }

  Widget _ranking(List<PartyV2Entry> all) {
    final played = <String, int>{};
    final won = <String, int>{};
    // Les coopératives ne départagent personne.
    for (final e in all.where((e) => !e.session.isCooperative)) {
      final winners = _winners(e);
      for (final p in _players(e)) {
        played[p] = (played[p] ?? 0) + 1;
        if (winners.contains(p)) won[p] = (won[p] ?? 0) + 1;
      }
    }
    final ranked = played.keys.toList()
      ..sort((a, b) {
        final byWins = (won[b] ?? 0).compareTo(won[a] ?? 0);
        return byWins != 0 ? byWins : played[b]!.compareTo(played[a]!);
      });

    Widget step(int place, double height) {
      if (ranked.length <= place) return const Expanded(child: SizedBox());
      final name = ranked[place];
      return Expanded(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _avatar(name, radius: place == 0 ? 34 : 26, first: place == 0),
            Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 4),
            Container(
              height: height,
              margin: const EdgeInsets.symmetric(horizontal: 4),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: place == 0
                    ? Theme.of(context).colorScheme.primaryContainer
                    : Theme.of(context).colorScheme.surfaceContainerHighest,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(14),
                ),
              ),
              child: Text(
                '${won[name] ?? 0}',
                style: const TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
          ],
        ),
      );
    }

    return _page(
      (card) => [
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [step(1, 72), step(0, 104), step(2, 52)],
        ),
        const SizedBox(height: 12),
        for (final (i, name) in ranked.indexed)
          Card(
            child: ListTile(
              leading: _avatar(name),
              title: Text('${i + 1}. $name'),
              subtitle: LinearProgressIndicator(
                value: (won[name] ?? 0) / played[name]!,
              ),
              trailing: Text(
                '${won[name] ?? 0} / ${played[name]}',
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _games(List<PartyV2Entry> all) {
    final byGame = <String, List<PartyV2Entry>>{};
    for (final e in all) {
      byGame.putIfAbsent(e.title, () => []).add(e);
    }
    final titles = byGame.keys.toList()
      ..sort((a, b) => byGame[b]!.length.compareTo(byGame[a]!.length));
    return _page(
      (card) => [
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            for (final title in titles)
              SizedBox(
                width: card,
                child: Builder(
                  builder: (context) {
                    final plays = byGame[title]!;
                    final wins = <String, int>{};
                    for (final e in plays) {
                      if (e.session.isCooperative) continue;
                      for (final w in _winners(e)) {
                        wins[w] = (wins[w] ?? 0) + 1;
                      }
                    }
                    final best = wins.keys.toList()
                      ..sort((a, b) => wins[b]!.compareTo(wins[a]!));
                    return Card(
                      margin: EdgeInsets.zero,
                      child: ListTile(
                        leading: _cover(plays.first.imageUrl, 52),
                        title: Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text(
                          [
                            '${plays.length} partie${plays.length > 1 ? 's' : ''}',
                            if (best.isNotEmpty) '👑 ${best.first}',
                          ].join(' · '),
                        ),
                      ),
                    );
                  },
                ),
              ),
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      child: FutureBuilder<PartiesV2Data>(
        future: _data,
        builder: (context, snapshot) {
          final data = snapshot.data;
          return Scaffold(
            appBar: AppBar(
              title: const Text('Parties 2.0 · essai'),
              actions: [
                if (data != null)
                  IconButton(
                    tooltip: 'Identités joueurs',
                    icon: const Icon(Icons.people_alt_outlined),
                    onPressed: () => _openIdentities(data.plays),
                  ),
              ],
              bottom: const TabBar(
                tabs: [
                  Tab(text: 'Journal'),
                  Tab(text: 'Classement'),
                  Tab(text: 'Jeux'),
                ],
              ),
            ),
            floatingActionButton: data == null
                ? null
                : FloatingActionButton.extended(
                    onPressed: () => _newPlay(data.games),
                    icon: const Icon(Icons.add_rounded),
                    label: const Text('Partie (essai)'),
                  ),
            body: snapshot.hasError
                ? Center(
                    child: FilledButton(
                      onPressed: () => setState(() => _data = widget.load()),
                      child: const Text('Chargement impossible · Réessayer'),
                    ),
                  )
                : data == null
                    ? const Center(child: CircularProgressIndicator())
                    : TabBarView(
                        children: [
                          _journal(data.plays),
                          _ranking(data.plays),
                          _games(data.plays),
                        ],
                      ),
          );
        },
      ),
    );
  }
}
