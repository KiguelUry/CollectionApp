import 'package:flutter/material.dart';

import '../../models/boardgame_play_session.dart';
import '../../services/player_alias_service.dart';
import '../play_versus_scene.dart';

/// Écran de fin. Renvoie `true` pour une revanche.
class PlayV2EndPage extends StatelessWidget {
  final String gameTitle;
  final BoardgamePlaySession session;

  /// Parties déjà enregistrées de ce jeu (records et face-à-face).
  final List<BoardgamePlaySession> previous;
  final List<VersusFighter> fighters;
  final Set<String> winners;

  const PlayV2EndPage({
    super.key,
    required this.gameTitle,
    required this.session,
    required this.previous,
    required this.fighters,
    required this.winners,
  });

  String _canonical(String name) =>
      PlayerAliasService.instance.canonical(name).toLowerCase();

  Map<String, int> get _totals {
    final grid = session.scoreGrid;
    if (!session.trackScores || grid == null || !grid.hasScores) return const {};
    return grid.hasTeams && session.useTeams
        ? grid.teamTotals()
        : grid.toLegacyScores();
  }

  /// « Nouveau record » si un total dépasse tout ce qui est enregistré.
  String? get _record {
    final totals = _totals;
    if (totals.isEmpty) return null;
    var best = 0;
    var seen = false;
    for (final s in previous) {
      for (final v in (s.scores ?? const <String, int>{}).values) {
        seen = true;
        if (v > best) best = v;
      }
    }
    if (!seen) return null;
    for (final e in totals.entries) {
      if (e.value > best) return 'Nouveau record sur ce jeu : ${e.key}, ${e.value}';
    }
    return null;
  }

  /// « Kiki 5 – 3 ghi » pour un duel, cette partie comprise.
  String? get _headToHead {
    if (fighters.length != 2 || session.useTeams) return null;
    final a = fighters[0].name, b = fighters[1].name;
    var winsA = 0, winsB = 0;
    void count(String? winner, List<String> players) {
      final here = players.map(_canonical).toSet();
      if (!here.contains(_canonical(a)) || !here.contains(_canonical(b))) return;
      final w = winner == null ? '' : _canonical(winner);
      if (w == _canonical(a)) winsA++;
      if (w == _canonical(b)) winsB++;
    }

    for (final s in previous) {
      count(s.effectiveWinner, s.players);
    }
    count(session.winner, session.players);
    if (winsA + winsB == 0) return null;
    return '$a  $winsA – $winsB  $b';
  }

  @override
  Widget build(BuildContext context) {
    final champions = [
      for (final f in fighters)
        if (winners.contains(f.name.toLowerCase())) f,
    ];
    final coop = session.isCooperative;
    final title = coop
        ? (session.coopVictory == false ? 'Défaite…' : 'Victoire d’équipe !')
        : champions.isEmpty
            ? 'Égalité'
            : '${champions.map((f) => f.name).join(' & ')} gagne !';
    final color = champions.isEmpty ? Colors.indigo : champions.first.color;
    final totals = _totals.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final record = _record;
    final duel = _headToHead;

    Widget fact(IconData icon, String text) => Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, color: Colors.amber, size: 20),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  text,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
        );

    return Scaffold(
      body: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [color.withValues(alpha: 0.45), Colors.transparent],
          ),
        ),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 460),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TweenAnimationBuilder<double>(
                      tween: Tween(begin: 0.4, end: 1),
                      duration: const Duration(milliseconds: 600),
                      curve: Curves.elasticOut,
                      builder: (_, t, child) =>
                          Transform.scale(scale: t, child: child),
                      child: const Icon(
                        Icons.emoji_events_rounded,
                        size: 120,
                        color: Color(0xFFFFC928),
                      ),
                    ),
                    Text(
                      title,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 32,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    Text(
                      [gameTitle, ?session.winReason].join(' · '),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 20),
                    for (final (i, e) in totals.indexed)
                      Card(
                        child: ListTile(
                          leading: Text(
                            '${i + 1}',
                            style: const TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                          title: Text(e.key),
                          trailing: Text(
                            '${e.value}',
                            style: const TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ),
                      ),
                    if (record != null) fact(Icons.star_rounded, record),
                    if (duel != null) fact(Icons.sports_kabaddi_rounded, duel),
                    const SizedBox(height: 28),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(52),
                      ),
                      onPressed: () => Navigator.pop(context, true),
                      icon: const Icon(Icons.replay_rounded),
                      label: const Text('Revanche'),
                    ),
                    const SizedBox(height: 8),
                    TextButton(
                      onPressed: () => Navigator.pop(context, false),
                      child: const Text('Fermer'),
                    ),
                    const Text(
                      'Essai : rien n’a été enregistré.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 12),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
