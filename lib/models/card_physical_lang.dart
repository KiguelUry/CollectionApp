/// Langue physique de la carte possédée (indépendante du catalogue).
abstract final class CardPhysicalLang {
  static const all = ['fr', 'en', 'jp', 'kr', 'de', 'it', 'es', 'zh'];

  static String shortLabel(String? lang) {
    final raw = lang?.trim().toLowerCase() ?? '';
    if (raw.isEmpty) return '';
    return switch (raw) {
      'ja' || 'jp' => 'JP',
      'ko' || 'kr' => 'KR',
      'zh' || 'cn' => 'ZH',
      _ => raw.toUpperCase(),
    };
  }

  static String label(String lang) => switch (lang.toLowerCase()) {
        'fr' => 'Français',
        'en' => 'English',
        'jp' || 'ja' => 'Japonais',
        'kr' || 'ko' => 'Coréen',
        'de' => 'Allemand',
        'it' => 'Italien',
        'es' => 'Espagnol',
        'zh' || 'cn' => 'Chinois',
        _ => lang.toUpperCase(),
      };

  static String normalize(String? lang) {
    final raw = lang?.trim().toLowerCase() ?? '';
    if (raw == 'ja') return 'jp';
    if (raw == 'ko') return 'kr';
    if (raw == 'cn') return 'zh';
    if (all.contains(raw)) return raw;
    return raw;
  }
}
