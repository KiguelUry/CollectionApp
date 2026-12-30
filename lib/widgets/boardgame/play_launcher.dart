import 'package:flutter/material.dart';

import '../../models/boardgame_play_session.dart';
import '../../models/boardgame_score_grid.dart';
import '../../models/collection_item.dart';
import '../../services/parties_v2_test_store.dart';
import '../boardgame_play_history_panel.dart' show BoardgamePlaySessionPage;
import 'play_v2_test_page.dart';

typedef SavePlay = Future<void> Function(BoardgamePlaySession session);

/// Ouvre la page de partie ; l'appelant garde sa façon d'enregistrer.
///
/// [onSave] enregistre la partie ouverte (ou modifiée), [onNew] les revanches
/// qui suivent. [reload] relit le jeu avant une revanche.
Future<void> openPlay(
  BuildContext context, {
  required CollectionItem item,
  required SavePlay onSave,
  SavePlay? onNew,
  BoardgamePlaySession? initial,
  BoardgamePlaySession? rematch,
  NamedScorePreset? startPreset,
  Future<CollectionItem> Function()? reload,
}) async {
  if (ClassicPlaysStore.enabled.value) {
    final session = await Navigator.push<BoardgamePlaySession>(
      context,
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => BoardgamePlaySessionPage(
          item: item,
          initial: initial,
          template: rematch,
          startPreset: startPreset,
        ),
      ),
    );
    if (session != null) await onSave(session);
    return;
  }

  var game = item;
  var edit = initial;
  var save = onSave;
  var seed =
      rematch ??
      (startPreset == null
          ? null
          : BoardgamePlaySession(
              date: DateTime.now(),
              players: const [],
              confrontationType: startPreset.confrontation,
              winCondition: BoardgameWinCondition.customTemplate,
              trackScores: true,
              scoreTemplate: startPreset.template,
              presetName: startPreset.name,
            ));
  while (true) {
    // La page renvoie la partie finie seulement pour demander une revanche.
    final again = await Navigator.push<BoardgamePlaySession>(
      context,
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => PlayV2TestPage(
          item: game,
          initial: edit,
          rematch: seed,
          onSave: save,
        ),
      ),
    );
    if (again == null) return;
    seed = again;
    edit = null;
    save = onNew ?? onSave;
    if (reload != null) game = await reload();
    if (!context.mounted) return;
  }
}
