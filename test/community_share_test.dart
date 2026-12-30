import 'package:collection_app/models/boardgame_score_grid.dart';
import 'package:collection_app/services/community_remote.dart';
import 'package:collection_app/services/community_score_templates_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const conditions = [
    {'text': 'Conquête', 'join': 'or'},
  ];

  test('une feuille 2.0 se partage avec ses conditions à cocher', () {
    final shareable = NamedScorePreset.shareable({
      'parties_v2': {
        'sheets': [
          {
            'name': 'Duel',
            'template': const BoardgameScoreTemplate(
              lines: [ScoreLineSpec('Villes')],
            ).toJson(),
          },
        ],
        'conditions': {'Duel': conditions},
      },
    });
    expect(shareable.single.name, 'Duel');
    final back = NamedScorePreset.fromJson(shareable.single.toJson());
    expect(back!.conditions, conditions);
  });

  test('une feuille faite seulement de cases à cocher survit', () {
    final preset = NamedScorePreset.fromJson({
      'name': 'Duel',
      'template': const BoardgameScoreTemplate().toJson(),
      'conditions': conditions,
    });
    expect(preset?.conditions, conditions);
  });

  test('une publication du serveur garde ses likes et son auteur', () {
    final entry = CommunityScoreTemplate.fromRow({
      'id': '00000000-0000-0000-0000-000000000001',
      'game_key': 'bgg:1',
      'game_title': 'Zenith',
      'author_id': 'u1',
      'author_name': 'Kiki',
      'payload': {
        'name': 'Duel',
        'template': const BoardgameScoreTemplate(
          lines: [ScoreLineSpec('Villes')],
        ).toJson(),
      },
      'community_post_likes': [
        {'user_id': 'u2'},
      ],
      'created_at': '2026-12-30T10:00:00Z',
    })!;
    expect(entry.likes, 1);
    expect(entry.likedByMe('u2'), isTrue);
    expect(entry.localOnly, isFalse);
    expect(CommunityRemote.isShared('1767000000_u1'), isFalse);
  });
}
