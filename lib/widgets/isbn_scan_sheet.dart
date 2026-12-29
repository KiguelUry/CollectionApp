import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/book_catalog_service.dart';
import '../utils/barcode_code.dart';
import '../utils/web_barcode_photo.dart';
import 'web_camera_preview.dart';

const _kRafalePref = 'isbn_scan_rafale_mode';

/// Résultat d'un scan unitaire ou session rafale.
class IsbnScanOutcome {
  final String? singleIsbn;
  final int batchAddedCount;
  final bool refreshNeeded;

  const IsbnScanOutcome({
    this.singleIsbn,
    this.batchAddedCount = 0,
    this.refreshNeeded = false,
  });
}

/// Entrée d'historique pour le Mode Rafale.
class IsbnRafaleHistoryEntry {
  final String isbn;
  final String label;
  final String? coverUrl;
  final String? itemId;
  final Future<void> Function()? onUndo;

  const IsbnRafaleHistoryEntry({
    required this.isbn,
    required this.label,
    this.coverUrl,
    this.itemId,
    this.onUndo,
  });
}

/// Callback Mode Rafale : résout + possède le tome en arrière-plan.
typedef IsbnRafaleHandler = Future<IsbnRafaleHistoryEntry?> Function(
  String isbn,
);

/// Scan ISBN / EAN ou saisie manuelle.
/// [onRafaleScan] active le toggle Unitaire / ⚡ Mode Rafale.
Future<IsbnScanOutcome?> showIsbnScanSheet(
  BuildContext context, {
  String title = 'Scanner un code-barres',
  String? hint,
  /// Si false, valide sans interroger le catalogue livres (ex. vinyle).
  bool validateBookLookup = true,
  IsbnRafaleHandler? onRafaleScan,
}) {
  return showModalBottomSheet<IsbnScanOutcome>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => _IsbnScanSheet(
      title: title,
      hint: hint,
      validateBookLookup: validateBookLookup,
      onRafaleScan: onRafaleScan,
    ),
  );
}

class _IsbnScanSheet extends StatefulWidget {
  final String title;
  final String? hint;
  final bool validateBookLookup;
  final IsbnRafaleHandler? onRafaleScan;

  const _IsbnScanSheet({
    required this.title,
    this.hint,
    required this.validateBookLookup,
    this.onRafaleScan,
  });

  @override
  State<_IsbnScanSheet> createState() => _IsbnScanSheetState();
}

class _IsbnScanSheetState extends State<_IsbnScanSheet> {
  final _manualController = TextEditingController();
  final _focusNode = FocusNode();
  late final MobileScannerController _scanner;
  bool _handled = false;
  bool _rafale = true;
  bool _busy = false;
  /// PC web : caméra masquée par défaut ; l’utilisateur peut forcer.
  bool _forceCamera = false;
  String? _lastIsbn;
  DateTime? _lastIsbnAt;
  final List<IsbnRafaleHistoryEntry> _history = [];
  bool _detectFlash = false;
  bool _cameraTuned = false;
  String? _tunedResolution;
  bool _canZoom = false;
  bool _zoomed = false;
  Timer? _liveTimer;
  bool _liveBusy = false;

  /// Caméra native mobile ; web mobile étroit ; ou forcée sur PC web.
  bool get _canScan {
    if (_forceCamera) return true;
    if (!kIsWeb) {
      return defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS;
    }
    // Web desktop large : saisie d’abord (EAN 1D peu fiable à la webcam).
    final w = MediaQuery.maybeSizeOf(context)?.width ?? 800;
    return w < 720;
  }

  bool get _desktopWebNoCamera =>
      kIsWeb && !_forceCamera && (MediaQuery.maybeSizeOf(context)?.width ?? 800) >= 720;

  bool get _rafaleEnabled => widget.onRafaleScan != null && _rafale;

  @override
  void initState() {
    super.initState();
    _scanner = MobileScannerController(
      facing: CameraFacing.back,
      cameraResolution: const Size(1280, 720),
      // Web : un essai de temps en temps seulement, la boucle `_scanLiveFrame`
      // fait le gros du travail et les deux partagent le même fil.
      detectionSpeed:
          kIsWeb ? DetectionSpeed.normal : DetectionSpeed.noDuplicates,
      detectionTimeoutMs: 600,
      formats: const [
        BarcodeFormat.ean13,
        BarcodeFormat.ean8,
        BarcodeFormat.upcA,
        BarcodeFormat.upcE,
        BarcodeFormat.code128,
        BarcodeFormat.code39,
      ],
    );
    if (kIsWeb) {
      _liveTimer = Timer.periodic(
        const Duration(milliseconds: 300),
        (_) => _scanLiveFrame(),
      );
    }
    if (widget.onRafaleScan != null) {
      SharedPreferences.getInstance().then((prefs) {
        if (!mounted) return;
        setState(() => _rafale = prefs.getBool(_kRafalePref) ?? true);
      });
    } else {
      _rafale = false;
    }
    if (kIsWeb) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_canScan) _focusNode.requestFocus();
      });
    }
  }

  Future<void> _pasteFromClipboard() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text?.trim() ?? '';
    if (text.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Presse-papiers vide')),
      );
      return;
    }
    _manualController.text = text;
    _manualController.selection = TextSelection.collapsed(offset: text.length);
    if (_rafaleEnabled) {
      await _enqueueRafale(text);
    } else {
      _submitUnitary(text);
    }
  }

  /// La vidéo n'existe qu'après l'affichage : réglage au premier passage utile.
  Future<void> _tuneCamera() async {
    final canZoom = await tuneWebBarcodeCamera(zoom: _zoomed ? 2 : 1);
    if (canZoom == null || !mounted) return;
    _cameraTuned = true;
    if (canZoom != _canZoom) setState(() => _canZoom = canZoom);
  }

  Future<void> _toggleZoom() async {
    setState(() => _zoomed = !_zoomed);
    await _tuneCamera();
  }

  /// Lit la vidéo ouverte par mobile_scanner, sans prendre de photo.
  Future<void> _scanLiveFrame() async {
    if (_liveBusy || _busy || _handled || !mounted || !_canScan) return;
    _liveBusy = true;
    try {
      // Nouvelle vidéo après un changement d'objectif : on règle à nouveau.
      final resolution = webCameraResolution();
      if (!_cameraTuned || resolution != _tunedResolution) {
        _tunedResolution = resolution;
        await _tuneCamera();
      }
      final raw = await detectBarcodeInLiveVideo();
      if (raw == null || !mounted || _handled) return;
      if (extractBarcode(raw) == null) return;
      if (_rafaleEnabled) {
        await _enqueueRafale(raw);
      } else {
        _submitUnitary(raw);
      }
    } finally {
      _liveBusy = false;
    }
  }

  Future<void> _feedbackDetected() async {
    HapticFeedback.mediumImpact();
    try {
      await SystemSound.play(SystemSoundType.click);
    } catch (_) {}
    if (!mounted) return;
    setState(() => _detectFlash = true);
    await Future<void>.delayed(const Duration(milliseconds: 280));
    if (mounted) setState(() => _detectFlash = false);
  }

  Future<void> _persistRafale(bool value) async {
    setState(() => _rafale = value);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kRafalePref, value);
  }

  bool _cooldownBlocks(String isbn) {
    if (_lastIsbn == isbn &&
        _lastIsbnAt != null &&
        DateTime.now().difference(_lastIsbnAt!) < const Duration(seconds: 2)) {
      return true;
    }
    return false;
  }

  bool get _allowCatno => !widget.validateBookLookup;

  void _submitUnitary(String raw) {
    if (_handled) return;
    final cleaned = extractCode(raw, allowCatalogNumber: _allowCatno);
    if (cleaned == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _allowCatno
                ? 'Saisis un EAN (8–14 chiffres) ou un n° catalogue (ex. ABCS 1502).'
                : 'Saisis un ISBN / EAN valide (8–14 chiffres).',
          ),
        ),
      );
      return;
    }
    _handled = true;
    unawaited(_feedbackDetected());
    Navigator.pop(context, IsbnScanOutcome(singleIsbn: cleaned));
  }

  Future<void> _enqueueRafale(String raw) async {
    if (_busy) return;
    final cleaned = extractBarcode(raw);
    if (cleaned == null) return;
    if (_cooldownBlocks(cleaned)) return;

    _lastIsbn = cleaned;
    _lastIsbnAt = DateTime.now();
    HapticFeedback.mediumImpact();

    setState(() => _busy = true);
    try {
      final entry = await widget.onRafaleScan!(cleaned);
      if (!mounted) return;
      if (entry != null) {
        setState(() {
          _history.insert(0, entry);
          _busy = false;
        });
      } else {
        setState(() => _busy = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('ISBN $cleaned introuvable')),
        );
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Erreur scan : $e')),
      );
    }
    _manualController.clear();
    _focusNode.requestFocus();
  }

  Future<void> _undoLast() async {
    if (_history.isEmpty) return;
    final last = _history.first;
    if (last.onUndo != null) {
      await last.onUndo!();
    }
    if (!mounted) return;
    setState(() => _history.removeAt(0));
  }

  void _finish() {
    Navigator.pop(
      context,
      IsbnScanOutcome(
        batchAddedCount: _history.length,
        refreshNeeded: _history.isNotEmpty,
      ),
    );
  }

  @override
  void dispose() {
    _liveTimer?.cancel();
    _scanner.dispose();
    _manualController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _onBarcodeDetect(BarcodeCapture capture) {
    for (final code in capture.barcodes) {
      final raw = code.rawValue;
      if (raw == null || raw.isEmpty) continue;
      if (_rafaleEnabled) {
        _enqueueRafale(raw);
      } else {
        _submitUnitary(raw);
      }
      break;
    }
  }

  Future<void> _applyDetectedRaw(String raw) async {
    _manualController.text = raw;
    _manualController.selection = TextSelection.collapsed(offset: raw.length);
    if (_rafaleEnabled) {
      await _enqueueRafale(raw);
    } else {
      _submitUnitary(raw);
    }
  }

  Future<void> _analyzeFromPhoto() async {
    try {
      if (kIsWeb) {
        setState(() => _busy = true);
        final bytes = await pickWebBarcodePhoto();
        if (!mounted) return;
        if (bytes == null) {
          setState(() => _busy = false);
          return;
        }
        final raw = await decodeBarcodeFromImageBytes(bytes);
        if (!mounted) return;
        setState(() => _busy = false);
        if (raw == null || raw.trim().isEmpty) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Aucun code détecté sur la photo — saisis l’EAN ou réessaie.',
              ),
            ),
          );
          _focusNode.requestFocus();
          return;
        }
        await _applyDetectedRaw(raw);
        return;
      }

      final file = await ImagePicker().pickImage(
        source: ImageSource.camera,
        imageQuality: 95,
        maxWidth: 2000,
      );
      if (file == null || !mounted) return;

      setState(() => _busy = true);
      final capture = await _scanner.analyzeImage(file.path);
      if (!mounted) return;
      setState(() => _busy = false);

      final raw = capture?.barcodes
              .map((b) => b.rawValue)
              .whereType<String>()
              .firstWhere((s) => s.isNotEmpty, orElse: () => '') ??
          '';
      if (raw.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Aucun code détecté — réessaie ou saisis l’EAN.'),
          ),
        );
        _focusNode.requestFocus();
        return;
      }
      await _applyDetectedRaw(raw);
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Analyse impossible : $e')),
      );
      _focusNode.requestFocus();
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    final maxH = MediaQuery.sizeOf(context).height * 0.92;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(16, 8, 16, 16 + bottom),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: maxH),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                widget.title,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
              ),
              if (widget.onRafaleScan != null) ...[
                const SizedBox(height: 12),
                _RafaleToggle(
                  rafale: _rafale,
                  onChanged: _persistRafale,
                ),
              ],
              const SizedBox(height: 8),
              Text(
                widget.hint ??
                    (_rafaleEnabled
                        ? (_canScan
                            ? 'Cadre les codes-barres 1D (sous le boîtier) à la suite.'
                            : 'Colle un ISBN/EAN et appuie sur Entrée pour enchaîner.')
                        : (_canScan
                            ? 'Cadre le code-barres 1D sous le boîtier (pas un QR décoratif). '
                                'Sur le web, rapproche-toi et tiens le téléphone stable — '
                                'la mise au point dépend du navigateur.'
                            : 'Saisis l’ISBN / EAN manuellement.')),
                style: TextStyle(
                  fontSize: 13,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
              if (_desktopWebNoCamera) ...[
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: () => setState(() => _forceCamera = true),
                  icon: const Icon(Icons.videocam_outlined, size: 18),
                  label: const Text('Essayer la caméra quand même'),
                ),
              ],
              if (_canScan) ...[
                const SizedBox(height: 12),
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: SizedBox(
                    height: kIsWeb ? 300 : 240,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        // Web : notre aperçu HD ; mobile_scanner n'ouvre la
                        // caméra qu'en petite définition.
                        if (kIsWeb) ...[
                          const WebCameraPreview(),
                          IgnorePointer(
                            child: Center(
                              child: FractionallySizedBox(
                                widthFactor: 0.82,
                                child: Container(
                                  height: 100,
                                  decoration: BoxDecoration(
                                    border: Border.all(
                                      color: Colors.tealAccent,
                                      width: 2.5,
                                    ),
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ] else
                        MobileScanner(
                          controller: _scanner,
                          fit: BoxFit.cover,
                          // Sur le web, le cadre vert reste un repère : le
                          // décodeur analyse toute l’image (pas de scanWindow).
                          scanWindow: null,
                          onDetect: _onBarcodeDetect,
                          overlayBuilder: (context, constraints) {
                            final w = constraints.maxWidth;
                            final h = constraints.maxHeight;
                            final boxW = w * 0.82;
                            final boxH = (h * 0.28).clamp(72.0, 120.0);
                            return Center(
                              child: Container(
                                width: boxW,
                                height: boxH,
                                decoration: BoxDecoration(
                                  border: Border.all(
                                    color: Colors.tealAccent,
                                    width: 2.5,
                                  ),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                              ),
                            );
                          },
                          errorBuilder: (context, error, child) {
                            return ColoredBox(
                              color: Colors.black12,
                              child: Center(
                                child: Padding(
                                  padding: const EdgeInsets.all(16),
                                  child: Text(
                                    kIsWeb
                                        ? 'Caméra web indisponible — saisis l’EAN ci-dessous '
                                            '(HTTPS + autorisation navigateur requis).'
                                        : 'Caméra indisponible — saisis le code manuellement.',
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(fontSize: 13),
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                        if (_detectFlash)
                          const Positioned.fill(
                            child: ColoredBox(color: Color(0x6622C55E)),
                          ),
                        // Zoom : tenir le téléphone plus loin aide la mise
                        // au point.
                        if (_canZoom)
                          Positioned(
                            right: 8,
                            bottom: 8,
                            child: FilledButton.tonal(
                              onPressed: _toggleZoom,
                              child: Text(_zoomed ? '1×' : '2×'),
                            ),
                          ),
                        // La lampe n'est pas pilotable depuis le Web.
                        if (!kIsWeb) Positioned(
                          right: 8,
                          bottom: 8,
                          child: Material(
                            color: Colors.black54,
                            borderRadius: BorderRadius.circular(24),
                            child: IconButton(
                              tooltip: 'Lampe torche',
                              color: Colors.white,
                              onPressed: () async {
                                try {
                                  await _scanner.toggleTorch();
                                } catch (_) {}
                                if (mounted) setState(() {});
                              },
                              icon: ValueListenableBuilder(
                                valueListenable: _scanner,
                                builder: (context, state, _) {
                                  final on = state.torchState == TorchState.on;
                                  return Icon(
                                    on
                                        ? Icons.flash_on_rounded
                                        : Icons.flash_off_rounded,
                                  );
                                },
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _busy ? null : _analyzeFromPhoto,
                      icon: const Icon(Icons.photo_camera_outlined, size: 18),
                      label: const Text(
                        'Scanner une photo',
                        style: TextStyle(fontSize: 12),
                      ),
                    ),
                  ),
                  if (kIsWeb) ...[
                    const SizedBox(width: 8),
                    Expanded(
                      child: FilledButton.tonalIcon(
                        onPressed: _pasteFromClipboard,
                        icon: const Icon(Icons.content_paste_rounded, size: 18),
                        label: const Text(
                          'Coller',
                          style: TextStyle(fontSize: 12),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _manualController,
                focusNode: _focusNode,
                autofocus: kIsWeb && !_canScan,
                decoration: InputDecoration(
                  labelText: _allowCatno ? 'EAN / n° catalogue' : 'ISBN / EAN',
                  hintText: _allowCatno ? '359697… ou ABCS 1502' : '3596974065826',
                  border: const OutlineInputBorder(),
                  helperText: kIsWeb
                      ? (_canScan
                          ? 'Sur le web, rapproche le code et tiens stable — '
                              'sinon saisis / colle l’EAN.'
                          : 'Sur PC web, saisis ou colle l’EAN (ou n° cat.) — '
                              'la caméra reste optionnelle.')
                      : null,
                  suffixIcon: IconButton(
                    tooltip: 'Valider',
                    onPressed: () {
                      final v = _manualController.text;
                      if (_rafaleEnabled) {
                        _enqueueRafale(v);
                      } else {
                        _submitUnitary(v);
                      }
                    },
                    icon: const Icon(Icons.check_rounded),
                  ),
                ),
                keyboardType: _allowCatno
                    ? TextInputType.text
                    : TextInputType.number,
                textInputAction: TextInputAction.done,
                onSubmitted: (v) {
                  if (_rafaleEnabled) {
                    _enqueueRafale(v);
                  } else {
                    _submitUnitary(v);
                  }
                },
              ),
              if (_rafaleEnabled && _history.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(
                  'Session (${_history.length})',
                  style: Theme.of(context).textTheme.labelLarge,
                ),
                const SizedBox(height: 6),
                Flexible(
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: _history.length,
                    itemBuilder: (ctx, i) {
                      final e = _history[i];
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Material(
                          color: Theme.of(context)
                              .colorScheme
                              .surfaceContainerHighest
                              .withValues(alpha: 0.7),
                          borderRadius: BorderRadius.circular(20),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 6,
                            ),
                            child: Row(
                              children: [
                                if (e.coverUrl != null &&
                                    e.coverUrl!.isNotEmpty)
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(4),
                                    child: Image.network(
                                      e.coverUrl!,
                                      width: 28,
                                      height: 40,
                                      fit: BoxFit.cover,
                                      errorBuilder: (_, _, _) =>
                                          const SizedBox(
                                        width: 28,
                                        height: 40,
                                        child: Icon(Icons.book, size: 18),
                                      ),
                                    ),
                                  )
                                else
                                  const SizedBox(
                                    width: 28,
                                    height: 40,
                                    child: Icon(Icons.book, size: 18),
                                  ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    e.label,
                                    style: const TextStyle(fontSize: 13),
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                if (i == 0)
                                  TextButton(
                                    onPressed: _undoLast,
                                    child: const Text('Annuler'),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
              if (_busy) ...[
                const SizedBox(height: 8),
                const LinearProgressIndicator(minHeight: 2),
              ],
              const SizedBox(height: 12),
              if (_rafaleEnabled)
                FilledButton.icon(
                  onPressed: _finish,
                  icon: const Icon(Icons.check),
                  label: Text(
                    _history.isEmpty
                        ? 'Terminer'
                        : 'Terminer (${_history.length} tome${_history.length > 1 ? 's' : ''} ajouté${_history.length > 1 ? 's' : ''})',
                  ),
                )
              else
                FilledButton.icon(
                  onPressed: () async {
                    final isbn = _manualController.text.trim();
                    if (isbn.isEmpty) return;
                    if (widget.validateBookLookup) {
                      final book = await BookCatalogService.lookupByIsbn(isbn);
                      if (!context.mounted) return;
                      if (book == null) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text(
                              'Code introuvable (Google Books + iTunes)',
                            ),
                          ),
                        );
                        return;
                      }
                    }
                    _submitUnitary(isbn);
                  },
                  icon: const Icon(Icons.search),
                  label: const Text('Valider'),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RafaleToggle extends StatelessWidget {
  final bool rafale;
  final ValueChanged<bool> onChanged;

  const _RafaleToggle({required this.rafale, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SegmentedButton<bool>(
              showSelectedIcon: false,
      segments: const [
        ButtonSegment<bool>(
          value: false,
          label: Text('Unitaire'),
          icon: Icon(Icons.filter_1, size: 18),
        ),
        ButtonSegment<bool>(
          value: true,
          label: Text('⚡ Mode Rafale'),
          icon: Icon(Icons.bolt, size: 18),
        ),
      ],
      selected: {rafale},
      onSelectionChanged: (s) => onChanged(s.first),
      style: ButtonStyle(
        backgroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return scheme.primaryContainer;
          }
          return null;
        }),
      ),
    );
  }
}
