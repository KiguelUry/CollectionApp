import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/catalog_unavailable_exception.dart';
import '../services/discogs_service.dart';
import '../services/discogs_token_store.dart';

/// Saisie du token Discogs personnel. Renvoie true si le réglage a changé.
Future<bool> showDiscogsTokenDialog(BuildContext context) async {
  final changed = await showDialog<bool>(
    context: context,
    builder: (_) => const _DiscogsTokenDialog(),
  );
  return changed ?? false;
}

class _DiscogsTokenDialog extends StatefulWidget {
  const _DiscogsTokenDialog();

  @override
  State<_DiscogsTokenDialog> createState() => _DiscogsTokenDialogState();
}

class _DiscogsTokenDialogState extends State<_DiscogsTokenDialog> {
  final _controller = TextEditingController(text: DiscogsTokenStore.token);
  bool _busy = false;
  bool _hidden = true;
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final token = _controller.text.trim();
    if (token.isEmpty) {
      setState(() => _error = 'Colle ton token Discogs.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    String message;
    try {
      final user = await DiscogsService.verifyToken(token);
      if (!mounted) return;
      if (user == null) {
        setState(() {
          _busy = false;
          _error = 'Discogs refuse ce token.';
        });
        return;
      }
      message = 'Discogs connecté${user.isEmpty ? '' : ' : $user'}';
    } on CatalogUnavailableException {
      message = 'Token enregistré, mais non vérifié (Discogs injoignable).';
    }
    await DiscogsTokenStore.save(token);
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
    Navigator.pop(context, true);
  }

  Future<void> _remove() async {
    await DiscogsTokenStore.clear();
    if (mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Mon token Discogs'),
      scrollable: true,
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Facultatif. Si la recherche de vinyles est saturée, ton propre '
              'token (gratuit) te donne ton quota. Sur Discogs : Settings → '
              'Developers → « Generate new token ».',
            ),
            const SizedBox(height: 4),
            TextButton.icon(
              onPressed: () => launchUrl(
                Uri.https('www.discogs.com', '/settings/developers'),
                mode: LaunchMode.externalApplication,
              ),
              icon: const Icon(Icons.open_in_new, size: 18),
              label: const Text('Ouvrir Discogs'),
            ),
            const SizedBox(height: 4),
            TextField(
              controller: _controller,
              obscureText: _hidden,
              autocorrect: false,
              enableSuggestions: false,
              onSubmitted: (_) => _save(),
              decoration: InputDecoration(
                labelText: 'Token',
                errorText: _error,
                border: const OutlineInputBorder(),
                suffixIcon: IconButton(
                  tooltip: _hidden ? 'Afficher' : 'Masquer',
                  icon: Icon(
                    _hidden ? Icons.visibility : Icons.visibility_off,
                  ),
                  onPressed: () => setState(() => _hidden = !_hidden),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Enregistré sur cet appareil seulement, effacé à la déconnexion.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
      actions: [
        if (DiscogsTokenStore.hasToken)
          TextButton(
            onPressed: _busy ? null : _remove,
            child: const Text('Supprimer'),
          ),
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Annuler'),
        ),
        FilledButton(
          onPressed: _busy ? null : _save,
          child: Text(_busy ? 'Vérification…' : 'Enregistrer'),
        ),
      ],
    );
  }
}
