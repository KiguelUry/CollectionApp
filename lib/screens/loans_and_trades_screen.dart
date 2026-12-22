import 'package:flutter/material.dart';

import '../theme/paloma_surface.dart';
import '../widgets/app_app_bar.dart';
import 'exchanges_screen.dart';
import 'loans_screen.dart';

/// Entrée unique Drawer : onglets **Prêts** | **Échanges**.
class LoansAndTradesScreen extends StatefulWidget {
  final int initialTab;

  const LoansAndTradesScreen({super.key, this.initialTab = 0});

  @override
  State<LoansAndTradesScreen> createState() => _LoansAndTradesScreenState();
}

class _LoansAndTradesScreenState extends State<LoansAndTradesScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(
      length: 2,
      vsync: this,
      initialIndex: widget.initialTab.clamp(0, 1),
    );
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).brightness == Brightness.dark
          ? PalomaSurface.scaffold
          : null,
      appBar: AppAppBar(
        title: 'Prêts & échanges',
        bottom: TabBar(
          controller: _tabs,
          tabs: const [
            Tab(text: 'Prêts'),
            Tab(text: 'Échanges'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabs,
        children: const [
          LoansScreen(embedded: true),
          ExchangesScreen(embedded: true),
        ],
      ),
    );
  }
}
