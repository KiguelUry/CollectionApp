import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

StreamSubscription<web.ClipboardEvent>? _sub;

void bindWebImagePaste(void Function(Uint8List bytes) onImage) {
  unbindWebImagePaste();
  _sub = web.EventStreamProviders.pasteEvent.forTarget(web.document).listen(
    (event) async {
      final items = event.clipboardData?.items;
      if (items == null) return;
      final length = items.length;
      for (var i = 0; i < length; i++) {
        final item = items[i];
        final type = item.type;
        if (!type.startsWith('image/')) continue;
        event.preventDefault();
        final file = item.getAsFile();
        if (file == null) return;
        final buffer = await file.arrayBuffer().toDart;
        onImage(buffer.toDart.asUint8List());
        return;
      }
    },
  );
}

void unbindWebImagePaste() {
  _sub?.cancel();
  _sub = null;
}
