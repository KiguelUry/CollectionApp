import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

@JS('BarcodeDetector')
extension type _BarcodeDetector._(JSObject _) implements JSObject {
  external factory _BarcodeDetector([JSObject options]);
  external JSPromise<JSArray<JSObject>> detect(JSAny image);
}

@JS('ZXing.BrowserMultiFormatReader')
extension type _ZxingBrowserMultiFormatReader._(JSObject _) implements JSObject {
  external factory _ZxingBrowserMultiFormatReader();
  external JSPromise<_ZxingResult?> decodeFromImageUrl(String url);
}

extension type _ZxingResult._(JSObject _) implements JSObject {
  external String getText();
}

/// Ouvre caméra / galerie Android (`capture=environment`) et renvoie les octets.
Future<Uint8List?> pickWebBarcodePhoto() async {
  final input = web.HTMLInputElement()
    ..type = 'file'
    ..accept = 'image/*'
    ..multiple = false;
  input.setAttribute('capture', 'environment');
  input.style.display = 'none';
  web.document.body?.append(input);

  final completer = Completer<web.File?>();
  void finish(web.File? file) {
    if (!completer.isCompleted) completer.complete(file);
  }

  late final web.EventListener onChange;
  late final web.EventListener onFocus;
  onChange = ((web.Event _) {
    final files = input.files;
    finish(files != null && files.length > 0 ? files.item(0) : null);
  }).toJS;
  final onCancel = ((web.Event _) => finish(null)).toJS;
  onFocus = ((web.Event _) {
    // Android rend parfois la photo bien après le retour du focus.
    Future<void>.delayed(const Duration(seconds: 6), () {
      final files = input.files;
      if (files == null || files.length == 0) finish(null);
    });
  }).toJS;

  input.addEventListener('change', onChange);
  input.addEventListener('cancel', onCancel);
  web.window.addEventListener('focus', onFocus);
  input.click();

  final file = await completer.future;
  input.removeEventListener('change', onChange);
  input.removeEventListener('cancel', onCancel);
  web.window.removeEventListener('focus', onFocus);
  input.remove();
  if (file == null) return null;

  final reader = web.FileReader();
  final loaded = Completer<Uint8List?>();
  reader.addEventListener(
    'load',
    ((web.Event _) {
      final result = reader.result;
      if (result == null || loaded.isCompleted) {
        if (!loaded.isCompleted) loaded.complete(null);
        return;
      }
      loaded.complete((result as JSArrayBuffer).toDart.asUint8List());
    }).toJS,
  );
  reader.addEventListener(
    'error',
    ((web.Event _) {
      if (!loaded.isCompleted) loaded.complete(null);
    }).toJS,
  );
  reader.readAsArrayBuffer(file);
  return loaded.future;
}

/// Décode via BarcodeDetector (Chrome Android), sinon ZXing.
Future<String?> decodeBarcodeFromImageBytes(Uint8List bytes) async {
  final blob = web.Blob(
    <JSUint8Array>[bytes.toJS].toJS,
    web.BlobPropertyBag(type: 'image/jpeg'),
  );
  final url = web.URL.createObjectURL(blob);
  try {
    final image = web.HTMLImageElement()..src = url;
    try {
      await image.decode().toDart;
    } catch (_) {
      await _waitForImage(image);
    }

    // Une photo de 12 Mpx est lente à analyser : version réduite d'abord.
    final small = _downscale(image, 1600);
    if (small != null) {
      final quick = await _detectWithBarcodeDetector(small);
      if (quick != null) return quick;
    }
    final native = await _detectWithBarcodeDetector(image);
    if (native != null) return native;
    return await _detectWithZxing(
      small?.toDataUrl('image/jpeg', 0.92) ?? url,
    );
  } catch (_) {
    return null;
  } finally {
    web.URL.revokeObjectURL(url);
  }
}

Future<void> _waitForImage(web.HTMLImageElement image) {
  if (image.complete && image.naturalWidth > 0) return Future.value();
  final done = Completer<void>();
  image.addEventListener(
    'load',
    ((web.Event _) {
      if (!done.isCompleted) done.complete();
    }).toJS,
  );
  image.addEventListener(
    'error',
    ((web.Event _) {
      if (!done.isCompleted) done.completeError(StateError('image'));
    }).toJS,
  );
  return done.future;
}

/// Copie réduite de la photo, ou null si elle est déjà assez petite.
web.HTMLCanvasElement? _downscale(web.HTMLImageElement image, int maxSide) {
  final w = image.naturalWidth;
  final h = image.naturalHeight;
  final longest = w > h ? w : h;
  if (longest <= maxSide) return null;
  final canvas = web.HTMLCanvasElement()
    ..width = (w * maxSide / longest).round()
    ..height = (h * maxSide / longest).round();
  final context = canvas.getContext('2d') as web.CanvasRenderingContext2D?;
  if (context == null) return null;
  context.drawImage(image, 0, 0, canvas.width, canvas.height);
  return canvas;
}

/// Lecteur intégré au navigateur (Chrome Android) disponible ?
bool get hasNativeBarcodeDetector => web.window.has('BarcodeDetector');

/// Lit une image de la caméra déjà ouverte, sans prendre de photo.
/// ZXing (mobile_scanner) continue en parallèle pour les autres navigateurs.
Future<String?> detectBarcodeInLiveVideo() async {
  final videos = web.document.querySelectorAll('video');
  for (var i = 0; i < videos.length; i++) {
    final node = videos.item(i);
    if (node == null || !node.isA<web.HTMLVideoElement>()) continue;
    final video = node as web.HTMLVideoElement;
    if (video.readyState < 2 || video.srcObject == null) continue;
    final code = await _detectWithBarcodeDetector(video);
    if (code != null) return code;
  }
  return null;
}

Future<String?> _detectWithBarcodeDetector(JSObject source) async {
  try {
    if (!web.window.has('BarcodeDetector')) return null;
    final options = <String, Object?>{
      'formats': <String>[
        'ean_13',
        'ean_8',
        'upc_a',
        'upc_e',
        'code_128',
        'code_39',
      ],
    }.jsify();
    final detector = _BarcodeDetector(options as JSObject);
    final codes = await detector.detect(source).toDart;
    for (final code in codes.toDart) {
      final value = code.getProperty('rawValue'.toJS);
      if (value == null) continue;
      final raw = (value as JSString).toDart.trim();
      if (raw.isNotEmpty) return raw;
    }
  } catch (_) {}
  return null;
}

Future<String?> _detectWithZxing(String imageUrl) async {
  try {
    await _ensureZxing();
    final reader = _ZxingBrowserMultiFormatReader();
    final result = await reader.decodeFromImageUrl(imageUrl).toDart;
    final text = result?.getText().trim();
    if (text == null || text.isEmpty) return null;
    return text;
  } catch (_) {
    return null;
  }
}

Future<void>? _zxingLoading;

Future<void> _ensureZxing() {
  return _zxingLoading ??= () async {
    if (web.window.has('ZXing')) return;
    final script = web.HTMLScriptElement()
      ..src = 'https://unpkg.com/@zxing/library@0.21.3'
      ..async = true;
    final done = Completer<void>();
    script.addEventListener(
      'load',
      ((web.Event _) {
        if (!done.isCompleted) done.complete();
      }).toJS,
    );
    script.addEventListener(
      'error',
      ((web.Event _) {
        if (!done.isCompleted) {
          done.completeError(StateError('ZXing indisponible'));
        }
      }).toJS,
    );
    web.document.head?.append(script);
    await done.future;
  }();
}

/// Demande 1280×720 et un focus continu sur la piste vidéo déjà ouverte.
Future<void> applyWebBarcodeCameraHints() async {
  try {
    final videos = web.document.querySelectorAll('video');
    for (var i = 0; i < videos.length; i++) {
      final node = videos.item(i);
      if (node == null || !node.isA<web.HTMLVideoElement>()) continue;
      final video = node as web.HTMLVideoElement;
      final stream = video.srcObject;
      if (stream == null || !stream.isA<web.MediaStream>()) continue;
      final media = stream as web.MediaStream;
      for (final track in media.getVideoTracks().toDart) {
        try {
          await track
              .applyConstraints(
                web.MediaTrackConstraints(
                  width: <String, int>{'ideal': 1280}.jsify()!,
                  height: <String, int>{'ideal': 720}.jsify()!,
                  facingMode: 'environment'.toJS,
                ),
              )
              .toDart;
        } catch (_) {}
        try {
          await track
              .applyConstraints(
                web.MediaTrackConstraints(focusMode: 'continuous'.toJS),
              )
              .toDart;
        } catch (_) {}
      }
    }
  } catch (_) {}
}
