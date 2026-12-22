import 'package:flutter/material.dart';

import '../models/app_notification.dart';
import '../models/collection_item.dart';
import '../services/loan_service.dart';
import '../services/notification_service.dart';
import '../utils/notification_grouping.dart';
import '../theme/paloma_surface.dart';
import '../utils/supabase_ready.dart';
import '../widgets/app_app_bar.dart';
import '../widgets/bgg_network_image.dart';
import '../widgets/centered_scroll_page.dart';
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
  LoanService? _loanService;
  late final TabController _tabs;
  List<CollectionItem> _loans = [];
  List<AppNotification> _requests = [];
  bool _loading = true;
  var _notifsAttached = false;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 2, vsync: this);
    if (supabaseClientReady) {
      NotificationService.instance.attach();
      NotificationService.instance.addListener(_onNotifs);
      _notifsAttached = true;
    }
    _load();
  }

  @override
  void dispose() {
    if (_notifsAttached) {
      NotificationService.instance.removeListener(_onNotifs);
      NotificationService.instance.detach();
    }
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
    if (!supabaseClientReady) {
      _loans = [];
      _requests = [];
      if (mounted) setState(() => _loading = false);
      return;
    }
    try {
      _loanService ??= LoanService();
      await NotificationService.instance.refresh(force: true);
      _loans = await _loanService!.fetchActiveLoans();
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
      await (_loanService ?? LoanService()).returnItem(item.id);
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
            color: Theme.of(context).brightness == Brightness.dark
                ? PalomaSurface.fill
                : Theme.of(context).colorScheme.surface,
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
      child: CenteredScrollPage(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 32),
        children: [
          _buildBorrowEntry(),
          if (_loans.isEmpty)
            _buildEmptyLoans()
          else
            for (final item in _loans) _buildLoanCard(item),
        ],
      ),
    );
  }

  Widget _buildLoanCard(CollectionItem item) {
    final loanAccent = _loanAccent(item);
    final recover = _needsRecover(item);
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(PalomaSurface.radius),
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (ctx) => ItemDetailScreen(item: item),
            ),
          ).then((_) => _load()),
          child: Ink(
            decoration: PalomaSurface.card(
              color: dark
                  ? PalomaSurface.fill
                  : (loanAccent?.withValues(alpha: 0.06) ??
                      Theme.of(context).colorScheme.surface),
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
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
                          child: item.imageUrl != null
                              ? BggNetworkImage(url: item.imageUrl!)
                              : ColoredBox(
                                  color: item.category.color
                                      .withValues(alpha: 0.15),
                                  child: Icon(
                                    item.category.icon,
                                    color: item.category.color,
                                  ),
                                ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              item.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style:
                                  const TextStyle(fontWeight: FontWeight.w700),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              [
                                '→ ${item.loaneeDisplayName}',
                                item.category.label,
                                _formatLoanDate(item),
                              ].where((s) => s.isNotEmpty).join(' · '),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: loanAccent != null
                                  ? TextStyle(
                                      color: loanAccent,
                                      fontWeight: FontWeight.w600,
                                    )
                                  : TextStyle(
                                      color: Theme.of(context)
                                          .colorScheme
                                          .onSurfaceVariant,
                                    ),
                            ),
                          ],
                        ),
                      ),
                      if (recover) ...[
                        const SizedBox(width: 8),
                        Chip(
                          visualDensity: VisualDensity.compact,
                          materialTapTargetSize:
                              MaterialTapTargetSize.shrinkWrap,
                          padding: EdgeInsets.zero,
                          labelPadding:
                              const EdgeInsets.symmetric(horizontal: 8),
                          side: BorderSide.none,
                          backgroundColor: (loanAccent ?? Colors.orange)
                              .withValues(alpha: 0.18),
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
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: () => _returnLoan(item),
                      icon: const Icon(Icons.undo, size: 18),
                      label: const Text('Marquer comme rendu'),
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

  Widget _buildRequestsTab() {
    if (_requests.isEmpty) {
      return RefreshIndicator(
        onRefresh: _load,
        child: CenteredScrollPage(
          children: [
            SizedBox(height: MediaQuery.sizeOf(context).height * 0.12),
            Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.inbox_outlined,
                      size: 64,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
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
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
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
      child: CenteredScrollPage(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 32),
        children: [
          for (final n in _requests) _buildRequestCard(n),
        ],
      ),
    );
  }

  Widget _buildRequestCard(AppNotification n) {
    final title = n.payload['item_title']?.toString().trim() ?? 'Objet';
    final image = n.payload['image_url']?.toString();
    final note = n.payload['message']?.toString().trim();
    final scheme = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Container(
        decoration: PalomaSurface.card(
          color: dark ? PalomaSurface.fill : scheme.surface,
        ),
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
                            color: scheme.onSurfaceVariant,
                            fontSize: 13,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.spaceBetween,
              children: [
                TextButton(
                  onPressed: () => _declineRequest(n),
                  child: const Text('Refuser'),
                ),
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
  }

  Widget _buildBorrowEntry() {
    final scheme = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Container(
        decoration: PalomaSurface.card(
          color: dark
              ? PalomaSurface.fillRaised
              : scheme.primaryContainer.withValues(alpha: 0.45),
        ),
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
            Align(
              alignment: Alignment.centerLeft,
              child: FilledButton.icon(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const LoanRequestScreen()),
                ),
                icon: const Icon(Icons.handshake_outlined),
                label: const Text('Chercher un objet à emprunter'),
              ),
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
              color: Theme.of(context).colorScheme.onSurfaceVariant,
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
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
