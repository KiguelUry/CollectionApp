import 'dart:typed_data';

/// Photo code-barres : indisponible hors navigateur (le picker natif prend le relais).
Future<Uint8List?> pickWebBarcodePhoto() async => null;

/// Décode un code-barres depuis une image. Hors web : non supporté.
Future<String?> decodeBarcodeFromImageBytes(Uint8List bytes) async => null;

/// Affine la caméra web (HD, focus continu, zoom). No-op hors web.
Future<bool?> tuneWebBarcodeCamera({double zoom = 1}) async => null;

Future<({int session, List<String> cameras, String? current})?> startWebCamera(
  Object element, {
  String? deviceId,
}) async => null;

void stopWebCamera(Object? element) {}

String? webCameraResolution() => null;

bool get hasNativeBarcodeDetector => false;

Future<String?> detectBarcodeInLiveVideo() async => null;
