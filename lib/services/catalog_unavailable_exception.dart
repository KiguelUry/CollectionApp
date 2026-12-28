/// Le catalogue n'a pas pu répondre (quota, panne, réseau).
///
/// À distinguer d'un « aucun résultat » : la même recherche peut aboutir
/// un peu plus tard.
class CatalogUnavailableException implements Exception {
  final String catalog;

  /// Quota atteint ou service surchargé (429 / 503).
  final bool busy;

  /// Accès refusé (401 / 403) : jeton absent ou invalide.
  final bool rejected;

  const CatalogUnavailableException(
    this.catalog, {
    this.busy = false,
    this.rejected = false,
  });

  factory CatalogUnavailableException.fromStatus(String catalog, int status) =>
      CatalogUnavailableException(
        catalog,
        busy: status == 429 || status == 503,
        rejected: status == 401 || status == 403,
      );

  String get message {
    if (busy) return '$catalog est saturé pour le moment.';
    if (rejected) return '$catalog refuse l’accès (token à vérifier).';
    return '$catalog ne répond pas (erreur réseau ou serveur).';
  }

  @override
  String toString() => message;
}
