import 'package:flutter/material.dart';

import 'category_hub_header.dart';
import 'category_type_hub.dart';
import 'centered_content_container.dart';

/// Shell découverte calqué sur le hub Jeux de société :
/// en-tête accent → barre recherche optionnelle → hero + featured + grille.
class DiscoveryHubScaffold extends StatelessWidget {
  final String title;
  final Color accent;
  final IconData watermark;
  final String subtitle;
  final CategoryTypeHubItem featuredItem;
  final List<CategoryTypeHubItem> items;
  final CategoryTypeHubItem? secondaryFeaturedItem;
  final Widget? searchBar;
  final VoidCallback? onClassicList;
  final Widget? floatingActionButton;
  final List<Widget>? trailingActions;

  const DiscoveryHubScaffold({
    super.key,
    required this.title,
    required this.accent,
    required this.watermark,
    required this.subtitle,
    required this.featuredItem,
    required this.items,
    this.secondaryFeaturedItem,
    this.searchBar,
    this.onClassicList,
    this.floatingActionButton,
    this.trailingActions,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).brightness == Brightness.dark
          ? const Color(0xFF121214)
          : null,
      floatingActionButton: floatingActionButton,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          CategoryHubHeader(
            title: title,
            accentColor: accent,
            trailingActions: trailingActions,
          ),
          Expanded(
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(
                parent: BouncingScrollPhysics(),
              ),
              children: [
                CenteredContentContainer(
                  maxWidth: 1200,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (searchBar != null)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                          child: searchBar!,
                        ),
                      CategoryTypeHub(
                        accentColor: accent,
                        title: title,
                        showTitleInHero: false,
                        heroWatermark: watermark,
                        subtitle: subtitle,
                        featuredItem: featuredItem,
                        secondaryFeaturedItem: secondaryFeaturedItem,
                        items: items,
                        onClassicList: onClassicList,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Champ recherche dense façon hub JdS (au-dessus de la grille).
class DiscoveryHubSearchField extends StatelessWidget {
  final TextEditingController? controller;
  final String hint;
  final VoidCallback onSubmit;
  final ValueChanged<String>? onChanged;

  const DiscoveryHubSearchField({
    super.key,
    this.controller,
    required this.hint,
    required this.onSubmit,
    this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      textInputAction: TextInputAction.search,
      onChanged: onChanged,
      onSubmitted: (_) => onSubmit(),
      decoration: InputDecoration(
        hintText: hint,
        isDense: true,
        prefixIcon: const Icon(Icons.search, size: 20),
        suffixIcon: IconButton(
          icon: const Icon(Icons.arrow_forward),
          onPressed: onSubmit,
        ),
      ),
    );
  }
}

/// Pastille « tape pour ouvrir » (catalogue / sheet) — même emplacement que JdS.
class DiscoveryHubSearchTap extends StatelessWidget {
  final String hint;
  final String? subtitle;
  final Color accent;
  final VoidCallback onTap;
  final IconData icon;

  const DiscoveryHubSearchTap({
    super.key,
    required this.hint,
    required this.accent,
    required this.onTap,
    this.subtitle,
    this.icon = Icons.search_rounded,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surfaceContainerHighest.withValues(alpha: 0.55),
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              Icon(icon, size: 20, color: accent),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      hint,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                      ),
                    ),
                    if (subtitle != null && subtitle!.isNotEmpty)
                      Text(
                        subtitle!,
                        style: TextStyle(
                          fontSize: 11.5,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
              ),
              Icon(Icons.arrow_forward, size: 18, color: scheme.outline),
            ],
          ),
        ),
      ),
    );
  }
}
