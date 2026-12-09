import 'package:flutter/foundation.dart';

import '../config/app_brand.dart';

/// En-têtes TCG / Scryfall — sans `User-Agent` sur le web (CORS Firefox).
Map<String, String> get tcgHttpHeaders {
  final headers = <String, String>{'Accept': 'application/json'};
  if (!kIsWeb) {
    headers['User-Agent'] = kAppHttpUserAgent;
  }
  return headers;
}
