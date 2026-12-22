import 'package:flutter/material.dart';
import '../utils/platform_input.dart';
import '../models/app_notification.dart';
import '../models/collection_group.dart';
import '../services/friend_service.dart';
import '../services/group_service.dart';
import '../services/notification_service.dart';
import '../theme/paloma_surface.dart';
import '../utils/supabase_ready.dart';
import '../widgets/app_app_bar.dart';
import '../widgets/centered_scroll_page.dart';
import '../widgets/friend_picker_dialog.dart';
import '../widgets/group_badge.dart';
import '../widgets/households_sheet.dart';
import '../widgets/profile_avatar.dart';
import '../widgets/group_members_sheet.dart';
import 'group_detail_screen.dart';
import 'group_edit_screen.dart';

class GroupsScreen extends StatefulWidget {
  const GroupsScreen({super.key});

  @override
  State<GroupsScreen> createState() => _GroupsScreenState();
}

class _GroupsScreenState extends State<GroupsScreen> {
  GroupService? _groupService;
  FriendService? _friendService;
  List<CollectionGroup> _groups = [];
  bool _loading = true;

  GroupService get _groupsApi => _groupService ??= GroupService();
  FriendService get _friendsApi => _friendService ??= FriendService();

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    if (!supabaseClientReady) {
      _groups = [];
      if (mounted) setState(() => _loading = false);
      return;
    }
    try {
      _groups = await _groupsApi.fetchMyGroups();
    } catch (_) {
      _groups = [];
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _createGroup() async {
    final controller = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Nouveau groupe'),
        content: TextField(
          controller: controller,
          autofocus: kSafeAutofocus,
          decoration: const InputDecoration(
            labelText: 'Nom du groupe',
            hintText: 'Famille, colocs, club…',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, controller.text.trim()),
            child: const Text('Créer'),
          ),
        ],
      ),
    );
    if (name == null || name.isEmpty) return;
    try {
      final group = await _groupsApi.createGroup(name);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Groupe « ${group.name} » créé')),
      );
      await _openEdit(group);
      await _load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Impossible de créer le groupe : $e')),
        );
      }
    }
  }

  Future<void> _openEdit(CollectionGroup group) async {
    final updated = await Navigator.push<CollectionGroup>(
      context,
      MaterialPageRoute(
        builder: (ctx) => GroupEditScreen(group: group),
      ),
    );
    if (updated != null && mounted) await _load();
  }

  Future<void> _addFriendToGroup(CollectionGroup group) async {
    final friends = await _friendsApi.fetchFriends();
    if (!mounted) return;
    if (friends.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Ajoute d\'abord des amis')),
      );
      return;
    }

    final picked = await showFriendPickerDialog(
      context: context,
      friends: friends,
    );
    if (picked == null) return;
    final friend = friends.firstWhere(
      (f) => f['profile_id'] == picked,
      orElse: () => const {},
    );
    final name = friend['username'] as String? ?? 'ton ami';
    try {
      await NotificationService.instance.send(
        recipientId: picked,
        type: AppNotificationType.groupInvite,
        dedupeKey: 'group:${group.id}',
        replaceExisting: true,
        payload: {'group_id': group.id, 'group_name': group.name},
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Invitation envoyée à $name')),
        );
      }
    } catch (_) {
      // Migration notifications absente : ajout direct comme avant.
      await _groupsApi.addMember(group.id, picked);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Membre ajouté au groupe')),
        );
      }
    }
  }

  Future<void> _confirmDeleteGroup(CollectionGroup group) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Supprimer le groupe ?'),
        content: Text(
          '« ${group.name} » sera supprimé. Les objets partagés '
          'resteront dans les collections mais ne seront plus liés à ce groupe.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Supprimer'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;

    try {
      await _groupsApi.deleteGroup(group.id);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Groupe « ${group.name} » supprimé')),
        );
        await _load();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('$e')),
        );
      }
    }
  }

  Future<void> _openGroup(CollectionGroup group) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (ctx) => GroupDetailScreen(group: group),
      ),
    );
    if (mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    // L'activité vit dans Social (FriendsScreen) : ici, gestion des groupes.
    return Scaffold(
      backgroundColor: Theme.of(context).brightness == Brightness.dark
          ? PalomaSurface.scaffold
          : null,
      appBar: AppAppBar(
        title: 'Gérer mes groupes',
        actions: [
          IconButton(
            icon: const Icon(Icons.home_outlined),
            tooltip: 'Foyers & lieux liés',
            onPressed: () => showHouseholdsSheet(context),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _createGroup,
        icon: const Icon(Icons.group_add_rounded),
        label: const Text('Groupe'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _groups.isEmpty
              ? _buildEmpty()
              : RefreshIndicator(
                  onRefresh: _load,
                  child: CenteredScrollPage(
                    padding: const EdgeInsets.fromLTRB(14, 14, 14, 88),
                    children: [
                      for (final group in _groups) _buildGroupCard(group),
                    ],
                  ),
                ),
    );
  }

  Widget _buildEmpty() {
    final scheme = Theme.of(context).colorScheme;
    return CenteredScrollPage(
      children: [
        const SizedBox(height: 56),
        Icon(Icons.groups_rounded, size: 72, color: scheme.onSurfaceVariant),
        const SizedBox(height: 16),
        const Text(
          'Collection à plusieurs',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 8),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 32),
          child: Text(
            'Crée un groupe « Famille » ou « Club jeux » pour partager '
            'des objets et voir qui possède quoi.',
            textAlign: TextAlign.center,
            style: TextStyle(color: scheme.onSurfaceVariant, height: 1.35),
          ),
        ),
        const SizedBox(height: 24),
        Center(
          child: FilledButton.icon(
            onPressed: _createGroup,
            icon: const Icon(Icons.group_add),
            label: const Text('Créer un groupe'),
          ),
        ),
      ],
    );
  }

  Widget _buildGroupCard(CollectionGroup group) {
    final canEdit = _groupsApi.canEdit(group);
    final accent = ProfileAvatar.colorFromHex(group.accentColor);

    final dark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => _openGroup(group),
          borderRadius: BorderRadius.circular(PalomaSurface.radius),
          child: Ink(
            decoration: PalomaSurface.card(
              color: dark
                  ? PalomaSurface.fill
                  : Theme.of(context).colorScheme.surface,
            ),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      GroupBadge.fromGroup(
                        name: group.name,
                        avatarUrl: group.avatarUrl,
                        accentColor: group.accentColor,
                        iconKey: group.iconKey,
                        radius: 28,
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              group.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 17,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              canEdit
                                  ? 'Tu es créateur · collection partagée'
                                  : 'Membre · collection partagée',
                              style: TextStyle(
                                fontSize: 12,
                                color: accent.withValues(alpha: 0.95),
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (canEdit)
                        PopupMenuButton<String>(
                          icon: Icon(Icons.more_vert, color: accent),
                          onSelected: (value) {
                            switch (value) {
                              case 'members':
                                showGroupMembersSheet(
                                  context,
                                  groupId: group.id,
                                  groupName: group.name,
                                );
                              case 'edit':
                                _openEdit(group);
                              case 'delete':
                                _confirmDeleteGroup(group);
                            }
                          },
                          itemBuilder: (ctx) => const [
                            PopupMenuItem(
                              value: 'members',
                              child: Text('Membres'),
                            ),
                            PopupMenuItem(
                              value: 'edit',
                              child: Text('Personnaliser'),
                            ),
                            PopupMenuItem(
                              value: 'delete',
                              child: Text(
                                'Supprimer',
                                style: TextStyle(color: Colors.red),
                              ),
                            ),
                          ],
                        )
                      else
                        IconButton(
                          icon: Icon(Icons.people_outline, color: accent),
                          tooltip: 'Membres',
                          onPressed: () => showGroupMembersSheet(
                            context,
                            groupId: group.id,
                            groupName: group.name,
                          ),
                        ),
                    ],
                  ),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: () => _addFriendToGroup(group),
                      icon: Icon(Icons.person_add_alt_1, color: accent),
                      label: const Text('Inviter'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
