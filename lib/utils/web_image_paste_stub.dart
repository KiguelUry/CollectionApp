import 'package:flutter/services.dart';

import 'clipboard_image_paste.dart';

/// Stub hors web : collage texte (URL) via le presse-papiers Flutter.
void bindWebImagePaste(void Function(ClipboardCoverPayload payload) onPaste) {}

void unbindWebImagePaste() {}

Future<ClipboardCoverPayload> readClipboardCover() async {
  try {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    return parseClipboardText(data?.text);
  } catch (_) {
    return ClipboardCoverPayload.permissionDeniedPayload;
  }
}
