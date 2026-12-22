/// Libellés FR pour les blocs Pokémon (API en anglais).
abstract final class PokemonSeriesLabelsFr {
  static const _map = {
    'Mega Evolution': 'Méga-Évolution',
    'Scarlet & Violet': 'Écarlate et Violet',
    'Sword & Shield': 'Épée et Bouclier',
    'Sun & Moon': 'Soleil et Lune',
    'XY': 'XY',
    'Black & White': 'Noir et Blanc',
    'HeartGold & SoulSilver': 'HeartGold SoulSilver',
    'Platinum': 'Platine',
    'Diamond & Pearl': 'Diamant et Perle',
    'EX': 'EX',
    'e-Card': 'e-Card',
    'Neo': 'Neo',
    'Gym': 'Gym',
    'Base': 'Base',
    'Other': 'Autre',
  };

  static String label(String apiSeries) {
    if (_map.containsKey(apiSeries)) return _map[apiSeries]!;
    for (final e in _map.entries) {
      if (apiSeries.toLowerCase().contains(e.key.toLowerCase())) {
        return e.value;
      }
    }
    return apiSeries;
  }

  /// Ordre d’affichage des blocs (récent → ancien).
  static int sortIndex(String apiSeries) {
    final keys = _map.keys.toList();
    final i = keys.indexWhere(
      (k) => apiSeries.toLowerCase().contains(k.toLowerCase()),
    );
    return i >= 0 ? i : keys.length;
  }
}

/// Tri catalogue Pokémon : blocs principaux du plus récent au plus ancien,
/// puis hors-séries (Pocket, McDonald’s, kits, POP, Autre).
abstract final class PokemonBlockOrder {
  static const mainIds = [
    'me',
    'sv',
    'swsh',
    'sm',
    'xy',
    'bw',
    'col',
    'hgss',
    'pl',
    'dp',
    'ex',
    'ecard',
    'neo',
    'gym',
    'base',
  ];

  static const miscIds = ['tcgp', 'mc', 'tk', 'pop', 'misc'];

  static bool isMisc(String id, String name) {
    if (miscIds.contains(id)) return true;
    final n = name.toLowerCase();
    return n.contains('pocket') ||
        n.contains('mcdonald') ||
        n.contains('kit') ||
        n.contains('pop') ||
        n == 'autre' ||
        n == 'other';
  }

  static int rank(String id, String name) {
    if (isMisc(id, name)) {
      final i = miscIds.indexOf(id);
      return 1000 + (i >= 0 ? i : miscIds.length);
    }
    final i = mainIds.indexOf(id);
    if (i >= 0) return i;
    return 500;
  }
}
