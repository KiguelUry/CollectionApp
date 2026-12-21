import 'package:flutter/material.dart';

/// Feuille de message préécrit, encore modifiable avant l'envoi.
Future<String?> showFriendNoteSheet(
  BuildContext context, {
  required String title,
  required String initialMessage,
  String confirmLabel = 'Envoyer',
}) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => _FriendNoteSheet(
      title: title,
      initialMessage: initialMessage,
      confirmLabel: confirmLabel,
    ),
  );
}

class _FriendNoteSheet extends StatefulWidget {
  final String title;
  final String initialMessage;
  final String confirmLabel;

  const _FriendNoteSheet({
    required this.title,
    required this.initialMessage,
    required this.confirmLabel,
  });

  @override
  State<_FriendNoteSheet> createState() => _FriendNoteSheetState();
}

class _FriendNoteSheetState extends State<_FriendNoteSheet> {
  late final TextEditingController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = TextEditingController(text: widget.initialMessage);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        16 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            widget.title,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _ctrl,
            minLines: 3,
            maxLines: 6,
            maxLength: 280,
            autofocus: true,
            decoration: const InputDecoration(
              border: OutlineInputBorder(),
              hintText: 'Ton message',
            ),
          ),
          const SizedBox(height: 8),
          FilledButton(
            onPressed: () {
              final text = _ctrl.text.trim();
              if (text.isEmpty) return;
              Navigator.pop(context, text);
            },
            child: Text(widget.confirmLabel),
          ),
        ],
      ),
    );
  }
}
