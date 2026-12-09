import 'package:flutter/material.dart';

/// Nom affiché de l'application (écran d'accueil, splash, titre système).
const String kAppDisplayName = 'Paloma';

/// URL publique (GitHub Pages / partage).
const String kAppPublicUrl = 'https://kiguelury.github.io/CollectionApp/';

/// User-Agent HTTP pour les APIs externes (Nominatim, MusicBrainz, catalogues…).
const String kAppHttpUserAgent =
    'Paloma/1.1 (+https://github.com/KiguelUry/CollectionApp)';

/// Identifiant package côté cartes / tuiles (pas l'applicationId Android).
const String kAppPackageName = 'com.paloma.app';

/// Couleurs de marque pour le splash et les surfaces de chargement.
abstract final class PalomaBrand {
  static const Color ink = Color(0xFF1A1C1F);
  static const Color violet = Color(0xFF455A64);
  static const Color dusk = Color(0xFF263238);
  static const Color blush = Color(0xFFFF8A80);
  static const Color cream = Color(0xFFFFF6F0);
}
