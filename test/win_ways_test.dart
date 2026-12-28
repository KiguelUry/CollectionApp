import 'package:collection_app/models/win_ways.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const set = WinWaySet(
    needed: 2,
    ways: [
      WinWay('Anneau'),
      WinWay('Capitale', WinWayKind.required),
      WinWay('Peuples', WinWayKind.counts),
      WinWay('Régions', WinWayKind.counts),
    ],
  );

  test('une façon « seule » suffit', () {
    expect(set.isMet({'Anneau'}), isTrue);
    expect(set.instant({'Anneau'}), isTrue);
  });

  test('il faut les obligatoires et le bon nombre', () {
    expect(set.missing({'Peuples', 'Régions'}), 'Il manque : Capitale');
    expect(set.missing({'Capitale'}), 'Il en manque 1');
    expect(set.isMet({'Capitale', 'Peuples'}), isTrue);
    expect(set.instant({'Capitale', 'Peuples'}), isFalse);
  });

  test('aller-retour JSON', () {
    final back = WinWaySet.decode(set.encode());
    expect(back.needed, 2);
    expect(back.ways[1].kind, WinWayKind.required);
  });
}
