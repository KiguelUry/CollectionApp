import 'package:flutter/material.dart';

import '../models/category_metadata.dart';
import 'media_quick_search_sheet.dart';

Future<Map<String, String>?> showMediaSearch(
  BuildContext context, {
  required MediaFormat format,
  VoidCallback? onManualEntry,
  bool scanNow = false,
}) {
  return showMediaQuickSearchSheet(
    context,
    initialFormat: format,
    onManualEntry: onManualEntry,
    scanNow: scanNow,
  );
}
