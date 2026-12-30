import 'package:collection_app/services/player_alias_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('le compte prime, l’appareil ajoute ce qu’il ignore', () {
    const remote = [
      PlayerIdentity(
        id: '1',
        names: ['Loïc', 'Loïc Dulieu'],
        displayName: 'Loïc Dulieu',
        isMe: true,
      ),
    ];
    const mine = [
      PlayerIdentity(id: '9', names: ['loïc'], displayName: 'Loïc'),
      PlayerIdentity(
        id: '8',
        names: ['Maman'],
        displayName: 'Maman',
        isMe: true,
      ),
    ];
    final merged = PlayerAliasService.mergeIdentities(remote, mine);
    expect(merged.map((g) => g.primary), ['Loïc Dulieu', 'Maman']);
    expect(merged.where((g) => g.isMe).single.id, '1');
  });
}
