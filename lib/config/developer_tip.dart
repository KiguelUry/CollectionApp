import 'package:flutter_dotenv/flutter_dotenv.dart';

/// Tip « Payer un café au développeur » (tasse de la ludothèque).
class DeveloperTip {
  DeveloperTip._();

  static String get iban {
    try {
      if (!dotenv.isInitialized) return '';
      return dotenv.env['DEVELOPER_TIP_IBAN']?.trim() ?? '';
    } catch (_) {
      return '';
    }
  }

  static String get beneficiary {
    try {
      if (!dotenv.isInitialized) return 'Le développeur Paloma';
      final v = dotenv.env['DEVELOPER_TIP_NAME']?.trim();
      return (v == null || v.isEmpty) ? 'Le développeur Paloma' : v;
    } catch (_) {
      return 'Le développeur Paloma';
    }
  }

  static bool get hasIban => iban.isNotEmpty;
}
