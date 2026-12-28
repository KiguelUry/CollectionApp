import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../services/friend_service.dart';
import '../../services/player_alias_service.dart';
import '../../utils/player_play_counts.dart';
import '../profile_avatar.dart';

/// « Ce nom existe déjà » avec de quoi reconnaître la personne.
/// Renvoie `true` (même personne), `false` (quelqu'un d'autre) ou null.
Future<bool?> showNamesakeDialog(
  BuildContext context, {
  required String name,
  required List<GameSessions> games,
}) async {
  final aliases = PlayerAliasService.instance;
  String key(String n) => aliases.canonical(n).toLowerCase();
  final wanted = key(name);

  final plays = <({String title, DateTime date, bool won})>[];
  final partners = <String, int>{};
  for (final game in games) {
    for (final s in game.sessions) {
      if (!s.players.any((p) => key(p) == wanted)) continue;
      final winners = (s.effectiveWinner ?? '')
          .split('&')
          .map((w) => key(w.trim()));
      plays.add((
        title: game.title,
        date: s.date,
        won: winners.contains(wanted),
      ));
      for (final p in s.players) {
        if (key(p) == wanted) continue;
        final other = aliases.canonical(p);
        partners[other] = (partners[other] ?? 0) + 1;
      }
    }
  }
  plays.sort((a, b) => b.date.compareTo(a.date));
  final usual = (partners.keys.toList()
        ..sort((a, b) => partners[b]!.compareTo(partners[a]!)))
      .take(2)
      .join(' et ');

  final identity = aliases.identityFor(name);
  final friendName =
      identity?.isLinkedToFriend == true ? identity!.friendUsername : null;
  String? avatarUrl;
  if (friendName != null) {
    try {
      for (final row in await FriendService().fetchFriends()) {
        if (row['profile_id'] == identity!.friendProfileId) {
          avatarUrl = row['avatar_url'] as String?;
        }
      }
    } catch (_) {}
  }
  if (!context.mounted) return null;

  final date = DateFormat('d MMM yyyy', 'fr_FR');
  return showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text('« $name » existe déjà'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (friendName != null)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: ProfileAvatar(
                  avatarUrl: avatarUrl,
                  fallbackInitial: friendName,
                  radius: 18,
                ),
                title: Text(friendName),
                subtitle: const Text('Ton ami sur l’app'),
              ),
            Text(
              [
                '${plays.length} partie${plays.length > 1 ? 's' : ''}',
                if (usual.isNotEmpty) 'souvent avec $usual',
              ].join(' · '),
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            for (final play in plays.take(3))
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(
                  '${date.format(play.date)} : ${play.title}'
                  '${play.won ? ' 🏆' : ''}',
                ),
              ),
            const SizedBox(height: 8),
            const Text('Est-ce la même personne ?'),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('Quelqu’un d’autre'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, true),
          child: const Text('C’est la même personne'),
        ),
      ],
    ),
  );
}
