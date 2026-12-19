/// Deterministic, idempotent record merge. Latest updated_at wins; local wins ties.
/// Deletions must be represented as tombstone records (deleted_at).
class BackupMerge {
  static Map<String, dynamic> mergeRecords({required List<Map<String, dynamic>> local,
    required List<Map<String, dynamic>> remote, required String idField}) {
    final merged = <String, Map<String, dynamic>>{};
    for (final item in remote) { final id = item[idField]; if (id != null) merged[id.toString()] = Map.of(item); }
    var localNewer = 0, remoteNewer = 0, tied = 0;
    for (final item in local) {
      final id = item[idField]; if (id == null) continue;
      final key = id.toString(), current = merged[key];
      if (current == null) { merged[key] = Map.of(item); localNewer++; continue; }
      final cmp = _date(item['updated_at']).compareTo(_date(current['updated_at']));
      if (cmp >= 0) { merged[key] = Map.of(item); if (cmp > 0) { localNewer++; } else { tied++; } } else { remoteNewer++; }
    }
    return {'records': merged.values.toList(growable: false), 'local_newer': localNewer, 'remote_newer': remoteNewer, 'unchanged_or_tied': tied};
  }
  static DateTime _date(dynamic value) => DateTime.tryParse(value?.toString() ?? '') ?? DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
}
