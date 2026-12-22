/// Champs utilisateur d'un tome — jamais écrasés par un upsert couverture.
const kUserVolumeMetaKeys = {
  'is_read',
  'personal_rating',
  'wishlisted',
  'edition',
  'edition_language',
};

/// Fusionne un upsert couverture avec l'état live : les flags Lu / Note /
/// Wishlist / édition restent ceux de [live], le reste vient de [incoming].
Map<String, dynamic> preserveUserVolumeFields({
  required Map<String, dynamic> live,
  required Map<String, dynamic> incoming,
}) {
  final out = Map<String, dynamic>.from(incoming);
  for (final key in kUserVolumeMetaKeys) {
    if (live.containsKey(key)) {
      out[key] = live[key];
    } else {
      out.remove(key);
    }
  }
  return out;
}
