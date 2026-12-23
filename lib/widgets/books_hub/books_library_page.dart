import 'package:flutter/material.dart';

import '../../constants/book_accent.dart';
import '../../coordinators/book_item_add_coordinator.dart';
import '../../screens/book/book_collection_screen.dart';
import '../../screens/book_wishlist_tab.dart';
import '../category_hub_header.dart';

/// Collection et wishlist Livres en deux onglets, avec l'ajout à portée.
class BooksLibraryPage extends StatefulWidget {
  const BooksLibraryPage({super.key, this.initialTab = 0});

  final int initialTab;

  @override
  State<BooksLibraryPage> createState() => _BooksLibraryPageState();
}

class _BooksLibraryPageState extends State<BooksLibraryPage>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(
    length: 2,
    vsync: this,
    initialIndex: widget.initialTab,
  );

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => BookItemAddCoordinator(context).openSearch(),
        mouseCursor: SystemMouseCursors.click,
        backgroundColor: BookAccent.primary,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: const Text('Ajouter'),
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          CategoryHubHeader(
            title: 'Mes livres',
            accentColor: BookAccent.primary,
            alwaysShowNavigation: true,
            tabBar: TabBar(
              controller: _tabs,
              tabs: const [Tab(text: 'Collection'), Tab(text: 'Wishlist')],
            ),
            trailingActions: [
              IconButton(
                tooltip: 'Scanner ISBN',
                mouseCursor: SystemMouseCursors.click,
                color: Colors.white,
                icon: const Icon(Icons.qr_code_scanner_rounded),
                onPressed: () => BookItemAddCoordinator(context).scanIsbn(),
              ),
            ],
          ),
          Expanded(
            child: TabBarView(
              controller: _tabs,
              children: const [
                BookCollectionScreen(embedded: true),
                BookWishlistTab(),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
