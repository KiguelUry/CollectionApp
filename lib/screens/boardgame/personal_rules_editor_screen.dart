import 'dart:async';

import 'package:flutter/material.dart';

import '../../models/rule_section.dart';
import '../../widgets/modular_rule_editor.dart';
import '../../widgets/rich_section_text_field.dart';

/// Édition plein écran des règles perso d'un jeu, avec auto-sauvegarde.
class PersonalRulesEditorScreen extends StatefulWidget {
  final String gameTitle;
  final List<RuleSection> initialSections;

  /// Reçoit le corps encodé (`''` si tout est vide). Doit lever en cas d'échec.
  final Future<void> Function(String encoded) onSave;

  static const autoSaveDelay = Duration(milliseconds: 800);

  const PersonalRulesEditorScreen({
    super.key,
    required this.gameTitle,
    required this.initialSections,
    required this.onSave,
  });

  @override
  State<PersonalRulesEditorScreen> createState() =>
      _PersonalRulesEditorScreenState();
}

/// Section en cours d'édition. Les contrôleurs vivent avec l'écran : le
/// défilement ou le réordonnancement ne les recréent jamais.
class _Draft {
  RuleSection section;
  final RichRuleTextController controller;
  final FocusNode focus = FocusNode();
  bool expanded;

  _Draft(this.section, {this.expanded = false})
      : controller = RichRuleTextController.fromSpans(section.spans);

  RuleSection get current => section.copyWith(spans: controller.toSpans());

  void dispose() {
    controller.dispose();
    focus.dispose();
  }
}

class _PersonalRulesEditorScreenState extends State<PersonalRulesEditorScreen>
    with WidgetsBindingObserver {
  final List<_Draft> _drafts = [];
  _Draft? _active;
  Timer? _timer;
  Future<void>? _writing;
  late String _saved;

  /// Dernier contenu, figé à la fermeture (contrôleurs ensuite détruits).
  String? _closing;
  bool _dirty = false;
  bool _abandoned = false;
  bool _failed = false;
  bool _preview = false;
  bool _uploading = false;
  int _seq = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final initial = widget.initialSections.isEmpty
        ? [
            for (final kind in const [
              RuleSectionKind.objective,
              RuleSectionKind.setup,
              RuleSectionKind.summary,
            ])
              RuleSection(id: _newId(), kind: kind),
          ]
        : widget.initialSections;
    for (final section in initial) {
      _addDraft(section, expanded: _drafts.isEmpty);
    }
    _active = _drafts.first;
    _saved = _encode();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    // Dernier filet : écran retiré sans passer par le retour.
    if (!_abandoned && (_dirty || _writing != null)) {
      _closing ??= _encode();
      unawaited(_flush());
    }
    _timer?.cancel();
    for (final draft in _drafts) {
      draft.dispose();
    }
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // PWA mise en arrière-plan : le navigateur peut la tuer sans préavis.
    if (state != AppLifecycleState.resumed && _dirty) unawaited(_flush());
  }

  String _newId() => 'sec_${DateTime.now().microsecondsSinceEpoch}_${_seq++}';

  void _addDraft(RuleSection section, {bool expanded = false}) {
    final draft = _Draft(section, expanded: expanded);
    draft.controller.addListener(_onEdited);
    draft.focus.addListener(() {
      if (draft.focus.hasFocus && mounted) setState(() => _active = draft);
    });
    _drafts.add(draft);
  }

  String _encode() {
    final sections = [for (final draft in _drafts) draft.current];
    return RuleBodyCodec.isEmpty(sections)
        ? ''
        : RuleBodyCodec.encode(sections);
  }

  /// Toute frappe, mise en forme ou changement de structure passe ici.
  void _onEdited() {
    final dirty = _encode() != _saved;
    _timer?.cancel();
    if (dirty) {
      _timer = Timer(PersonalRulesEditorScreen.autoSaveDelay, _flush);
    }
    if (dirty != _dirty && mounted) setState(() => _dirty = dirty);
  }

  /// Écrit jusqu'à être à jour ; une seule écriture à la fois.
  Future<void> _flush() {
    _timer?.cancel();
    return _writing ??= _write().whenComplete(() => _writing = null);
  }

  Future<void> _write() async {
    // Instantané pris avant tout await : reste valable après `dispose`.
    var next = _closing ?? _encode();
    while (next != _saved) {
      try {
        await widget.onSave(next);
      } catch (_) {
        if (mounted) setState(() => _failed = true);
        return;
      }
      _saved = next;
      if (!mounted && _closing == null) return;
      next = _closing ?? _encode();
    }
    if (!mounted) return;
    setState(() {
      _dirty = false;
      _failed = false;
    });
  }

  Future<void> _saveNow() async {
    await _flush();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          _dirty
              ? 'Échec de l\'enregistrement. Vérifie ta connexion.'
              : 'Règles enregistrées',
        ),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  Future<void> _leave() async {
    await _flush();
    if (!mounted) return;
    if (!_dirty) {
      Navigator.pop(context);
      return;
    }
    final quit = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Enregistrement impossible'),
        content: const Text(
          'Tes dernières modifications seront perdues si tu quittes.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Quitter sans enregistrer'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Rester'),
          ),
        ],
      ),
    );
    if (quit != true || !mounted) return;
    // Abandon assumé : `dispose` ne doit pas réécrire.
    _timer?.cancel();
    _abandoned = true;
    Navigator.pop(context);
  }

  Future<void> _addSection(RuleSectionKind kind) async {
    String? title;
    if (kind == RuleSectionKind.other) {
      title = await askRuleSectionTitle(context);
      if (title == null || !mounted) return;
    }
    setState(() {
      _addDraft(
        RuleSection(id: _newId(), kind: kind, customTitle: title),
        expanded: true,
      );
      _active = _drafts.last;
    });
    _onEdited();
  }

  Future<void> _removeSection(_Draft draft) async {
    final filled = draft.current.plainText.trim().isNotEmpty ||
        draft.section.imageUrl != null;
    if (filled) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('Supprimer « ${draft.section.displayTitle} » ?'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Annuler'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Supprimer'),
            ),
          ],
        ),
      );
      if (ok != true || !mounted) return;
    }
    setState(() {
      _drafts.remove(draft);
      if (_active == draft) _active = _drafts.firstOrNull;
    });
    // Après le démontage du champ qui utilise encore le contrôleur.
    WidgetsBinding.instance.addPostFrameCallback((_) => draft.dispose());
    _onEdited();
  }

  Future<void> _pickImage(_Draft draft) async {
    setState(() => _uploading = true);
    String? url;
    try {
      url = await pickAndUploadRuleImage(draft.section.id);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Impossible d\'envoyer l\'image.')),
        );
      }
    }
    if (!mounted) return;
    setState(() {
      _uploading = false;
      if (url != null) {
        draft.section = draft.section.copyWith(imageUrl: url);
        draft.expanded = true;
      }
    });
    _onEdited();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_dirty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _leave();
      },
      child: Scaffold(
        appBar: AppBar(
          titleSpacing: 0,
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.gameTitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 16),
              ),
              _status(context),
            ],
          ),
          actions: [
            IconButton(
              tooltip: _preview ? 'Modifier' : 'Aperçu',
              icon: Icon(
                _preview ? Icons.edit_outlined : Icons.visibility_outlined,
              ),
              onPressed: () {
                FocusManager.instance.primaryFocus?.unfocus();
                setState(() => _preview = !_preview);
              },
            ),
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: FilledButton(
                onPressed: _saveNow,
                child: const Text('Enregistrer'),
              ),
            ),
          ],
        ),
        body: SafeArea(
          child: _preview
              ? _previewBody(context)
              : Column(
                  children: [
                    Expanded(child: _editorBody(context)),
                    _toolbar(context),
                  ],
                ),
        ),
      ),
    );
  }

  Widget _status(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final (label, color) = _dirty
        ? (
            'Modifications non enregistrées',
            _failed ? scheme.error : Colors.orange.shade700,
          )
        : ('Enregistré', scheme.onSurfaceVariant);
    return Text(
      label,
      key: const ValueKey('rules_save_status'),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(fontSize: 12, color: color),
    );
  }

  Widget _editorBody(BuildContext context) {
    final used = {for (final d in _drafts) d.section.kind};
    final available = RuleSectionKind.values
        .where((k) => k == RuleSectionKind.other || !used.contains(k))
        .toList();
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 820),
        child: ReorderableListView.builder(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
          buildDefaultDragHandles: false,
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.manual,
          itemCount: _drafts.length,
          onReorderItem: (oldIndex, newIndex) {
            setState(() {
              _drafts.insert(newIndex, _drafts.removeAt(oldIndex));
            });
            _onEdited();
          },
          itemBuilder: (context, index) => _sectionCard(context, index),
          footer: Align(
            alignment: Alignment.centerLeft,
            child: PopupMenuButton<RuleSectionKind>(
              tooltip: 'Ajouter une section',
              onSelected: _addSection,
              itemBuilder: (_) => [
                for (final kind in available)
                  PopupMenuItem(value: kind, child: Text(kind.label)),
              ],
              child: const Padding(
                padding: EdgeInsets.all(10),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.add_circle_outline),
                    SizedBox(width: 8),
                    Text('Ajouter une section'),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _sectionCard(BuildContext context, int index) {
    final draft = _drafts[index];
    final scheme = Theme.of(context).colorScheme;
    final imageUrl = draft.section.imageUrl;
    return Card(
      key: ValueKey(draft.section.id),
      margin: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: () => setState(() {
              draft.expanded = !draft.expanded;
              _active = draft;
            }),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Row(
                children: [
                  ReorderableDragStartListener(
                    index: index,
                    child: const Padding(
                      padding: EdgeInsets.all(10),
                      child: Icon(Icons.drag_handle, size: 20),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      draft.section.displayTitle,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                  Icon(draft.expanded ? Icons.expand_less : Icons.expand_more),
                  IconButton(
                    tooltip: 'Supprimer la section',
                    onPressed: _drafts.length > 1
                        ? () => _removeSection(draft)
                        : null,
                    icon: const Icon(Icons.close, size: 18),
                  ),
                ],
              ),
            ),
          ),
          if (draft.expanded)
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    key: ValueKey('rules_field_${draft.section.id}'),
                    controller: draft.controller,
                    focusNode: draft.focus,
                    minLines: 8,
                    maxLines: null,
                    keyboardType: TextInputType.multiline,
                    textCapitalization: TextCapitalization.sentences,
                    scrollPadding: const EdgeInsets.all(72),
                    decoration: InputDecoration(
                      border: const OutlineInputBorder(),
                      hintText: 'Écris à ta sauce…',
                      fillColor: scheme.surface,
                      filled: true,
                    ),
                  ),
                  if (imageUrl != null) ...[
                    const SizedBox(height: 8),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: Image.network(
                        imageUrl,
                        height: 180,
                        fit: BoxFit.cover,
                        errorBuilder: (context, error, stackTrace) =>
                            const Icon(Icons.broken_image_outlined),
                      ),
                    ),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        onPressed: () {
                          setState(
                            () => draft.section =
                                draft.section.copyWith(clearImage: true),
                          );
                          _onEdited();
                        },
                        icon: const Icon(Icons.delete_outline, size: 18),
                        label: const Text('Retirer l\'image'),
                      ),
                    ),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }

  /// Posée en bas du corps : le clavier virtuel la remonte avec lui.
  Widget _toolbar(BuildContext context) {
    final active = _active;
    final target = active != null && active.expanded ? active : null;
    return TextFieldTapRegion(
      child: Material(
        key: const ValueKey('rules_toolbar'),
        color: Theme.of(context).colorScheme.surfaceContainerHigh,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
          child: Row(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: RuleFormatButtons(controller: target?.controller),
                ),
              ),
              TextButton.icon(
                onPressed: target == null || _uploading
                    ? null
                    : () => _pickImage(target),
                icon: _uploading
                    ? const SizedBox.square(
                        dimension: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.add_photo_alternate_outlined, size: 20),
                label: const Text('Image'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _previewBody(BuildContext context) {
    final sections = [for (final draft in _drafts) draft.current]
        .where((s) => s.plainText.trim().isNotEmpty || s.imageUrl != null)
        .toList();
    if (sections.isEmpty) {
      return const Center(child: Text('Rien à afficher pour le moment.'));
    }
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 820),
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            for (final section in sections) ...[
              Text(
                section.displayTitle,
                style: Theme.of(context)
                    .textTheme
                    .titleMedium
                    ?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 6),
              RichSectionText(spans: section.spans),
              if (section.imageUrl != null) ...[
                const SizedBox(height: 8),
                Image.network(
                  section.imageUrl!,
                  errorBuilder: (context, error, stackTrace) =>
                      const Icon(Icons.broken_image_outlined),
                ),
              ],
              const SizedBox(height: 20),
            ],
          ],
        ),
      ),
    );
  }
}
