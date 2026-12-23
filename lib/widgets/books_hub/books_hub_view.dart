import 'package:flutter/material.dart';

import '../centered_content_container.dart';
import 'books_hub_bookshelf.dart';
import 'books_hub_common.dart';
import 'books_hub_data.dart';
import 'books_hub_reading.dart';
import 'books_hub_sections.dart';
import 'books_hub_top.dart';

/// Corps défilant de l'accueil Livres.
class BooksHubView extends StatelessWidget {
  const BooksHubView({
    super.key,
    required this.data,
    required this.loading,
    required this.failed,
    required this.actions,
    required this.onRefresh,
  });

  /// `null` avant le premier chargement réussi.
  final BooksHubData? data;
  final bool loading;
  final bool failed;
  final BooksHubActions actions;
  final Future<void> Function() onRefresh;

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: onRefresh,
      // Le défilement occupe toute la largeur : la molette marche en marge.
      child: ListView(
        key: const ValueKey('books_hub_scroll'),
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          CenteredContentContainer(
            maxWidth: 1320,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final width = constraints.maxWidth;
                final side = width < 600 ? 12.0 : 20.0;
                return Padding(
                  // 112 : les derniers boutons restent au-dessus du FAB.
                  padding: EdgeInsets.fromLTRB(side, 12, side, 112),
                  child: _FadeIn(child: _content(context, width - side * 2)),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _content(BuildContext context, double width) {
    final d = data;
    const gap = SizedBox(height: 24);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        BooksHubHero(data: d, actions: actions),
        const SizedBox(height: 12),
        BooksHubDestinations(data: d, actions: actions),
        gap,
        if (d == null && loading)
          const Padding(
            padding: EdgeInsets.all(32),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (d == null && failed)
          _LoadError(onRetry: onRefresh)
        else if (d != null && !d.hasOwned) ...[
          BooksHubEmpty(data: d, actions: actions),
          if (d.upcoming.isNotEmpty) ...[
            gap,
            BooksHubUpcoming(data: d, actions: actions),
          ],
        ] else if (d != null) ...[
          if (width >= 860)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  flex: 6,
                  child: BooksHubReading(data: d, actions: actions),
                ),
                const SizedBox(width: 24),
                Expanded(
                  flex: 5,
                  child: BooksHubPile(data: d, actions: actions),
                ),
              ],
            )
          else ...[
            BooksHubReading(data: d, actions: actions),
            const SizedBox(height: 14),
            BooksHubPile(data: d, actions: actions),
          ],
          gap,
          BooksHubBookshelf(data: d, actions: actions),
          if (d.toFind.isNotEmpty) ...[
            gap,
            BooksHubToFind(data: d, actions: actions),
          ],
          if (d.recent.isNotEmpty) ...[
            gap,
            BooksHubRecentShelf(data: d, actions: actions),
          ],
          if (d.upcoming.isNotEmpty) ...[
            gap,
            BooksHubUpcoming(data: d, actions: actions),
          ],
        ],
      ],
    );
  }
}

class _LoadError extends StatelessWidget {
  const _LoadError({required this.onRetry});

  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) {
    return Column(
      key: const ValueKey('books_hub_error'),
      children: [
        const Icon(Icons.cloud_off_rounded, size: 40),
        const SizedBox(height: 8),
        const Text(
          'Impossible de charger ta bibliothèque.',
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 12),
        FilledButton.tonalIcon(
          style: FilledButton.styleFrom(
            enabledMouseCursor: SystemMouseCursors.click,
          ),
          onPressed: onRetry,
          icon: const Icon(Icons.refresh_rounded),
          label: const Text('Réessayer'),
        ),
      ],
    );
  }
}

/// Apparition douce, neutralisée si les animations sont désactivées.
class _FadeIn extends StatelessWidget {
  const _FadeIn({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOut,
      child: child,
      builder: (context, t, child) => Opacity(
        opacity: t,
        child: Transform.translate(
          offset: Offset(0, (1 - t) * 12),
          child: child,
        ),
      ),
    );
  }
}
