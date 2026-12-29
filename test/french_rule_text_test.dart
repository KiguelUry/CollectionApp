import 'package:collection_app/models/boardgame_score_grid.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('les motifs calculés se lisent en français', () {
    expect(
      frenchRuleText('>= 4 catégories (valeur >= 1)'),
      'au moins 4 catégories avec au moins 1 point',
    );
    expect(
      frenchRuleText('Score total >= 5 OU Mars >= 3'),
      'Score total : au moins 5 OU Mars : au moins 3',
    );
    expect(
      frenchRuleText('12 pts (seuil >= 10)'),
      '12 pts (seuil : au moins 10)',
    );
    expect(frenchRuleText('Conquête'), 'Conquête');
  });
}
