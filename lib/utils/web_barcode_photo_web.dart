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

@JS('Map')
extension type _JsMap._(JSObject _) implements JSObject {
  external factory _JsMap();
  external void set(JSAny key, JSAny value);
}

@JS('ZXing.BrowserMultiFormatReader')
extension type _ZxingBrowserMultiFormatReader._(JSObject _) implements JSObject {
  external factory _ZxingBrowserMultiFormatReader([JSObject hints]);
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

/// Vidéo de l'aperçu ouvert par [startWebCamera].
web.HTMLVideoElement? _activeVideo;
int _cameraSession = 0;

web.HTMLVideoElement? _liveVideo() {
  final video = _activeVideo;
  if (video == null || video.readyState < 2 || video.srcObject == null) {
    return null;
  }
  return video;
}

void _stopTracks(web.MediaStream stream) {
  for (final track in stream.getTracks().toDart) {
    track.stop();
  }
}

/// Ouvre la caméra **directement en haute définition** dans [element] (un
/// `<video>`). La taille doit être demandée à l'ouverture : la changer après
/// coup ne l'augmente pas. Renvoie null en cas d'échec.
Future<({int session, List<String> cameras, String? current})?> startWebCamera(
  Object element, {
  String? deviceId,
}) async {
  final video = element as web.HTMLVideoElement;
  final session = ++_cameraSession;
  video
    ..autoplay = true
    ..muted = true;
  video.setAttribute('playsinline', 'true');
  video.style
    ..width = '100%'
    ..height = '100%'
    ..objectFit = 'cover'
    ..pointerEvents = 'none';

  Future<web.MediaStream> open(String? id) => web.window.navigator.mediaDevices
      .getUserMedia(
        web.MediaStreamConstraints(
          video: <String, Object?>{
            if (id != null)
              'deviceId': {'exact': id}
            else
              'facingMode': {'ideal': 'environment'},
            'width': {'ideal': 1920},
            'height': {'ideal': 1080},
          }.jsify()!,
          audio: false.toJS,
        ),
      )
      .toDart;

  String? idOf(web.MediaStream stream) {
    final tracks = stream.getVideoTracks().toDart;
    return tracks.isEmpty ? null : tracks.first.getSettings().deviceId;
  }

  try {
    web.MediaStream stream;
    try {
      stream = await open(deviceId);
    } catch (_) {
      if (deviceId == null) rethrow;
      stream = await open(null);
    }

    // Objectifs arrière disponibles (libellés connus après autorisation).
    final devices =
        (await web.window.navigator.mediaDevices.enumerateDevices().toDart)
            .toDart;
    final back = [
      for (final d in devices)
        if (d.kind == 'videoinput' &&
            RegExp('back|rear|arri', caseSensitive: false).hasMatch(d.label))
          d,
    ];
    // Sur les téléphones à plusieurs objectifs, le « 0 » est le principal ;
    // les autres (grand angle) font souvent mal la mise au point de près.
    if (deviceId == null) {
      for (final d in back) {
        if (!RegExp(r'camera2? 0\b').hasMatch(d.label)) continue;
        if (d.deviceId == idOf(stream)) break;
        _stopTracks(stream);
        stream = await open(d.deviceId);
        break;
      }
    }

    // Aperçu fermé pendant l'ouverture : ne pas laisser la caméra allumée.
    if (session != _cameraSession) {
      _stopTracks(stream);
      return null;
    }
    final previous = video.srcObject;
    if (previous != null && previous.isA<web.MediaStream>()) {
      _stopTracks(previous as web.MediaStream);
    }
    video.srcObject = stream;
    _activeVideo = video;
    try {
      await video.play().toDart;
    } catch (_) {}
    return (
      session: session,
      cameras: [for (final d in back) d.deviceId],
      current: idOf(stream),
    );
  } catch (_) {
    return null;
  }
}

/// Coupe la caméra ouverte par [element].
void stopWebCamera(Object? element) {
  _cameraSession++;
  if (element == null) return;
  final video = element as web.HTMLVideoElement;
  final stream = video.srcObject;
  if (stream != null && stream.isA<web.MediaStream>()) {
    _stopTracks(stream as web.MediaStream);
  }
  video.srcObject = null;
  if (identical(_activeVideo, video)) _activeVideo = null;
}

/// Définition reçue, ex. « 1920 × 1080 ».
String? webCameraResolution() {
  final video = _liveVideo();
  if (video == null || video.videoWidth == 0) return null;
  return '${video.videoWidth} × ${video.videoHeight}';
}

/// Lit l'image en cours de la caméra, sans prendre de photo : lecteur natif,
/// sinon le même décodeur que « Scanner une photo » sur la bande centrale.
Future<String?> detectBarcodeInLiveVideo() async {
  final video = _liveVideo();
  if (video == null) return null;
  final native = await _detectWithBarcodeDetector(video);
  if (native != null) return native;
  final band = _centerBand(video);
  if (band == null) return null;
  return _detectWithZxing(band.toDataUrl('image/jpeg', 0.92));
}

/// Zone centrale de l'image (là où se trouve le cadre vert), en pleine
/// définition : moins de pixels à analyser, code-barres plus net.
web.HTMLCanvasElement? _centerBand(web.HTMLVideoElement video) {
  final w = video.videoWidth;
  final h = video.videoHeight;
  if (w == 0 || h == 0) return null;
  final bandW = (w * 0.9).round();
  final bandH = (h * 0.45).round();
  final canvas = web.HTMLCanvasElement()
    ..width = bandW
    ..height = bandH;
  final context = canvas.getContext('2d') as web.CanvasRenderingContext2D?;
  if (context == null) return null;
  context.drawImage(
    video,
    (w - bandW) / 2,
    (h - bandH) / 2,
    bandW,
    bandH,
    0,
    0,
    bandW,
    bandH,
  );
  return canvas;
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
    // 3 = DecodeHintType.TRY_HARDER.
    final hints = _JsMap()..set(3.toJS, true.toJS);
    final reader = _ZxingBrowserMultiFormatReader(hints);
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

/// Mise au point continue et zoom. Renvoie null tant que la vidéo n'est pas
/// prête, sinon « zoom disponible ».
///
/// Ces réglages ne doivent pas être mélangés à la taille d'image : le
/// navigateur refuse alors toute la demande.
Future<bool?> tuneWebBarcodeCamera({double zoom = 1}) async {
  final video = _liveVideo();
  if (video == null) return null;
  final stream = video.srcObject;
  if (stream == null || !stream.isA<web.MediaStream>()) return null;
  final tracks = (stream as web.MediaStream).getVideoTracks().toDart;
  if (tracks.isEmpty) return null;
  final track = tracks.first;

  num? maxZoom;
  var canFocus = false;
  try {
    final capabilities = track.getCapabilities() as JSObject;
    canFocus = capabilities.has('focusMode');
    if (capabilities.has('zoom')) {
      final range = capabilities.getProperty('zoom'.toJS) as JSObject;
      maxZoom = (range.getProperty('max'.toJS) as JSNumber).toDartDouble;
    }
  } catch (_) {}

  final settings = <String, Object?>{
    if (canFocus) 'focusMode': 'continuous',
    if (maxZoom != null) 'zoom': zoom > maxZoom ? maxZoom : zoom,
  };
  if (settings.isNotEmpty) {
    try {
      await track
          .applyConstraints(
            <String, Object?>{
              'advanced': [settings],
            }.jsify()! as web.MediaTrackConstraints,
          )
          .toDart;
    } catch (_) {}
  }
  return maxZoom != null && maxZoom >= 2;
}
