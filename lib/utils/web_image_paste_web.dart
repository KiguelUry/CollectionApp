import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

import 'clipboard_image_paste.dart';

StreamSubscription<web.ClipboardEvent>? _sub;

bool _isTextEditingTarget() {
  final el = web.document.activeElement;
  if (el == null) return false;
  final tag = el.tagName.toLowerCase();
  if (tag == 'input' || tag == 'textarea') return true;
  final editable = el.getAttribute('contenteditable');
  if (editable != null && editable.toLowerCase() != 'false') return true;
  // Flutter Web pose souvent le focus dans un champ caché de saisie.
  if (el.closest('input, textarea, [contenteditable="true"]') != null) {
    return true;
  }
  return false;
}

Future<Uint8List?> _bytesFromFile(web.File file) async {
  final buffer = await file.arrayBuffer().toDart;
  return buffer.toDart.asUint8List();
}

Future<ClipboardCoverPayload> _payloadFromClipboardData(
  web.DataTransfer? data,
) async {
  if (data == null) return ClipboardCoverPayload.emptyClipboard;
  final items = data.items;
  final length = items.length;
  for (var i = 0; i < length; i++) {
    final item = items[i];
    if (!item.type.startsWith('image/')) continue;
    final file = item.getAsFile();
    if (file == null) continue;
    final bytes = await _bytesFromFile(file);
    if (bytes != null && bytes.isNotEmpty) {
      return ClipboardCoverPayload(imageBytes: bytes);
    }
  }
  final text = data.getData('text/plain');
  return parseClipboardText(text);
}

void bindWebImagePaste(void Function(ClipboardCoverPayload payload) onPaste) {
  unbindWebImagePaste();
  _sub = web.EventStreamProviders.pasteEvent.forTarget(web.window).listen(
    (event) async {
      if (_isTextEditingTarget()) return;
      final payload = await _payloadFromClipboardData(event.clipboardData);
      if (payload.hasImageBytes || payload.hasImageUrl) {
        event.preventDefault();
      }
      onPaste(payload);
    },
  );
}

void unbindWebImagePaste() {
  _sub?.cancel();
  _sub = null;
}

Future<ClipboardCoverPayload> readClipboardCover() async {
  try {
    final clipboard = web.window.navigator.clipboard;
    try {
      final items = await clipboard.read().toDart;
      final length = items.length;
      String? textFallback;
      for (var i = 0; i < length; i++) {
        final item = items[i];
        final types = item.types.toDart;
        for (final t in types) {
          final type = t.toDart;
          if (type.startsWith('image/')) {
            final blob = await item.getType(type).toDart;
            final buffer = await blob.arrayBuffer().toDart;
            final bytes = buffer.toDart.asUint8List();
            if (bytes.isNotEmpty) {
              return ClipboardCoverPayload(imageBytes: bytes);
            }
          } else if (type == 'text/plain' && textFallback == null) {
            final blob = await item.getType(type).toDart;
            textFallback = (await blob.text().toDart).toDart;
          }
        }
      }
      if (textFallback != null) return parseClipboardText(textFallback);
    } catch (_) {
      // Firefox / permission partielle : retomber sur readText.
    }
    final text = (await clipboard.readText().toDart).toDart;
    return parseClipboardText(text);
  } catch (_) {
    return ClipboardCoverPayload.permissionDeniedPayload;
  }
}
