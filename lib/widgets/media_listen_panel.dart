import 'package:flutter/material.dart';

import '../models/media_listen_status.dart';
import '../utils/media_listen.dart';

/// Journal d’écoutes pour vinyles / CD / K7.
class MediaListenPanel extends StatelessWidget {
  final Map<String, dynamic>? metadata;
  final bool readOnly;
  final ValueChanged<Map<String, dynamic>> onChanged;

  const MediaListenPanel({
    super.key,
    required this.metadata,
    required this.readOnly,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final count = mediaListenCount(metadata);
    final last = mediaLastListened(metadata);
    final status = mediaListenStatusOf(metadata);
    final scheme = Theme.of(context).colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          mediaListenSubtitle(metadata),
          style: TextStyle(
            fontSize: 13,
            color: scheme.onSurfaceVariant,
          ),
        ),
        if (last != null) ...[
          const SizedBox(height: 4),
          Text(
            'Total enregistré : $count',
            style: TextStyle(fontSize: 12, color: scheme.outline),
          ),
        ],
        if (!readOnly) ...[
          const SizedBox(height: 12),
          DropdownButtonFormField<MediaListenStatus>(
            initialValue: status,
            decoration: const InputDecoration(
              labelText: 'File d’écoute',
              border: OutlineInputBorder(),
              isDense: true,
            ),
            items: [
              for (final s in MediaListenStatus.values)
                DropdownMenuItem(value: s, child: Text(s.label)),
            ],
            onChanged: (v) {
              if (v == null) return;
              onChanged(mediaListenSetStatus(metadata, v));
            },
          ),
          const SizedBox(height: 12),
          FilledButton.tonalIcon(
            onPressed: () => onChanged(mediaListenIncrement(metadata)),
            icon: const Icon(Icons.headphones_rounded),
            label: const Text('Je viens d’écouter'),
          ),
          if (count > 0) ...[
            const SizedBox(height: 8),
            TextButton(
              onPressed: () {
                final next = Map<String, dynamic>.from(metadata ?? {});
                next.remove('listen_count');
                next.remove('last_listened');
                next['listen_status'] = MediaListenStatus.toListen.dbValue;
                onChanged(next);
              },
              child: const Text('Réinitialiser les écoutes'),
            ),
          ],
        ],
      ],
    );
  }
}
