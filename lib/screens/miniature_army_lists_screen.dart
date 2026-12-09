import 'package:flutter/material.dart';

import '../models/collection_category.dart';
import '../models/miniature_system.dart';
import '../models/user_list.dart';
import '../services/user_list_service.dart';
import '../utils/army_list_metadata.dart';
import '../utils/platform_input.dart';
import '../widgets/app_app_bar.dart';
import 'miniature_army_detail_screen.dart';

/// Hub des listes d’armée Warhammer / miniatures.
class MiniatureArmyListsScreen extends StatefulWidget {
  const MiniatureArmyListsScreen({super.key});

  @override
  State<MiniatureArmyListsScreen> createState() =>
      _MiniatureArmyListsScreenState();
}

class _MiniatureArmyListsScreenState extends State<MiniatureArmyListsScreen> {
  final _service = UserListService();
  bool _loading = true;
  List<UserListWithItems> _lists = [];

  Color get _accent => CollectionCategory.miniature.color;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final lists = await _service.fetchArmyLists();
      if (!mounted) return;
      setState(() {
        _lists = lists;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$e')),
      );
    }
  }

  Future<void> _createArmy() async {
    final nameCtrl = TextEditingController();
    final factionCtrl = TextEditingController();
    final pointsCtrl = TextEditingController(text: '2000');
    var system = MiniatureSystem.wh40k;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('Nouvelle liste d’armée'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameCtrl,
                  autofocus: kSafeAutofocus,
                  decoration: const InputDecoration(
                    labelText: 'Nom',
                    hintText: 'Orks 2k, Stormcast tournoi…',
                  ),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<MiniatureSystem>(
                  initialValue: system,
                  decoration: const InputDecoration(labelText: 'Univers'),
                  items: MiniatureSystem.values
                      .map(
                        (s) => DropdownMenuItem(
                          value: s,
                          child: Text(s.label),
                        ),
                      )
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setLocal(() => system = v);
                  },
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: factionCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Faction (optionnel)',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: pointsCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Limite de points',
                    hintText: '2000',
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Annuler'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Créer'),
            ),
          ],
        ),
      ),
    );

    final name = nameCtrl.text.trim();
    final faction = factionCtrl.text.trim();
    final limit = int.tryParse(pointsCtrl.text.trim());
    nameCtrl.dispose();
    factionCtrl.dispose();
    pointsCtrl.dispose();

    if (ok != true || !mounted || name.isEmpty) return;

    try {
      final created = await _service.create(
        name: name,
        colorHex:
            '#${system.color.toARGB32().toRadixString(16).substring(2).toUpperCase()}',
        iconKey: 'military_tech',
        metadata: armyListMetadata(
          system: system,
          faction: faction.isEmpty ? null : faction,
          pointsLimit: limit,
        ),
      );
      if (!mounted) return;
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => MiniatureArmyDetailScreen(listId: created.id),
        ),
      );
      await _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Création impossible : $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: const AppAppBar(title: 'Listes d’armée'),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _createArmy,
        backgroundColor: _accent,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: const Text('Nouvelle'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: _lists.isEmpty
                  ? ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      children: [
                        const SizedBox(height: 80),
                        Icon(Icons.military_tech_outlined,
                            size: 48, color: _accent),
                        const SizedBox(height: 12),
                        Text(
                          'Aucune liste d’armée.\nCrée-en une pour composer ta force et suivre les points.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: scheme.onSurfaceVariant),
                        ),
                      ],
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(12, 12, 12, 88),
                      itemCount: _lists.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 8),
                      itemBuilder: (ctx, i) {
                        final bundle = _lists[i];
                        final list = bundle.list;
                        final system = armySystemFromList(list);
                        final faction = armyFactionFromList(list);
                        return ListTile(
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                            side: BorderSide(color: scheme.outlineVariant),
                          ),
                          leading: CircleAvatar(
                            backgroundColor: system.color.withValues(alpha: 0.15),
                            child: Icon(system.icon, color: system.color),
                          ),
                          title: Text(
                            list.name,
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          subtitle: Text(
                            [
                              system.shortLabel,
                              ?faction,
                              armyPointsLabel(list, bundle.items),
                              '${bundle.itemCount} unité${bundle.itemCount > 1 ? 's' : ''}',
                            ].join(' · '),
                          ),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () async {
                            await Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => MiniatureArmyDetailScreen(
                                  listId: list.id,
                                ),
                              ),
                            );
                            await _load();
                          },
                        );
                      },
                    ),
            ),
    );
  }
}
