import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../utils/web_barcode_photo.dart';

const _kCameraPref = 'web_scan_camera_id';

/// Aperçu caméra du navigateur en haute définition (Web uniquement).
class WebCameraPreview extends StatefulWidget {
  const WebCameraPreview({super.key});

  @override
  State<WebCameraPreview> createState() => _WebCameraPreviewState();
}

class _WebCameraPreviewState extends State<WebCameraPreview> {
  Object? _video;
  List<String> _cameras = const [];
  String? _current;
  String? _resolution;
  bool _failed = false;

  Future<void> _start([String? deviceId]) async {
    final video = _video;
    if (video == null) return;
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    final info = await startWebCamera(
      video,
      deviceId: deviceId ?? prefs.getString(_kCameraPref),
    );
    if (!mounted) return;
    setState(() {
      _failed = info == null;
      _cameras = info?.cameras ?? const [];
      _current = info?.current;
    });
    await Future<void>.delayed(const Duration(milliseconds: 700));
    if (mounted) setState(() => _resolution = webCameraResolution());
  }

  Future<void> _switchCamera() async {
    final current = _current;
    final index = current == null ? -1 : _cameras.indexOf(current);
    final next = _cameras[(index + 1) % _cameras.length];
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kCameraPref, next);
    await _start(next);
  }

  @override
  void dispose() {
    stopWebCamera(_video);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        HtmlElementView.fromTagName(
          tagName: 'video',
          onElementCreated: (element) {
            _video = element;
            _start();
          },
        ),
        if (_failed)
          const ColoredBox(
            color: Colors.black87,
            child: Center(
              child: Padding(
                padding: EdgeInsets.all(16),
                child: Text(
                  'Caméra indisponible : autorise-la dans le navigateur, '
                  'ou saisis le code ci-dessous.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.white),
                ),
              ),
            ),
          ),
        if (_resolution != null)
          Positioned(
            left: 8,
            bottom: 8,
            child: Text(
              _resolution!,
              style: const TextStyle(
                fontSize: 11,
                color: Colors.white,
                backgroundColor: Colors.black45,
              ),
            ),
          ),
        if (_cameras.length > 1)
          Positioned(
            right: 8,
            top: 8,
            child: IconButton.filledTonal(
              tooltip: 'Changer d’objectif',
              onPressed: _switchCamera,
              icon: const Icon(Icons.cameraswitch_outlined),
            ),
          ),
      ],
    );
  }
}
