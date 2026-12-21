import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../models/user_profile.dart';
import '../../services/profile_cache_service.dart';
import '../../services/showcase_service.dart';
import '../profile_avatar.dart';
import 'own_profile_panel.dart';

/// Ouvre le formulaire d’édition : bottom sheet mobile, dialog centré PC.
Future<void> showOwnProfileEditor(BuildContext context) async {
  final wide = MediaQuery.sizeOf(context).width >= 900;
  if (wide) {
    await showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        key: const Key('own-profile-editor'),
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560, maxHeight: 740),
          child: const SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(20, 16, 20, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Modifier le profil',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18),
                ),
                SizedBox(height: 12),
                OwnProfilePanel(embedded: true),
              ],
            ),
          ),
        ),
      ),
    );
    return;
  }

  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) {
      return Padding(
        key: const Key('own-profile-editor'),
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
        child: const SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(16, 4, 16, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Modifier le profil',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18),
              ),
              SizedBox(height: 12),
              OwnProfilePanel(embedded: true),
            ],
          ),
        ),
      );
    },
  );
}

/// Carte vitrine du profil personnel, alignée sur l’en-tête du profil ami.
class OwnProfileShowcaseCard extends StatefulWidget {
  final VoidCallback? onEdit;

  const OwnProfileShowcaseCard({super.key, this.onEdit});

  @override
  State<OwnProfileShowcaseCard> createState() => _OwnProfileShowcaseCardState();
}

class _OwnProfileShowcaseCardState extends State<OwnProfileShowcaseCard> {
  @override
  void initState() {
    super.initState();
    ProfileCacheService.instance.addListener(_onCache);
  }

  @override
  void dispose() {
    ProfileCacheService.instance.removeListener(_onCache);
    super.dispose();
  }

  void _onCache() {
    if (mounted) setState(() {});
  }

  UserProfile? get _profile =>
      OwnProfilePanel.memory ?? ProfileCacheService.instance.profile;

  Future<void> _edit() async {
    if (widget.onEdit != null) {
      widget.onEdit!();
      return;
    }
    await showOwnProfileEditor(context);
    if (mounted) setState(() {});
  }

  Future<void> _copyLink() async {
    try {
      final result = await ShowcaseService().copyLink();
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(result.message)));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  Future<void> _preview() async {
    final token = _profile?.showcaseToken;
    if (token == null || token.isEmpty) return;
    final uri = Uri.parse(ShowcaseService().buildUrl(token));
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    final profile = _profile;
    final username = profile?.username ?? 'Moi';
    final accentHex = profile?.accentColor ?? profileAccentPresets.first;
    final accent = ProfileAvatar.colorFromHex(accentHex);
    final bio = profile?.bio?.trim();
    final showcaseOn = profile?.showcasePublic == true;
    final wide = MediaQuery.sizeOf(context).width >= 720;

    final identity = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                color: accent.withValues(alpha: 0.45),
                blurRadius: 16,
                spreadRadius: 1,
              ),
            ],
            border: Border.all(color: accent, width: 2),
          ),
          child: ProfileAvatar(
            avatarUrl: profile?.avatarUrl,
            accentColorHex: accentHex,
            fallbackInitial: username,
            radius: 32,
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                username,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.3,
                ),
              ),
              const SizedBox(height: 4),
              GestureDetector(
                onTap: _edit,
                child: Text(
                  (bio != null && bio.isNotEmpty) ? bio : 'Ajouter une bio',
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Colors.white.withValues(
                      alpha: (bio != null && bio.isNotEmpty) ? 0.72 : 0.45,
                    ),
                    fontSize: 13,
                    height: 1.3,
                    fontStyle: (bio != null && bio.isNotEmpty)
                        ? FontStyle.normal
                        : FontStyle.italic,
                  ),
                ),
              ),
              if (showcaseOn) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [_badge(Icons.public, 'Vitrine publique')],
                ),
              ],
            ],
          ),
        ),
      ],
    );

    final actions = Wrap(
      spacing: 6,
      runSpacing: 6,
      alignment: wide ? WrapAlignment.end : WrapAlignment.start,
      children: [
        FilledButton.tonalIcon(
          key: const Key('own-profile-edit'),
          onPressed: _edit,
          icon: const Icon(Icons.edit_outlined, size: 16),
          label: const Text('Modifier'),
          style: FilledButton.styleFrom(
            visualDensity: VisualDensity.compact,
            backgroundColor: Colors.white.withValues(alpha: 0.1),
            foregroundColor: Colors.white,
          ),
        ),
        if (showcaseOn) ...[
          OutlinedButton.icon(
            onPressed: _copyLink,
            icon: const Icon(Icons.link_rounded, size: 16),
            label: const Text('Copier le lien'),
            style: OutlinedButton.styleFrom(
              visualDensity: VisualDensity.compact,
              foregroundColor: Colors.white,
              side: BorderSide(color: Colors.white.withValues(alpha: 0.24)),
            ),
          ),
          OutlinedButton.icon(
            onPressed: _preview,
            icon: const Icon(Icons.visibility_outlined, size: 16),
            label: const Text('Aperçu'),
            style: OutlinedButton.styleFrom(
              visualDensity: VisualDensity.compact,
              foregroundColor: Colors.white,
              side: BorderSide(color: Colors.white.withValues(alpha: 0.24)),
            ),
          ),
        ],
      ],
    );

    return Container(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.lerp(const Color(0xFF1E2128), accent, 0.28)!,
            const Color(0xFF1A1C22),
          ],
        ),
        border: Border.all(color: Colors.white.withValues(alpha: 0.06)),
      ),
      child: wide
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: identity),
                const SizedBox(width: 12),
                actions,
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [identity, const SizedBox(height: 14), actions],
            ),
    );
  }

  Widget _badge(IconData icon, String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: Colors.white70),
          const SizedBox(width: 4),
          Text(
            label,
            style: const TextStyle(
              color: Colors.white70,
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
