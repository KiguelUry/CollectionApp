import 'package:flutter/material.dart';

import '../models/rule_section.dart';

const kRuleTextPalette = <Color>[
  Colors.white,
  Color(0xFFFFD54F), // or / ambre
  Color(0xFF66BB6A), // émeraude
  Color(0xFF4FC3F7), // bleu ciel
  Color(0xFFFF8A65), // corail
  Color(0xFFCE93D8), // violet clair
];

Color? ruleColorFromHex(String? hex) {
  if (hex == null || hex.trim().isEmpty) return null;
  var raw = hex.trim();
  if (raw.startsWith('#')) raw = raw.substring(1);
  if (raw.length == 6) raw = 'FF$raw';
  final value = int.tryParse(raw, radix: 16);
  if (value == null) return null;
  return Color(value);
}

String ruleColorToHex(Color color) {
  final argb = color.toARGB32();
  return '#${argb.toRadixString(16).padLeft(8, '0').substring(2).toUpperCase()}';
}

/// Champ multiligne avec gras / couleur (toggle avant frappe ou sur sélection).
class RichSectionTextField extends StatefulWidget {
  final List<RuleTextSpan> initialSpans;
  final ValueChanged<List<RuleTextSpan>> onChanged;
  final int minLines;

  const RichSectionTextField({
    super.key,
    required this.initialSpans,
    required this.onChanged,
    this.minLines = 4,
  });

  @override
  State<RichSectionTextField> createState() => _RichSectionTextFieldState();
}

class _RichSectionTextFieldState extends State<RichSectionTextField> {
  late final RichRuleTextController _controller;
  final _focusNode = FocusNode();
  late List<RuleTextSpan> _emitted;

  @override
  void initState() {
    super.initState();
    _controller = RichRuleTextController.fromSpans(widget.initialSpans);
    _emitted = _controller.toSpans();
    _controller.addListener(_emit);
  }

  @override
  void didUpdateWidget(RichSectionTextField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_focusNode.hasFocus) return;
    if (!ruleSpansEqual(_controller.toSpans(), widget.initialSpans)) {
      _emitted = widget.initialSpans;
      _controller.setSpans(widget.initialSpans, keepSelection: true);
    }
  }

  @override
  void dispose() {
    _controller.removeListener(_emit);
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _emit() {
    final spans = _controller.toSpans();
    if (ruleSpansEqual(spans, _emitted)) return;
    _emitted = spans;
    widget.onChanged(spans);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextFieldTapRegion(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: RuleFormatButtons(controller: _controller),
          ),
        ),
        TextField(
          controller: _controller,
          focusNode: _focusNode,
          minLines: widget.minLines,
          maxLines: 12,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            border: OutlineInputBorder(),
            alignLabelWithHint: true,
            hintText: 'Saisissez le contenu de la section…',
          ),
        ),
      ],
    );
  }
}

/// Contrôleur texte + spans.
///
/// Invariant : la concaténation des spans vaut toujours [text]. Toute écriture
/// interne qui fournit déjà les spans passe par `super.value`, sinon le setter
/// surchargé réapplique l'édition et dédouble le texte.
class RichRuleTextController extends TextEditingController {
  List<RuleTextSpan> _spans = [const RuleTextSpan(text: '')];
  /// Style imposé à la prochaine frappe ; `null` = hérite du texte voisin.
  bool? _typingBold;
  bool _hasTypingColor = false;
  Color? _typingColor;
  TextSelection _lastSelection = const TextSelection.collapsed(offset: 0);

  RichRuleTextController.fromSpans(List<RuleTextSpan> spans) : super() {
    setSpans(spans);
  }

  void setSpans(List<RuleTextSpan> spans, {bool keepSelection = false}) {
    final sel = selection;
    _spans = spans.isEmpty ? [const RuleTextSpan(text: '')] : List.of(spans);
    final nextText = _spans.map((s) => s.text).join();
    final offset = keepSelection && sel.isValid
        ? sel.extentOffset.clamp(0, nextText.length)
        : nextText.length;
    super.value = TextEditingValue(
      text: nextText,
      selection: TextSelection.collapsed(offset: offset),
    );
    _lastSelection = TextSelection.collapsed(offset: offset);
  }

  /// Plage visée par la barre d'outils, même si le champ a perdu le focus.
  TextRange get _target {
    final sel = selection.isValid ? selection : _lastSelection;
    final start = sel.start.clamp(0, text.length);
    final end = sel.end.clamp(0, text.length);
    return TextRange(start: start, end: end);
  }

  RuleTextSpan? _spanBefore(int position) {
    var offset = 0;
    for (final span in _spans) {
      offset += span.text.length;
      if (span.text.isNotEmpty && offset >= position) return span;
    }
    return null;
  }

  /// État du bouton « Gras » au curseur ou sur la sélection.
  bool get isBoldActive {
    final range = _target;
    if (range.isCollapsed) {
      return _typingBold ?? _spanBefore(range.start)?.bold ?? false;
    }
    return _spanBefore(range.start + 1)?.bold ?? false;
  }

  Color? get activeColor {
    final range = _target;
    if (range.isCollapsed && _hasTypingColor) return _typingColor;
    final at = range.isCollapsed ? range.start : range.start + 1;
    return ruleColorFromHex(_spanBefore(at)?.color);
  }

  void toggleBoldAtSelection() {
    final range = _target;
    if (range.isCollapsed) {
      _typingBold = !isBoldActive;
      notifyListeners();
      return;
    }
    final next = !isBoldActive;
    _mapRange(
      range.start,
      range.end,
      (span) =>
          RuleTextSpan(text: span.text, bold: next, color: span.color),
    );
  }

  void applyColorAtSelection(Color? color) {
    final range = _target;
    if (range.isCollapsed) {
      _hasTypingColor = true;
      _typingColor = color;
      notifyListeners();
      return;
    }
    final hex = color == null ? null : ruleColorToHex(color);
    _mapRange(
      range.start,
      range.end,
      (span) =>
          RuleTextSpan(text: span.text, bold: span.bold, color: hex),
    );
  }

  List<RuleTextSpan> toSpans() {
    if (_spans.isEmpty) return [const RuleTextSpan(text: '')];
    return List.of(_spans);
  }

  void _mapRange(
    int start,
    int end,
    RuleTextSpan Function(RuleTextSpan) map,
  ) {
    final next = <RuleTextSpan>[];
    var offset = 0;
    for (final span in _spans) {
      final spanStart = offset;
      final spanEnd = offset + span.text.length;
      offset = spanEnd;
      if (spanEnd <= start || spanStart >= end) {
        next.add(span);
        continue;
      }
      final localStart = (start - spanStart).clamp(0, span.text.length);
      final localEnd = (end - spanStart).clamp(0, span.text.length);
      if (localStart > 0) {
        next.add(RuleTextSpan(
          text: span.text.substring(0, localStart),
          bold: span.bold,
          color: span.color,
        ));
      }
      next.add(map(RuleTextSpan(
        text: span.text.substring(localStart, localEnd),
        bold: span.bold,
        color: span.color,
      )));
      if (localEnd < span.text.length) {
        next.add(RuleTextSpan(
          text: span.text.substring(localEnd),
          bold: span.bold,
          color: span.color,
        ));
      }
    }
    _spans = _mergeAdjacent(next);
    super.value = value.copyWith(
      selection: TextSelection(baseOffset: start, extentOffset: end),
      composing: TextRange.empty,
    );
    // La valeur peut être identique alors que le style a changé.
    notifyListeners();
  }

  static List<RuleTextSpan> _mergeAdjacent(List<RuleTextSpan> spans) {
    if (spans.isEmpty) return [const RuleTextSpan(text: '')];
    final out = <RuleTextSpan>[spans.first];
    for (var i = 1; i < spans.length; i++) {
      final prev = out.last;
      final cur = spans[i];
      if (prev.bold == cur.bold && prev.color == cur.color) {
        out[out.length - 1] = RuleTextSpan(
          text: prev.text + cur.text,
          bold: prev.bold,
          color: prev.color,
        );
      } else {
        out.add(cur);
      }
    }
    final cleaned = out.where((s) => s.text.isNotEmpty).toList();
    return cleaned.isEmpty ? [const RuleTextSpan(text: '')] : cleaned;
  }

  @override
  set value(TextEditingValue newValue) {
    final oldText = text;
    final newText = newValue.text;
    if (newText != oldText) {
      _spans = _applyTextEdit(
        _spans,
        oldText,
        newText,
        typingBold: _typingBold,
        hasTypingColor: _hasTypingColor,
        typingColor: _typingColor,
      );
    } else if (newValue.selection != selection) {
      // Curseur déplacé : le style redevient celui du texte voisin.
      _typingBold = null;
      _hasTypingColor = false;
    }
    if (newValue.selection.isValid) _lastSelection = newValue.selection;
    super.value = newValue;
  }

  static List<RuleTextSpan> _applyTextEdit(
    List<RuleTextSpan> spans,
    String oldText,
    String newText, {
    required bool? typingBold,
    required bool hasTypingColor,
    required Color? typingColor,
  }) {
    if (oldText == newText) return spans;
    var prefix = 0;
    while (prefix < oldText.length &&
        prefix < newText.length &&
        oldText.codeUnitAt(prefix) == newText.codeUnitAt(prefix)) {
      prefix++;
    }
    var oldSuffix = oldText.length;
    var newSuffix = newText.length;
    while (oldSuffix > prefix &&
        newSuffix > prefix &&
        oldText.codeUnitAt(oldSuffix - 1) ==
            newText.codeUnitAt(newSuffix - 1)) {
      oldSuffix--;
      newSuffix--;
    }
    final inserted = newText.substring(prefix, newSuffix);
    final insertHex =
        typingColor == null ? null : ruleColorToHex(typingColor);

    final before = <RuleTextSpan>[];
    final after = <RuleTextSpan>[];
    var offset = 0;
    bool? insertBold;
    String? inheritColor;
    for (final span in spans) {
      final spanStart = offset;
      final spanEnd = offset + span.text.length;
      offset = spanEnd;

      if (spanEnd <= prefix) {
        before.add(span);
        if (spanEnd == prefix) {
          insertBold = span.bold;
          inheritColor = span.color;
        }
        continue;
      }
      if (spanStart >= oldSuffix) {
        after.add(span);
        continue;
      }

      final keepStart = (prefix - spanStart).clamp(0, span.text.length);
      final keepEnd = (oldSuffix - spanStart).clamp(0, span.text.length);
      if (keepStart > 0) {
        before.add(RuleTextSpan(
          text: span.text.substring(0, keepStart),
          bold: span.bold,
          color: span.color,
        ));
        insertBold = span.bold;
        inheritColor = span.color;
      } else {
        insertBold ??= span.bold;
        inheritColor ??= span.color;
      }
      if (keepEnd < span.text.length) {
        after.add(RuleTextSpan(
          text: span.text.substring(keepEnd),
          bold: span.bold,
          color: span.color,
        ));
      }
    }

    final next = <RuleTextSpan>[...before];
    if (inserted.isNotEmpty) {
      next.add(RuleTextSpan(
        text: inserted,
        bold: typingBold ?? insertBold ?? false,
        color: hasTypingColor ? insertHex : inheritColor,
      ));
    }
    next.addAll(after);
    return _mergeAdjacent(next);
  }

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    final composing =
        withComposing && value.isComposingRangeValid ? value.composing : null;
    final children = <TextSpan>[];
    var offset = 0;
    for (final span in _spans) {
      if (span.text.isEmpty) continue;
      final color = ruleColorFromHex(span.color);
      final base = (style ?? const TextStyle()).copyWith(
        fontWeight: span.bold ? FontWeight.bold : style?.fontWeight,
        color: color ?? style?.color,
      );
      final start = offset;
      offset += span.text.length;
      // Souligne le mot en cours de composition (clavier prédictif).
      final from = composing == null
          ? 0
          : (composing.start - start).clamp(0, span.text.length);
      final to = composing == null
          ? 0
          : (composing.end - start).clamp(0, span.text.length);
      if (from >= to) {
        children.add(TextSpan(text: span.text, style: base));
        continue;
      }
      if (from > 0) {
        children.add(TextSpan(text: span.text.substring(0, from), style: base));
      }
      children.add(
        TextSpan(
          text: span.text.substring(from, to),
          style: base.copyWith(decoration: TextDecoration.underline),
        ),
      );
      if (to < span.text.length) {
        children.add(TextSpan(text: span.text.substring(to), style: base));
      }
    }
    return TextSpan(style: style, children: children);
  }
}

/// Deux listes de spans identiques (évite les fausses « modifications »).
bool ruleSpansEqual(List<RuleTextSpan> a, List<RuleTextSpan> b) {
  String key(List<RuleTextSpan> spans) => [
        for (final s in spans)
          if (s.text.isNotEmpty) '${s.bold}|${s.color}|${s.text}',
      ].join('\u0000');
  return key(a) == key(b);
}

/// Boutons gras + couleurs, sans feuille modale (le clavier reste ouvert).
class RuleFormatButtons extends StatelessWidget {
  final RichRuleTextController? controller;

  const RuleFormatButtons({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final target = controller;
    return ListenableBuilder(
      listenable: target ?? const AlwaysStoppedAnimation<double>(0),
      builder: (context, _) {
        final bold = target?.isBoldActive ?? false;
        final active = target?.activeColor;
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              tooltip: bold ? 'Gras activé' : 'Gras',
              visualDensity: VisualDensity.compact,
              onPressed: target?.toggleBoldAtSelection,
              style: IconButton.styleFrom(
                backgroundColor:
                    bold ? scheme.primary.withValues(alpha: 0.22) : null,
              ),
              icon: Icon(
                Icons.format_bold,
                size: 20,
                color: bold ? scheme.primary : null,
              ),
            ),
            for (final color in <Color?>[null, ...kRuleTextPalette.skip(1)])
              Semantics(
                button: true,
                label: color == null ? 'Couleur par défaut' : 'Couleur',
                child: InkResponse(
                  onTap: target == null
                      ? null
                      : () => target.applyColorAtSelection(color),
                  radius: 18,
                  child: Padding(
                    padding: const EdgeInsets.all(5),
                    child: Container(
                      width: 22,
                      height: 22,
                      decoration: BoxDecoration(
                        color: color ?? scheme.onSurface,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: active?.toARGB32() == color?.toARGB32()
                              ? scheme.primary
                              : scheme.outlineVariant,
                          width: 2.5,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

/// Affichage lecture seule des spans.
class RichSectionText extends StatelessWidget {
  final List<RuleTextSpan> spans;
  final TextStyle? style;

  const RichSectionText({super.key, required this.spans, this.style});

  @override
  Widget build(BuildContext context) {
    final base = style ?? Theme.of(context).textTheme.bodyMedium;
    return Text.rich(
      TextSpan(
        children: spans.map((s) {
          final color = ruleColorFromHex(s.color);
          return TextSpan(
            text: s.text,
            style: base?.copyWith(
              fontWeight: s.bold ? FontWeight.bold : base.fontWeight,
              color: color ?? base.color,
            ),
          );
        }).toList(),
      ),
    );
  }
}
