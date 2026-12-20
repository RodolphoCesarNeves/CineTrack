/// Deterministic, idempotent record merge. Latest updated_at wins; local wins ties.
/// Deletions remain as tombstones (deleted_at) until every replica has observed them.
class BackupMerge {
  static Map<String, dynamic> mergeRecords({
    required List<Map<String, dynamic>> local,
    required List<Map<String, dynamic>> remote,
    required String idField,
  }) {
    final merged = <String, Map<String, dynamic>>{};
    for (final item in remote) {
      final id = item[idField];
      if (id != null) merged[id.toString()] = Map<String, dynamic>.from(item);
    }
    var localNewer = 0, remoteNewer = 0, tied = 0;
    for (final item in local) {
      final id = item[idField];
      if (id == null) continue;
      final key = id.toString();
      final current = merged[key];
      if (current == null) {
        merged[key] = Map<String, dynamic>.from(item);
        localNewer++;
        continue;
      }
      final cmp = _date(item['updated_at']).compareTo(_date(current['updated_at']));
      if (cmp >= 0) {
        merged[key] = Map<String, dynamic>.from(item);
        if (cmp > 0) {
          localNewer++;
        } else {
          tied++;
        }
      } else {
        remoteNewer++;
      }
    }
    return {
      'records': merged.values.toList(growable: false),
      'local_newer': localNewer,
      'remote_newer': remoteNewer,
      'unchanged_or_tied': tied,
    };
  }

  /// A tombstone is a normal versioned record with deleted_at set. Its newer
  /// updated_at wins over an older live record, preventing resurrection.
  static bool isDeleted(Map<String, dynamic> record) =>
      record['deleted_at'] is String && DateTime.tryParse(record['deleted_at'] as String) != null;

  static DateTime _date(dynamic value) =>
      DateTime.tryParse(value?.toString() ?? '') ??
      DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
}
