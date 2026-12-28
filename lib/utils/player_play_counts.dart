import '../models/boardgame_play_session.dart';
import '../services/global_play_history_service.dart';

/// Nombre de parties par nom tel qu'écrit, tous jeux confondus.
/// Lecture seule, depuis l'inventaire en cache ; vide si indisponible.
Future<Map<String, int>> loadPlayerPlayCounts() async {
  final out = <String, int>{};
  try {
    for (final item in await GlobalPlayHistoryService().fetchBoardgameItems()) {
      for (final session in parseBoardgamePlays(item.metadata)) {
        for (final raw in session.players) {
          final name = raw.trim();
          if (name.isNotEmpty) out[name] = (out[name] ?? 0) + 1;
        }
      }
    }
  } catch (_) {}
  return out;
}
