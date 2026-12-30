import 'package:collection_app/services/parties_trial_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('les anciennes données de l’appareil sont reprises', () async {
    SharedPreferences.setMockInitialValues({
      'parties_v2_sheets_i1': '[{"name":"Duel"}]',
      'parties_v2_conditions_i1_Duel': '[{"text":"Conquête"}]',
      'parties_v2_favcolors': '{"kiki":2}',
    });
    final game = await PartiesTrialStore(itemId: 'i1').local();
    expect((game['sheets'] as List).single, {'name': 'Duel'});
    expect((game['conditions'] as Map).keys, ['Duel']);
    expect((await PartiesTrialStore().local())['favcolors'], {'kiki': 2});
  });

  test('première fusion : on réunit, le compte prime', () {
    final merged = PartiesTrialStore.merge(
      {
        'sheets': [
          {'name': 'Duel', 'from': 'compte'},
        ],
        'conditions': {'Duel': 'compte'},
      },
      {
        'sheets': [
          {'name': 'Duel', 'from': 'appareil'},
          {'name': 'Solo'},
        ],
        'conditions': {'Duel': 'appareil', 'Solo': 'appareil'},
      },
    );
    expect(
      [for (final s in merged['sheets'] as List) (s as Map)['name']],
      ['Duel', 'Solo'],
    );
    expect(((merged['sheets'] as List).first as Map)['from'], 'compte');
    expect(merged['conditions'], {'Duel': 'compte', 'Solo': 'appareil'});
  });

  test('hors compte, l’enregistrement reste sur l’appareil', () async {
    SharedPreferences.setMockInitialValues({});
    final store = PartiesTrialStore(itemId: 'i1');
    await store.save({'sheets': []});
    expect(await store.sync(), isNull);
    expect(await store.local(), {'sheets': []});
  });
}
