import 'package:flutter/material.dart';

import '../models/app_notification.dart';
import '../models/collection_item.dart';
import '../services/loan_service.dart';
import '../services/notification_service.dart';
import '../utils/notification_grouping.dart';
import '../widgets/app_app_bar.dart';
import '../widgets/bgg_network_image.dart';
import 'item_detail_screen.dart';
import 'loan_request_screen.dart';

/// Prêts en cours + demandes d'emprunt en attente.
class LoansScreen extends StatefulWidget {
  /// Si true, pas de [Scaffold]/[AppBar] (corps seul pour [LoansAndTradesScreen]).
  final bool embedded;

  const LoansScreen({super.key, this.embedded = false});

  @override
  State<LoansScreen> createState() => _LoansScreenState();
}

class _LoansScreenState extends State<LoansScreen>
    with SingleTickerProviderStateMixin {
  final _loanService = LoanService();
  late final TabController _tabs;
  List<CollectionItem> _loans = [];
  List<AppNotification> _requests = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 2, vsync: this);
    NotificationService.instance.attach();
    NotificationService.instance.addListener(_onNotifs);
    _load();
  }

  @override
  void dispose() {
    NotificationService.instance.removeListener(_onNotifs);
    NotificationService.instance.detach();
    _tabs.dispose();
    super.dispose();
  }

  void _onNotifs() {
    if (!mounted) return;
    setState(() {
      _requests = NotificationService.instance.pendingBorrowRequests();
    });
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      await NotificationService.instance.refresh(force: true);
      _loans = await _loanService.fetchActiveLoans();
      _requests = NotificationService.instance.pendingBorrowRequests();
    } catch (_) {
      _loans = [];
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _returnLoan(CollectionItem item) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Objet rendu ?'),
        content: Text(
          '« ${item.title} » n\'est plus chez ${item.loaneeDisplayName} ?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Marquer rendu'),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return;

    try {
      await _loanService.returnItem(item.id);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Prêt clôturé')),
        );
        _load();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erreur : $e')),
        );
      }
    }
  }

  Future<void> _acceptRequest(AppNotification n) async {
    try {
      final msg = await NotificationService.instance.accept(n);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
      await _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Erreur : $e')),
      );
    }
  }

  Future<void> _declineRequest(AppNotification n) async {
    try {
      final msg = await NotificationService.instance.decline(n);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
      await _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Erreur : $e')),
      );
    }
  }

  String _formatLoanDate(CollectionItem item) {
    final at = item.loanedAt;
    if (at == null) return '';
    final d = at.toLocal();
    final days = DateTime.now().difference(at).inDays;
    final dateStr =
        '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';
    if (days < 1) return 'depuis aujourd\'hui';
    if (days == 1) return 'depuis hier';
    return 'depuis $days j · $dateStr';
  }

  static const _recoverAfterDays = 14;

  int _loanDays(CollectionItem item) {
    final at = item.loanedAt;
    if (at == null) return 0;
    return DateTime.now().difference(at).inDays;
  }

  bool _needsRecover(CollectionItem item) =>
      _loanDays(item) >= _recoverAfterDays;

  Color? _loanAccent(CollectionItem item) {
    final days = _loanDays(item);
    if (days >= 30) return Colors.red.shade700;
    if (days >= _recoverAfterDays) return Colors.orange.shade800;
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final pending = _requests.length;
    final tabBar = TabBar(
      controller: _tabs,
      tabs: [
        const Tab(text: 'En cours'),
        Tab(
          child: Badge(
            isLabelVisible: pending > 0,
            label: Text('$pending'),
            child: const Padding(
              padding: EdgeInsets.symmetric(horizontal: 8),
              child: Text('Demandes'),
            ),
          ),
        ),
      ],
    );
    final body = _loading
        ? const Center(child: CircularProgressIndicator())
        : TabBarView(
            controller: _tabs,
            children: [
              _buildLoansTab(),
              _buildRequestsTab(),
            ],
          );

    if (widget.embedded) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Material(
            color: Theme.of(context).colorScheme.surface,
            child: tabBar,
          ),
          Expanded(child: body),
        ],
      );
    }

    return Scaffold(
      appBar: AppAppBar(
        title: 'Mes prêts',
        bottom: tabBar,
      ),
      body: body,
    );
  }

  Widget _buildLoansTab() {
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(12),
        itemCount: _loans.isEmpty ? 2 : _loans.length + 1,
        itemBuilder: (context, index) {
          if (index == 0) return _buildBorrowEntry();
          if (_loans.isEmpty) return _buildEmptyLoans();
          final item = _loans[index - 1];
          final loanAccent = _loanAccent(item);
          final recover = _needsRecover(item);
          return Card(
            color: loanAccent?.withValues(alpha: 0.06),
            child: ListTile(
              leading: ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: SizedBox(
                  width: 48,
                  height: 48,
                  child: item.imageUrl != null
                      ? BggNetworkImage(url: item.imageUrl!)
                      : ColoredBox(
                          color: item.category.color.withValues(alpha: 0.15),
                          child: Icon(
                            item.category.icon,
                            color: item.category.color,
                          ),
                        ),
                ),
              ),
              title: Row(
                children: [
                  Expanded(
                    child: Text(
                      item.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (recover) ...[
                    const SizedBox(width: 8),
                    Chip(
                      visualDensity: VisualDensity.compact,
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      padding: EdgeInsets.zero,
                      labelPadding: const EdgeInsets.symmetric(horizontal: 8),
                      side: BorderSide.none,
                      backgroundColor:
                          (loanAccent ?? Colors.orange).withValues(alpha: 0.18),
                      label: Text(
                        'À récupérer',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: loanAccent ?? Colors.orange.shade800,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              subtitle: Text(
                [
                  '→ ${item.loaneeDisplayName}',
                  item.category.label,
                  _formatLoanDate(item),
                ].where((s) => s.isNotEmpty).join(' · '),
                style: loanAccent != null
                    ? TextStyle(
                        color: loanAccent,
                        fontWeight: FontWeight.w600,
                      )
                    : null,
              ),
              isThreeLine: true,
              trailing: IconButton(
                icon: const Icon(Icons.undo),
                tooltip: 'Marquer comme rendu',
                onPressed: () => _returnLoan(item),
              ),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (ctx) => ItemDetailScreen(item: item),
                ),
              ).then((_) => _load()),
            ),
          );
        },
      ),
    );
  }

  Widget _buildRequestsTab() {
    if (_requests.isEmpty) {
      return RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            SizedBox(height: MediaQuery.sizeOf(context).height * 0.2),
            Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.inbox_outlined,
                      size: 64,
                      color: Colors.grey.shade400,
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'Aucune demande de prêt',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Quand un ami demande à emprunter un de tes objets, '
                      'ça apparaît ici (et dans Échos / notifications).',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.grey.shade600),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.separated(
        padding: const EdgeInsets.all(12),
        itemCount: _requests.length,
        separatorBuilder: (_, _) => const SizedBox(height: 8),
        itemBuilder: (context, i) {
          final n = _requests[i];
          final title =
              n.payload['item_title']?.toString().trim() ?? 'Objet';
          final image = n.payload['image_url']?.toString();
          final note = n.payload['message']?.toString().trim();
          return Card(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: SizedBox(
                          width: 48,
                          height: 48,
                          child: image != null && image.isNotEmpty
                              ? BggNetworkImage(url: image)
                              : ColoredBox(
                                  color: Colors.teal.withValues(alpha: 0.15),
                                  child: const Icon(Icons.handshake_outlined),
                                ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              notificationTitle(n),
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            if (note != null && note.isNotEmpty)
                              Text(
                                note,
                                style: TextStyle(
                                  color: Colors.grey.shade600,
                                  fontSize: 13,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      TextButton(
                        onPressed: () => _declineRequest(n),
                        child: const Text('Refuser'),
                      ),
                      const Spacer(),
                      FilledButton.icon(
                        onPressed: () => _acceptRequest(n),
                        icon: const Icon(Icons.handshake, size: 18),
                        label: Text('Prêter « $title »'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildBorrowEntry() {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      color: scheme.primaryContainer.withValues(alpha: 0.45),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Demander un prêt',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 6),
            Text(
              'Pars d\'un ami et parcours sa collection, ou cherche un objet '
              'pour voir quels amis l\'ont déjà.',
              style: TextStyle(color: scheme.onSurfaceVariant),
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const LoanRequestScreen()),
              ),
              icon: const Icon(Icons.handshake_outlined),
              label: const Text('Chercher un objet à emprunter'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyLoans() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.handshake_outlined,
              size: 64,
              color: Colors.grey.shade400,
            ),
            const SizedBox(height: 16),
            const Text(
              'Aucun prêt en cours',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Text(
              'Prête depuis une fiche, ou accepte une demande dans l\'onglet '
              'Demandes.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.grey.shade600),
            ),
          ],
        ),
      ),
    );
  }
}
