import 'package:flutter/material.dart';

import '../../services/player_alias_service.dart';
import '../../utils/player_sheet_stats.dart';
import 'player_face.dart';

/// Fiche d'un joueur, ouverte depuis le classement.
class PlayerSheetPage extends StatelessWidget {
  final String name;
  final PlayerSheetStats stats;

  const PlayerSheetPage({super.key, required this.name, required this.stats});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final rate =
        stats.games == 0 ? 0 : (stats.wins * 100 / stats.games).round();

    Widget fact(IconData icon, String title, String? value) => value == null
        ? const SizedBox.shrink()
        : Card(
            child: ListTile(
              leading: Icon(icon, color: scheme.primary),
              title: Text(title),
              subtitle: Text(
                value,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          );

    String times(int n) => '$n fois';

    return Scaffold(
      appBar: AppBar(title: Text('Fiche de $name')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Center(
                child: FutureBuilder(
                  future: loadPlayerPhotos(),
                  builder: (context, snapshot) => PlayerFace(
                    name: name,
                    photo: snapshot.data?.photos[
                        PlayerAliasService.instance.identityFor(name)?.id],
                    color: scheme.primary,
                    size: 96,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                '${stats.wins} victoire${stats.wins > 1 ? 's' : ''} sur '
                '${stats.games} partie${stats.games > 1 ? 's' : ''} · $rate %',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 16),
              fact(
                Icons.favorite_outline,
                'Jeu favori',
                stats.favouriteGame == null
                    ? null
                    : '${stats.favouriteGame} · ${times(stats.favouriteCount)}',
              ),
              fact(
                Icons.star_outline_rounded,
                'Meilleur score',
                stats.best == null
                    ? null
                    : '${stats.best!.score} points · ${stats.best!.game}',
              ),
              fact(
                Icons.sentiment_dissatisfied_outlined,
                'Bête noire',
                stats.nemesis == null
                    ? null
                    : '${stats.nemesis!.name} t’a battu '
                        '${times(stats.nemesis!.count)}',
              ),
              fact(
                Icons.military_tech_outlined,
                'Victime préférée',
                stats.victim == null
                    ? null
                    : '${stats.victim!.name}, battu ${times(stats.victim!.count)}',
              ),
            ],
          ),
        ),
      ),
    );
  }
}
