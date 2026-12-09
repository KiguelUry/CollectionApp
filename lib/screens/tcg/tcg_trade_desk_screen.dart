import 'package:flutter/material.dart';

import '../../models/card_subcategory.dart';
import '../../services/tcg_trade_service.dart';
import '../../utils/copy_friend_item.dart';
import '../../utils/navigate_to_card_set.dart';
import '../../widgets/app_app_bar.dart';
import '../../widgets/collection_cover_image.dart';
import '../../widgets/profile_avatar.dart';
import '../friend_collection_screen.dart';
import '../item_detail_screen.dart';

/// Hub Desiderata TCG : chase (ils ont · tu wish) + prêts (tu as · ils wish).
class TcgTradeDeskScreen extends StatefulWidget {
  const TcgTradeDeskScreen({super.key});

  @override
  State<TcgTradeDeskScreen> createState() => _TcgTradeDeskScreenState();
}

class _TcgTradeDeskScreenState extends State<TcgTradeDeskScreen>
    with SingleTickerProviderStateMixin {
  static const _accent = Color(0xFFE65100);

  final _service = TcgTradeService();
  late final TabController _tabs;
  bool _loading = true;
  String? _error;
  List<TcgTradeOpportunity> _chase = [];
  List<TcgTradeOpportunity> _lend = [];
  CardSubcategory? _filterSub;
  final _busy = <String>{};

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 2, vsync: this);
    _load();
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final result = await _service.fetchOpportunities();
      if (!mounted) return;
      setState(() {
        _chase = result.chase;
        _lend = result.lend;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = '$e';
        _loading = false;
      });
    }
  }

  List<TcgTradeOpportunity> _filtered(List<TcgTradeOpportunity> src) {
    if (_filterSub == null) return src;
    return [
      for (final o in src)
        if (o.subcategory == _filterSub) o,
    ];
  }

  Set<CardSubcategory> get _activeSubs => {
        for (final o in [..._chase, ..._lend]) o.subcategory,
      };

  Future<void> _askBorrow(TcgTradeOpportunity o) async {
    final key = 'borrow:${o.card.id}';
    if (_busy.contains(key)) return;
    final noteCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Demander « ${o.card.title} »'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'À ${o.friendUsername} — sur ta wishlist${o.setLabel.isNotEmpty ? ' · ${o.setLabel}' : ''}.',
            ),
            const SizedBox(height: 12),
            TextField(
              controller: noteCtrl,
              maxLength: 140,
              decoration: const InputDecoration(
                labelText: 'Message (optionnel)',
                hintText: 'Échange, prêt, on se voit…',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Envoyer'),
          ),
        ],
      ),
    );
    final note = noteCtrl.text;
    noteCtrl.dispose();
    if (ok != true || !mounted) return;

    setState(() => _busy.add(key));
    try {
      final msg = await requestBorrowFriendItem(o.card, message: note);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Envoi impossible : $e')),
      );
    } finally {
      if (mounted) setState(() => _busy.remove(key));
    }
  }

  void _openFriend(TcgTradeOpportunity o) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => FriendCollectionScreen(
          profileId: o.friendId,
          username: o.friendUsername,
          avatarUrl: o.friendAvatar,
          accentColor: o.friendAccent,
          shareCollections: true,
          collectionView: true,
        ),
      ),
    );
  }

  void _openCard(TcgTradeOpportunity o) {
    final mine = o.myMatch;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ItemDetailScreen(
          item: mine ?? o.card,
          readOnly: mine == null,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final chase = _filtered(_chase);
    final lend = _filtered(_lend);

    return Scaffold(
      appBar: AppAppBar(
        title: 'Desiderata TCG',
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(48),
          child: TabBar(
            controller: _tabs,
            labelColor: _accent,
            indicatorColor: _accent,
            tabs: [
              Tab(text: 'Ils ont · ${_chase.length}'),
              Tab(text: 'Tu peux prêter · ${_lend.length}'),
            ],
          ),
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(_error!, style: TextStyle(color: scheme.error)),
                  ),
                if (_activeSubs.length > 1)
                  SizedBox(
                    height: 44,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: FilterChip(
                            label: const Text('Tous'),
                            selected: _filterSub == null,
                            onSelected: (_) =>
                                setState(() => _filterSub = null),
                          ),
                        ),
                        for (final sub in CardSubcategory.hubOrder)
                          if (_activeSubs.contains(sub))
                            Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: FilterChip(
                                avatar: Icon(sub.icon, size: 16, color: sub.color),
                                label: Text(sub.label),
                                selected: _filterSub == sub,
                                onSelected: (_) => setState(
                                  () => _filterSub = _filterSub == sub ? null : sub,
                                ),
                              ),
                            ),
                      ],
                    ),
                  ),
                Expanded(
                  child: TabBarView(
                    controller: _tabs,
                    children: [
                      _OpportunityList(
                        items: chase,
                        emptyTitle: 'Rien à chase pour l’instant',
                        emptyBody:
                            'Quand un ami a une carte de ta wishlist, elle apparaît ici — demande un prêt ou un échange.',
                        accent: _accent,
                        busy: _busy,
                        onRefresh: _load,
                        onBorrow: _askBorrow,
                        onOpenFriend: _openFriend,
                        onOpenCard: _openCard,
                        chaseMode: true,
                      ),
                      _OpportunityList(
                        items: lend,
                        emptyTitle: 'Personne n’attend tes doubles',
                        emptyBody:
                            'Si un ami wish une carte que tu as, tu la verras ici pour proposer un prêt.',
                        accent: Colors.teal.shade700,
                        busy: _busy,
                        onRefresh: _load,
                        onBorrow: null,
                        onOpenFriend: _openFriend,
                        onOpenCard: _openCard,
                        chaseMode: false,
                      ),
                    ],
                  ),
                ),
              ],
            ),
    );
  }
}

class _OpportunityList extends StatelessWidget {
  final List<TcgTradeOpportunity> items;
  final String emptyTitle;
  final String emptyBody;
  final Color accent;
  final Set<String> busy;
  final Future<void> Function() onRefresh;
  final Future<void> Function(TcgTradeOpportunity)? onBorrow;
  final void Function(TcgTradeOpportunity) onOpenFriend;
  final void Function(TcgTradeOpportunity) onOpenCard;
  final bool chaseMode;

  const _OpportunityList({
    required this.items,
    required this.emptyTitle,
    required this.emptyBody,
    required this.accent,
    required this.busy,
    required this.onRefresh,
    required this.onBorrow,
    required this.onOpenFriend,
    required this.onOpenCard,
    required this.chaseMode,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    if (items.isEmpty) {
      return RefreshIndicator(
        onRefresh: onRefresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(24, 48, 24, 24),
          children: [
            Icon(Icons.style_outlined, size: 56, color: accent.withValues(alpha: 0.7)),
            const SizedBox(height: 16),
            Text(
              emptyTitle,
              textAlign: TextAlign.center,
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18),
            ),
            const SizedBox(height: 8),
            Text(
              emptyBody,
              textAlign: TextAlign.center,
              style: TextStyle(color: scheme.onSurfaceVariant, height: 1.4),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: onRefresh,
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 28),
        itemCount: items.length,
        separatorBuilder: (_, _) => const SizedBox(height: 10),
        itemBuilder: (ctx, i) {
          final o = items[i];
          final borrowKey = 'borrow:${o.card.id}';
          final borrowing = busy.contains(borrowKey);
          return Material(
            color: scheme.surfaceContainerHighest.withValues(alpha: 0.45),
            borderRadius: BorderRadius.circular(16),
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: () => onOpenCard(o),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: SizedBox(
                        width: 64,
                        height: 88,
                        child: o.card.imageUrl != null
                            ? CollectionCoverImage(
                                url: o.card.imageUrl!,
                                fit: BoxFit.cover,
                              )
                            : ColoredBox(
                                color: accent.withValues(alpha: 0.15),
                                child: Icon(o.subcategory.icon, color: accent),
                              ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            o.card.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 15,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${o.subcategory.label} · ${o.setLabel}',
                            style: TextStyle(
                              fontSize: 12,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 8),
                          InkWell(
                            onTap: () => onOpenFriend(o),
                            borderRadius: BorderRadius.circular(20),
                            child: Row(
                              children: [
                                ProfileAvatar(
                                  avatarUrl: o.friendAvatar,
                                  accentColorHex: o.friendAccent,
                                  fallbackInitial: o.friendUsername,
                                  radius: 12,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    chaseMode
                                        ? '${o.friendUsername} l’a'
                                        : '${o.friendUsername} la wish',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                      fontSize: 13,
                                    ),
                                  ),
                                ),
                                Icon(
                                  Icons.chevron_right,
                                  size: 18,
                                  color: scheme.onSurfaceVariant,
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            children: [
                              if (chaseMode && onBorrow != null)
                                FilledButton.tonalIcon(
                                  onPressed: borrowing
                                      ? null
                                      : () => onBorrow!(o),
                                  icon: borrowing
                                      ? const SizedBox(
                                          width: 14,
                                          height: 14,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                          ),
                                        )
                                      : const Icon(Icons.handshake_outlined, size: 16),
                                  label: const Text('Demander'),
                                  style: FilledButton.styleFrom(
                                    visualDensity: VisualDensity.compact,
                                    foregroundColor: accent,
                                  ),
                                ),
                              if (!chaseMode)
                                FilledButton.tonalIcon(
                                  onPressed: () => onOpenFriend(o),
                                  icon: const Icon(Icons.card_giftcard, size: 16),
                                  label: const Text('Voir sa wishlist'),
                                  style: FilledButton.styleFrom(
                                    visualDensity: VisualDensity.compact,
                                  ),
                                ),
                              TextButton(
                                onPressed: () {
                                  if (!openCardSetCatalog(context, o.card) &&
                                      o.myMatch != null) {
                                    openCardSetCatalog(context, o.myMatch!);
                                  }
                                },
                                child: const Text('Set'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
