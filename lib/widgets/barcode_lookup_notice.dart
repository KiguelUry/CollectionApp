import 'package:flutter/material.dart';

/// Scan sans résultat : garde le code sous les yeux et propose de réessayer.
/// [issue] non nul = catalogue indisponible (et non « introuvable »).
class BarcodeLookupNotice extends StatelessWidget {
  final String code;
  final String? issue;
  final VoidCallback onRetry;
  final VoidCallback onClose;

  /// Proposé quand un token Discogs personnel débloquerait la recherche.
  final VoidCallback? onAddToken;

  const BarcodeLookupNotice({
    super.key,
    required this.code,
    required this.onRetry,
    required this.onClose,
    this.issue,
    this.onAddToken,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final unavailable = issue != null;
    final foreground =
        unavailable ? scheme.onErrorContainer : scheme.onSurface;

    return Material(
      color: unavailable
          ? scheme.errorContainer
          : scheme.surfaceContainerHighest,
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  unavailable
                      ? Icons.cloud_off_outlined
                      : Icons.search_off_rounded,
                  size: 20,
                  color: foreground,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    code,
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      color: foreground,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Fermer',
                  visualDensity: VisualDensity.compact,
                  icon: Icon(Icons.close_rounded, color: foreground),
                  onPressed: onClose,
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Text(
                unavailable
                    ? '$issue Le code est conservé.'
                    : 'Aucun album trouvé pour ce code. '
                        'Essaie par artiste et titre.',
                style: TextStyle(fontSize: 13, color: foreground),
              ),
            ),
            Align(
              alignment: Alignment.centerRight,
              child: Wrap(
                alignment: WrapAlignment.end,
                spacing: 4,
                children: [
                  if (onAddToken != null)
                    TextButton.icon(
                      onPressed: onAddToken,
                      style:
                          TextButton.styleFrom(foregroundColor: foreground),
                      icon: const Icon(Icons.key_rounded, size: 18),
                      label: const Text('Mon token Discogs'),
                    ),
                  TextButton.icon(
                    onPressed: onRetry,
                    style: TextButton.styleFrom(foregroundColor: foreground),
                    icon: const Icon(Icons.refresh_rounded, size: 18),
                    label: const Text('Réessayer'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
