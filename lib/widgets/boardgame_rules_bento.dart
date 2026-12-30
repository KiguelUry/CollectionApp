import 'package:flutter/material.dart';
import '../models/collection_item.dart';
import '../models/rule_section.dart';
import '../screens/community_forum_screen.dart';
import '../services/community_rules_service.dart';
import 'detail_bento_tile.dart';
import '../screens/boardgame/personal_rules_editor_screen.dart';
import 'rich_section_text_field.dart';

enum _RulesSub { none, display }

/// Bento « Règles » : perso, affichage, communauté.
class BoardgameRulesBento extends StatefulWidget {
  final CollectionItem item;
  final bool readOnly;
  final bool expanded;
  final VoidCallback onToggle;
  /// Écrit les règles encodées ; lève une erreur si l'écriture échoue.
  final Future<void> Function(String encoded) onSavePersonalRules;

  const BoardgameRulesBento({
    super.key,
    required this.item,
    required this.readOnly,
    required this.expanded,
    required this.onToggle,
    required this.onSavePersonalRules,
  });

  @override
  State<BoardgameRulesBento> createState() => _BoardgameRulesBentoState();
}

class _BoardgameRulesBentoState extends State<BoardgameRulesBento> {
  late List<RuleSection> _sections;
  _RulesSub _sub = _RulesSub.none;
  List<CommunityRuleEntry> _community = [];
  List<CommunityRuleEntry> _pinned = [];

  String get _gameKey => CommunityRulesService.gameKeyFor(
        bggId: widget.item.metadata?['bgg_id']?.toString(),
        title: widget.item.title,
      );

  @override
  void initState() {
    super.initState();
    _sections = RuleBodyCodec.decode(widget.item.personalRules ?? '');
    _loadCommunity();
  }

  @override
  void didUpdateWidget(BoardgameRulesBento oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.item.id != widget.item.id) {
      _sections = RuleBodyCodec.decode(widget.item.personalRules ?? '');
      _sub = _RulesSub.none;
      _loadCommunity();
    } else if (oldWidget.item.personalRules != widget.item.personalRules) {
      _sections = RuleBodyCodec.decode(widget.item.personalRules ?? '');
    }
  }

  Future<void> _loadCommunity() async {
    final svc = CommunityRulesService.instance;
    final list = await svc.forGame(_gameKey);
    final pinned = await svc.pinnedForItem(widget.item.id);
    if (!mounted) return;
    setState(() {
      _community = list;
      _pinned = pinned;
    });
  }

  String get _subtitle {
    final filled = _sections
        .where((s) => s.plainText.trim().isNotEmpty || s.imageUrl != null)
        .length;
    final total = filled + _pinned.length;
    if (total <= 0) return 'Aucune règle';
    final parts = <String>[];
    if (filled > 0) {
      parts.add(
        '$filled perso',
      );
    }
    if (_pinned.isNotEmpty) {
      parts.add(
        '${_pinned.length} affichée${_pinned.length > 1 ? 's' : ''}',
      );
    }
    return parts.join(' · ');
  }

  Future<void> _openEditor() async {
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => PersonalRulesEditorScreen(
          gameTitle: widget.item.title,
          initialSections: _sections,
          onSave: (encoded) async {
            await widget.onSavePersonalRules(encoded);
            if (mounted) {
              setState(() => _sections = RuleBodyCodec.decode(encoded));
            }
          },
        ),
      ),
    );
  }

  void _select(_RulesSub sub) {
    setState(() => _sub = _sub == sub ? _RulesSub.none : sub);
  }

  Future<void> _publishPersonal() async {
    final encoded = RuleBodyCodec.encode(_sections);
    if (RuleBodyCodec.isEmpty(_sections)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Écris d\'abord tes règles perso')),
      );
      return;
    }
    final lang = await _pickLanguage();
    if (lang == null || !mounted) return;
    final entry = await CommunityRulesService.instance.publish(
      gameKey: _gameKey,
      gameTitle: widget.item.title,
      language: lang,
      title: 'Règles de ${widget.item.title}',
      body: encoded,
    );
    await _loadCommunity();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          entry.localOnly
              ? 'Forum en ligne indisponible : gardées sur cet appareil'
              : 'Règles publiées pour la communauté',
        ),
      ),
    );
  }

  Future<String?> _pickLanguage() async {
    return showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const ListTile(
              title: Text('Langue de tes règles'),
              subtitle: Text('Aide les autres à filtrer'),
            ),
            for (final e in const [
              ('fr', 'Français'),
              ('en', 'English'),
              ('nl', 'Nederlands'),
              ('de', 'Deutsch'),
              ('es', 'Español'),
              ('it', 'Italiano'),
            ])
              ListTile(
                title: Text(e.$2),
                onTap: () => Navigator.pop(ctx, e.$1),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final accent = Colors.orange.shade800;

    return DetailBentoTile(
      icon: Icons.menu_book_outlined,
      title: 'Règles',
      subtitle: _subtitle,
      accent: accent,
      expanded: widget.expanded,
      onTap: widget.onToggle,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DetailBentoSubTile(
            icon: Icons.visibility_outlined,
            title: 'Lire',
            subtitle: _pinned.isEmpty
                ? (RuleBodyCodec.isEmpty(_sections)
                    ? 'Perso + règles ajoutées'
                    : 'Ton résumé')
                : '${_pinned.length} règle${_pinned.length > 1 ? 's' : ''} affichée${_pinned.length > 1 ? 's' : ''}',
            accent: accent,
            selected: _sub == _RulesSub.display,
            onTap: () => _select(_RulesSub.display),
          ),
          if (!widget.readOnly) ...[
            const SizedBox(height: 8),
            DetailBentoSubTile(
              icon: Icons.edit_note_outlined,
              title: 'Créer / Modifier mes règles',
              subtitle: RuleBodyCodec.isEmpty(_sections)
                  ? 'Objectif, mise en place, tour…'
                  : 'Éditeur plein écran',
              accent: accent,
              selected: false,
              onTap: _openEditor,
            ),
          ],
          const SizedBox(height: 8),
          DetailBentoSubTile(
            icon: Icons.forum_outlined,
            title: 'Règles de la commu',
            subtitle: _community.isEmpty
                ? 'Publier · liker · filtrer par langue'
                : '${_community.length} publiée${_community.length > 1 ? 's' : ''}',
            accent: accent,
            selected: false,
            onTap: () async {
              await Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => CommunityForumScreen(
                    gameKey: _gameKey,
                    gameTitle: widget.item.title,
                    initialKind: ForumKind.rules,
                    item: widget.item,
                    canAddRules: !widget.readOnly,
                  ),
                ),
              );
              // Règles ajoutées ou publiées depuis le forum.
              if (mounted) await _loadCommunity();
            },
          ),
          if (_sub == _RulesSub.display) ...[
            const SizedBox(height: 14),
            _DisplayBody(
              sections: _sections,
              pinned: _pinned,
              onPublish: widget.readOnly ? null : _publishPersonal,
              onUnpin: (id) async {
                await CommunityRulesService.instance
                    .unpinFromItem(widget.item.id, id);
                await _loadCommunity();
              },
            ),
          ],
        ],
      ),
    );
  }
}

class _DisplayBody extends StatelessWidget {
  final List<RuleSection> sections;
  final List<CommunityRuleEntry> pinned;
  final ValueChanged<String> onUnpin;
  final VoidCallback? onPublish;

  const _DisplayBody({
    required this.sections,
    required this.pinned,
    required this.onUnpin,
    this.onPublish,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final hasPerso = !RuleBodyCodec.isEmpty(sections);
    if (!hasPerso && pinned.isEmpty) {
      return Text(
        'Aucune règle à afficher. Crée ton résumé ou ajoute une règle commu.',
        style: TextStyle(color: scheme.onSurfaceVariant),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (hasPerso) ...[
          Row(
            children: [
              Icon(Icons.person_outline, size: 16, color: scheme.primary),
              const SizedBox(width: 6),
              Text(
                'Mes règles',
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: scheme.primary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          _ReadOnlySections(sections: sections),
          if (onPublish != null)
            OutlinedButton.icon(
              onPressed: onPublish,
              icon: const Icon(Icons.public, size: 18),
              label: const Text('Publier pour la communauté'),
            ),
        ],
        for (final e in pinned) ...[
          const SizedBox(height: 12),
          Row(
            children: [
              Chip(
                label: const Text('Commu'),
                visualDensity: VisualDensity.compact,
                labelStyle: const TextStyle(fontSize: 11),
                padding: EdgeInsets.zero,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  e.authorName,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
              IconButton(
                tooltip: 'Retirer',
                icon: const Icon(Icons.close, size: 18),
                onPressed: () => onUnpin(e.id),
              ),
            ],
          ),
          _ReadOnlySections(sections: RuleBodyCodec.decode(e.body)),
        ],
      ],
    );
  }
}

class _ReadOnlySections extends StatelessWidget {
  final List<RuleSection> sections;

  const _ReadOnlySections({required this.sections});

  @override
  Widget build(BuildContext context) {
    if (RuleBodyCodec.isEmpty(sections)) {
      return Text(
        'Aucune règle personnelle.',
        style: TextStyle(
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final s in sections)
          if (s.plainText.trim().isNotEmpty || s.imageUrl != null) ...[
            Text(
              s.displayTitle,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 4),
            RichSectionText(spans: s.spans),
            if (s.imageUrl != null) ...[
              const SizedBox(height: 8),
              Image.network(
                s.imageUrl!,
                errorBuilder: (context, error, stackTrace) =>
                    const Icon(Icons.broken_image_outlined),
              ),
            ],
            const SizedBox(height: 12),
          ],
      ],
    );
  }
}
