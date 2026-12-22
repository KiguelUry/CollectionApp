import 'dart:typed_data';

/// Résultat d'une lecture presse-papiers (image binaire ou URL).
class ClipboardCoverPayload {
  final Uint8List? imageBytes;
  final String? imageUrl;
  final String? error;
  final bool permissionDenied;

  const ClipboardCoverPayload({
    this.imageBytes,
    this.imageUrl,
    this.error,
    this.permissionDenied = false,
  });

  bool get hasImageBytes => imageBytes != null && imageBytes!.isNotEmpty;
  bool get hasImageUrl => imageUrl != null && imageUrl!.isNotEmpty;
  bool get isEmpty => !hasImageBytes && !hasImageUrl;

  static const emptyClipboard = ClipboardCoverPayload(
    error:
        'Le presse-papiers ne contient ni image ni lien http(s). Copie une image ou son adresse.',
  );

  static const permissionDeniedPayload = ClipboardCoverPayload(
    permissionDenied: true,
    error:
        'Le navigateur a refusé l\'accès au presse-papiers. Autorise le collage, ou utilise Ctrl+V / le champ lien.',
  );
}

final _httpUrl = RegExp(
  r'^https?://[^\s]+$',
  caseSensitive: false,
);

/// True si [raw] est une URL http(s) collable comme couverture.
bool isClipboardImageUrl(String? raw) {
  final text = raw?.trim() ?? '';
  if (text.isEmpty) return false;
  if (!_httpUrl.hasMatch(text)) return false;
  final uri = Uri.tryParse(text);
  if (uri == null || uri.host.isEmpty) return false;
  return uri.isScheme('http') || uri.isScheme('https');
}

/// Normalise une URL d'image collée (trim + http → https).
String? normalizeClipboardImageUrl(String? raw) {
  if (!isClipboardImageUrl(raw)) return null;
  var url = raw!.trim();
  if (url.startsWith('http://')) {
    url = 'https://${url.substring(7)}';
  }
  return url;
}

/// Parse un texte presse-papiers : URL valide, sinon rejet propre.
ClipboardCoverPayload parseClipboardText(String? raw) {
  final url = normalizeClipboardImageUrl(raw);
  if (url != null) {
    return ClipboardCoverPayload(imageUrl: url);
  }
  final text = raw?.trim() ?? '';
  if (text.isEmpty) return ClipboardCoverPayload.emptyClipboard;
  return const ClipboardCoverPayload(
    error:
        'Le texte collé n\'est pas un lien d\'image (http/https). Copie l\'adresse de l\'image, ou colle l\'image elle-même.',
  );
}

/// Interprète un collage mixte : octets image prioritaires, sinon texte.
ClipboardCoverPayload parseClipboardPaste({
  Uint8List? imageBytes,
  String? text,
}) {
  if (imageBytes != null && imageBytes.isNotEmpty) {
    return ClipboardCoverPayload(imageBytes: imageBytes);
  }
  return parseClipboardText(text);
}
