import '../models/boardgame_play_session.dart';
import '../services/global_play_history_service.dart';

/// Parties jouées sous un nom : combien, et la dernière quand.
typedef PlayerPlayStat = ({int count, DateTime last});

/// Statistiques par nom tel qu'écrit, tous jeux confondus.
/// Lecture seule, depuis l'inventaire en cache ; vide si indisponible.
Future<Map<String, PlayerPlayStat>> loadPlayerPlayStats() async {
  final out = <String, PlayerPlayStat>{};
  try {
    for (final item in await GlobalPlayHistoryService().fetchBoardgameItems()) {
      for (final session in parseBoardgamePlays(item.metadata)) {
        for (final raw in session.players) {
          final name = raw.trim();
          if (name.isEmpty) continue;
          final old = out[name];
          out[name] = (
            count: (old?.count ?? 0) + 1,
            last: old == null || session.date.isAfter(old.last)
                ? session.date
                : old.last,
          );
        }
      }
    }
  } catch (_) {}
  return out;
}

typedef GameSessions = ({String title, List<BoardgamePlaySession> sessions});

/// Parties de tous les jeux, lecture seule ; vide si indisponible.
Future<List<GameSessions>> loadAllGameSessions() async {
  try {
    return [
      for (final item in await GlobalPlayHistoryService().fetchBoardgameItems())
        (title: item.title, sessions: parseBoardgamePlays(item.metadata)),
    ];
  } catch (_) {
    return const [];
  }
}
