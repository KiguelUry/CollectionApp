/// Progression de montage Lego / maquette (`metadata.build_progress` + `is_built`).
int? legoBuildProgress(Map<String, dynamic>? meta) {
  if (meta == null) return null;
  final raw = meta['build_progress'];
  if (raw is num) return raw.round().clamp(0, 100);
  final parsed = int.tryParse('$raw');
  if (parsed != null) return parsed.clamp(0, 100);
  if (meta['is_built'] == true) return 100;
  return null;
}

bool legoIsFullyBuilt(Map<String, dynamic>? meta) {
  final p = legoBuildProgress(meta);
  if (p != null) return p >= 100;
  return meta?['is_built'] == true;
}

bool legoNeedsBuilding(Map<String, dynamic>? meta) => !legoIsFullyBuilt(meta);

String legoBuildLabel(Map<String, dynamic>? meta) {
  final p = legoBuildProgress(meta);
  if (p == null) return 'Non monté';
  if (p >= 100) return 'Monté';
  if (p <= 0) return 'À monter';
  return 'Monté $p %';
}

Map<String, dynamic> legoBuildMetadataPatch(int progress) {
  final p = progress.clamp(0, 100);
  return {
    'build_progress': p,
    'is_built': p >= 100,
  };
}
