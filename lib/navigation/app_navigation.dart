import 'package:flutter/material.dart';

/// Navigation globale — écran « Collections » = accueil de l'app.
class AppNavigation {
  static const collectionsRoute = '/categories';

  /// Remonte à l'Accueil en **conservant** la route `/categories` dans la pile.
  ///
  /// Ancien comportement (`pushNamedAndRemoveUntil(..., false)`) détruisait
  /// toute l'historique : Accueil redevenait la seule route, donc le Back
  /// système suivant quittait l'app — y compris après Hub → Ma collection
  /// si l'utilisateur avait tapé l'icône maison (souvent confondue avec Retour).
  static void openCollections(BuildContext context) {
    final nav = Navigator.of(context);
    var landedOnCategories = false;
    nav.popUntil((route) {
      if (route.settings.name == collectionsRoute) {
        landedOnCategories = true;
        return true;
      }
      return route.isFirst;
    });
    if (!landedOnCategories) {
      nav.pushNamedAndRemoveUntil(collectionsRoute, (route) => false);
    }
  }

  static bool isOnCollectionsHome(BuildContext context) {
    final name = ModalRoute.of(context)?.settings.name;
    return name == collectionsRoute;
  }
}
