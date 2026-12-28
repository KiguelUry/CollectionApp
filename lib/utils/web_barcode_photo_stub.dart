import 'dart:typed_data';

/// Photo code-barres : indisponible hors navigateur (le picker natif prend le relais).
Future<Uint8List?> pickWebBarcodePhoto() async => null;

/// Décode un code-barres depuis une image. Hors web : non supporté.
Future<String?> decodeBarcodeFromImageBytes(Uint8List bytes) async => null;

/// Affine la caméra web (résolution + focus continu). No-op hors web.
Future<void> applyWebBarcodeCameraHints() async {}

bool get hasNativeBarcodeDetector => false;

Future<String?> detectBarcodeInLiveVideo() async => null;
