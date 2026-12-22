import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/image_compression_service.dart';
import '../utils/clipboard_image_paste.dart';
import '../utils/web_image_paste.dart';
import 'collection_cover_image.dart';

/// Panneau unifié : coller (image/URL), lien, fichier, rétablir.
class CoverChangePanel extends StatefulWidget {
  final String? imageUrl;
  final Uint8List? pendingBytes;
  final String? originalImageUrl;
  final bool enabled;
  final Future<void> Function() onPickFile;
  final ValueChanged<Uint8List> onBytes;
  final ValueChanged<String> onUrl;
  final VoidCallback? onRestoreOriginal;

  const CoverChangePanel({
    super.key,
    required this.imageUrl,
    required this.pendingBytes,
    required this.onPickFile,
    required this.onBytes,
    required this.onUrl,
    this.originalImageUrl,
    this.enabled = true,
    this.onRestoreOriginal,
  });

  @override
  State<CoverChangePanel> createState() => _CoverChangePanelState();
}

class _CoverChangePanelState extends State<CoverChangePanel> {
  late final TextEditingController _urlCtrl;
  final _urlFocus = FocusNode();
  bool _pasting = false;
  String? _pasteMessage;
  String? _liveUrl;

  @override
  void initState() {
    super.initState();
    _urlCtrl = TextEditingController();
    _urlCtrl.addListener(_onUrlTyped);
    bindWebImagePaste(_onPastePayload);
  }

  @override
  void dispose() {
    unbindWebImagePaste();
    _urlCtrl.removeListener(_onUrlTyped);
    _urlCtrl.dispose();
    _urlFocus.dispose();
    super.dispose();
  }

  void _onUrlTyped() {
    final url = normalizeClipboardImageUrl(_urlCtrl.text);
    if (url == _liveUrl) return;
    setState(() => _liveUrl = url);
  }

  Future<void> _onPastePayload(ClipboardCoverPayload payload) async {
    if (!mounted || !widget.enabled) return;
    await _applyPayload(payload);
  }

  Future<void> _pasteFromClipboard() async {
    if (!widget.enabled || _pasting) return;
    setState(() {
      _pasting = true;
      _pasteMessage = null;
    });
    try {
      final payload = await readClipboardCover();
      if (!mounted) return;
      await _applyPayload(payload);
    } finally {
      if (mounted) setState(() => _pasting = false);
    }
  }

  Future<void> _applyPayload(ClipboardCoverPayload payload) async {
    if (payload.hasImageBytes) {
      final compressed =
          ImageCompressionService.compressCover(payload.imageBytes!);
      if (!mounted) return;
      setState(() {
        _pasteMessage = 'Image collée.';
        _liveUrl = null;
        _urlCtrl.clear();
      });
      widget.onBytes(compressed);
      return;
    }
    if (payload.hasImageUrl) {
      final url = payload.imageUrl!;
      if (!mounted) return;
      setState(() {
        _pasteMessage = 'Lien d\'image collé.';
        _urlCtrl.text = url;
        _liveUrl = url;
      });
      widget.onUrl(url);
      return;
    }
    if (!mounted) return;
    setState(() {
      _pasteMessage = payload.error ?? ClipboardCoverPayload.emptyClipboard.error;
    });
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    if (_urlFocus.hasFocus) return KeyEventResult.ignored;
    final paste = (HardwareKeyboard.instance.isControlPressed ||
            HardwareKeyboard.instance.isMetaPressed) &&
        event.logicalKey == LogicalKeyboardKey.keyV;
    if (!paste) return KeyEventResult.ignored;
    unawaited(_pasteFromClipboard());
    return KeyEventResult.handled;
  }

  void _applyTypedUrl() {
    final url = normalizeClipboardImageUrl(_urlCtrl.text);
    if (url == null) {
      setState(() {
        _pasteMessage =
            'Indique un lien http(s) valide pour prévisualiser l\'image.';
      });
      return;
    }
    setState(() {
      _pasteMessage = null;
      _liveUrl = url;
    });
    widget.onUrl(url);
  }

  Widget _preview(ColorScheme scheme) {
    final pending = widget.pendingBytes;
    final url = _liveUrl ?? widget.imageUrl;
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: SizedBox(
        width: 120,
        height: 120,
        child: pending != null
            ? Image.memory(pending, fit: BoxFit.cover)
            : (url != null && url.isNotEmpty)
                ? CollectionCoverImage(
                    url: url,
                    width: 120,
                    height: 120,
                    fit: BoxFit.cover,
                  )
                : ColoredBox(
                    color: scheme.surfaceContainerHighest,
                    child: const Icon(Icons.image_outlined),
                  ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final canRestore = widget.onRestoreOriginal != null &&
        widget.originalImageUrl != null &&
        (widget.pendingBytes != null ||
            widget.imageUrl != widget.originalImageUrl);

    return Focus(
      autofocus: true,
      onKeyEvent: _onKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Image',
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 4),
          Text(
            kIsWeb
                ? 'Colle une image ou son adresse (Ctrl+V / Cmd+V), ou choisis un fichier.'
                : 'Colle un lien d\'image (Ctrl+V / Cmd+V) ou choisis un fichier.',
            style: TextStyle(
              fontSize: 11.5,
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _preview(scheme),
              const SizedBox(width: 12),
              Expanded(
                child: Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    FilledButton.tonalIcon(
                      onPressed: widget.enabled && !_pasting
                          ? _pasteFromClipboard
                          : null,
                      icon: _pasting
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.content_paste, size: 18),
                      label: const Text('Coller depuis le presse-papiers'),
                    ),
                    OutlinedButton.icon(
                      onPressed: widget.enabled ? widget.onPickFile : null,
                      icon: const Icon(Icons.photo_library_outlined, size: 18),
                      label: const Text('Choisir un fichier'),
                    ),
                    if (canRestore)
                      TextButton(
                        onPressed:
                            widget.enabled ? widget.onRestoreOriginal : null,
                        child: const Text('Rétablir l\'image d\'origine'),
                      ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _urlCtrl,
            focusNode: _urlFocus,
            enabled: widget.enabled,
            keyboardType: TextInputType.url,
            decoration: InputDecoration(
              labelText: 'Coller un lien d\'image (URL)',
              hintText: 'https://…',
              border: const OutlineInputBorder(),
              suffixIcon: IconButton(
                tooltip: 'Appliquer le lien',
                onPressed: widget.enabled ? _applyTypedUrl : null,
                icon: const Icon(Icons.check),
              ),
            ),
            onSubmitted: (_) => _applyTypedUrl(),
          ),
          if (_liveUrl != null) ...[
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: widget.enabled ? _applyTypedUrl : null,
                child: const Text('Utiliser ce lien'),
              ),
            ),
          ],
          if (_pasteMessage != null) ...[
            const SizedBox(height: 8),
            Text(
              _pasteMessage!,
              style: TextStyle(
                fontSize: 12,
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
