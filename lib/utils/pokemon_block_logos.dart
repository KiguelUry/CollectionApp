import '../models/tcg_set_info.dart';
import 'tcg_set_image_url.dart';

/// Choix du logo qui représente un bloc Pokémon (TCGdex).
///
/// L'ordre alphabétique des identifiants ne dit rien du set principal
/// (`cel25` < `swsh1`, `det1` < `sm1`, `dc1` < `xy1`), d'où la table ci-dessous.
class PokemonBlockLogos {
  PokemonBlockLogos._();

  /// Set principal représentatif de chaque bloc.
  static const canonicalSetIds = <String, String>{
    'me': 'me01',
    'sv': 'sv01',
    'swsh': 'swsh1',
    'sm': 'sm1',
    'xy': 'xy1',
    'bw': 'bw1',
    'col': 'col1',
    'hgss': 'hgss1',
    'pl': 'pl1',
    'dp': 'dp1',
    'ex': 'ex1',
    'ecard': 'ecard1',
    'neo': 'neo1',
    'gym': 'gym1',
    'base': 'base1',
  };

  /// Blocs sans logo officiel : tuile stylisée, jamais le logo d'un autre set.
  static const blocksWithoutLogo = <String>{'pop', 'tk', 'mc', 'misc', 'tcgp'};

  static final _sideSetPrefix = RegExp(
    r'^(cel|det|dc|dv|fut|mcd|tk|pop|sma|xya|sve|mee|jumbo|30th)',
    caseSensitive: false,
  );

  /// Mini-set, promo ou hors-série : ne représente jamais un bloc.
  static bool isSideSet(String setId) {
    final id = setId.trim().toLowerCase();
    if (id.isEmpty) return true;
    // Promos : `swshp`, `basep`, `np`, `wp`, `P-A`…
    if (id.endsWith('p') || id.startsWith('p-')) return true;
    return _sideSetPrefix.hasMatch(id);
  }

  /// Set principal de repli quand le canonique n'a pas de logo.
  static String? fallbackSetId(String seriesId, List<TcgSetInfo> sets) {
    final canonical = canonicalSetIds[seriesId];
    // Base : le repli serait Jungle, qui n'identifie pas le bloc.
    if (seriesId == 'base' || blocksWithoutLogo.contains(seriesId)) return null;

    final numbered = RegExp('^${RegExp.escape(seriesId)}0*([0-9]+)\$');
    int rank(String id) =>
        int.tryParse(numbered.firstMatch(id)?.group(1) ?? '') ?? 9999;

    final mains = [
      for (final s in sets)
        if (!isSideSet(s.id) && s.id != canonical) s.id,
    ]..sort((a, b) {
        final byRank = rank(a).compareTo(rank(b));
        return byRank != 0 ? byRank : a.compareTo(b);
      });
    return mains.isEmpty ? null : mains.first;
  }

  /// URLs à essayer dans l'ordre ; liste vide = tuile stylisée.
  static List<String> candidates({
    required String seriesId,
    required List<TcgSetInfo> sets,
    String? blockImageUrl,
  }) {
    if (blocksWithoutLogo.contains(seriesId)) return const [];

    final out = <String>[];
    void add(String? raw) {
      final n = normalizeTcgSetLogoUrl(raw);
      if (n != null && n.isNotEmpty && !out.contains(n)) out.add(n);
    }

    void addSet(String setId) {
      for (final s in sets) {
        if (s.id == setId) add(s.imageUrl);
      }
      // Repli hors TCGdex seulement si l'id ressemble à un set numéroté.
      if (RegExp(r'^[a-z]+[0-9]+$', caseSensitive: false).hasMatch(setId)) {
        add('https://images.pokemontcg.io/$setId/logo.png');
      }
    }

    final canonical = canonicalSetIds[seriesId];
    final fallback = fallbackSetId(seriesId, sets);

    // Le logo fourni par le bloc n'est gardé que s'il désigne le bon set.
    final imageSet = tcgdexLogoSetId(blockImageUrl);
    if (imageSet == null || imageSet == (canonical ?? fallback)) {
      add(blockImageUrl);
    }
    if (canonical != null) addSet(canonical);
    if (fallback != null) addSet(fallback);
    return out;
  }

  /// Logo retenu à la construction du bloc (`null` = pas de logo).
  static String? primaryUrl({
    required String seriesId,
    required List<TcgSetInfo> sets,
    required String lang,
    String? apiSeriesLogo,
  }) {
    if (blocksWithoutLogo.contains(seriesId)) return null;
    return pokemonBlockLogoUrl(
      seriesId: seriesId,
      lang: lang,
      apiLogo: apiSeriesLogo,
      canonicalSetId:
          canonicalSetIds[seriesId] ?? fallbackSetId(seriesId, sets),
    );
  }
}
