import 'dart:convert';

import '../models/boardgame_play_session.dart';

/// Modification d'une partie : un champ que l'écran n'a pas changé garde sa
/// valeur d'origine, même si l'écran ne sait pas l'afficher.
///
/// [baseline] est ce que l'écran produisait juste après chargement, [now] ce
/// qu'il produit à l'enregistrement.
BoardgamePlaySession mergePlayEdit({
  required BoardgamePlaySession original,
  required BoardgamePlaySession baseline,
  required BoardgamePlaySession now,
}) {
  final before = original.toJson();
  final loaded = baseline.toJson();
  final edited = now.toJson();
  final merged = <String, dynamic>{};
  for (final key in {...before.keys, ...loaded.keys, ...edited.keys}) {
    final source = jsonEncode(edited[key]) == jsonEncode(loaded[key])
        ? before
        : edited;
    if (source.containsKey(key)) merged[key] = source[key];
  }
  return BoardgamePlaySession.fromJson(merged);
}
