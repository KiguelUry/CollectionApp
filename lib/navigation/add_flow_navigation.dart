import 'package:flutter/material.dart';

/// Referme recherche, scan et dialogues d'ajout sans quitter l'écran
/// (Collection ou Wishlist) d'où l'action a été lancée.
void popBackToHostPage(BuildContext context) {
  if (!context.mounted) return;
  final host = ModalRoute.of(context);
  final navigator = Navigator.of(context);
  navigator.popUntil((route) {
    if (host != null) return identical(route, host) || route.isFirst;
    return route is PageRoute || route.isFirst;
  });
}
