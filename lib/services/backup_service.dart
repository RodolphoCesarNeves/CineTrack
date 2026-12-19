import 'dart:convert';

import 'backup_merge.dart';

class BackupFormatException implements Exception {
  BackupFormatException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Versioned JSON validation and deterministic merge rules.
class BackupService {
  static const currentSchemaVersion = 2;
  static const maxBackupBytes = 20 * 1024 * 1024;
  static const recordCollections = <String>[
    'media_items', 'watch_progress', 'ratings', 'user_lists',
    'user_list_items', 'tombstones',
  ];

  Map<String, dynamic> createDocument({
    required Map<String, List<Map<String, dynamic>>> collections,
    Map<String, dynamic> preferences = const {},
    DateTime? now,
  }) {
    final timestamp = (now ?? DateTime.now().toUtc()).toUtc().toIso8601String();
    final result = <String, dynamic>{
      'schema_version': currentSchemaVersion,
      'last_updated_at': timestamp,
      'preferences': Map<String, dynamic>.from(preferences),
    };
    for (final collection in recordCollections) {
      result[collection] = (collections[collection] ?? const [])
          .map((item) => Map<String, dynamic>.from(item)).toList();
    }
    return result;
  }

  String encode(Map<String, dynamic> document) {
    validate(document);
    return const JsonEncoder.withIndent('  ').convert(document);
  }

  Map<String, dynamic> decode(String source) {
    if (utf8.encode(source).length > maxBackupBytes) {
      throw BackupFormatException('O arquivo excede o limite permitido.');
    }
    dynamic decoded;
    try {
      decoded = jsonDecode(source);
    } on FormatException {
      throw BackupFormatException('O arquivo não contém JSON válido.');
    }
    if (decoded is! Map<String, dynamic>) {
      throw BackupFormatException('A raiz do backup deve ser um objeto JSON.');
    }
    validate(decoded);
    return decoded;
  }

  void validate(Map<String, dynamic> document) {
    if (document['schema_version'] != currentSchemaVersion) {
      throw BackupFormatException('Versão de backup não suportada.');
    }
    if (document['last_updated_at'] is! String ||
        DateTime.tryParse(document['last_updated_at'] as String) == null) {
      throw BackupFormatException('Timestamp global ausente ou inválido.');
    }
    for (final collection in recordCollections) {
      final records = document[collection];
      if (records == null) continue;
      if (records is! List) throw BackupFormatException('Coleção inválida: $collection.');
      final ids = <String>{};
      for (final record in records) {
        if (record is! Map<String, dynamic> ||
            record['id'] == null ||
            record['updated_at'] is! String ||
            DateTime.tryParse(record['updated_at'] as String) == null) {
          throw BackupFormatException(
            'Registro inválido em $collection: id e updated_at são obrigatórios.',
          );
        }
        final id = record['id'].toString();
        if (!ids.add(id)) throw BackupFormatException('ID duplicado em $collection: $id.');
        if (record['deleted_at'] != null &&
            (record['deleted_at'] is! String ||
             DateTime.tryParse(record['deleted_at'] as String) == null)) {
          throw BackupFormatException('deleted_at inválido em $collection.');
        }
      }
    }
    if (document['preferences'] != null &&
        document['preferences'] is! Map<String, dynamic>) {
      throw BackupFormatException('Preferências inválidas.');
    }
    final json = jsonEncode(document).toLowerCase();
    for (final forbidden in [
      'tmdb_api_key', 'trakt_api_key', 'youtube_api_key',
      'api_secret', 'access_token',
    ]) {
      if (json.contains(forbidden)) {
        throw BackupFormatException('O backup não pode conter credenciais.');
      }
    }
  }

  Map<String, dynamic> mergeDocuments({
    required Map<String, dynamic> local,
    required Map<String, dynamic> remote,
  }) {
    validate(local);
    validate(remote);
    final result = <String, dynamic>{
      'schema_version': currentSchemaVersion,
      'last_updated_at': _newest(
        local['last_updated_at'] as String,
        remote['last_updated_at'] as String,
      ),
      'preferences': {
        ...?((remote['preferences'] as Map?)?.cast<String, dynamic>()),
        ...?((local['preferences'] as Map?)?.cast<String, dynamic>()),
      },
    };
    final summary = <String, int>{};
    for (final collection in recordCollections) {
      final merged = BackupMerge.mergeRecords(
        idField: 'id',
        local: ((local[collection] as List?) ?? const []).cast<Map<String, dynamic>>(),
        remote: ((remote[collection] as List?) ?? const []).cast<Map<String, dynamic>>(),
      );
      result[collection] = merged['records'];
      summary['${collection}_local_newer'] = merged['local_newer'] as int;
      summary['${collection}_remote_newer'] = merged['remote_newer'] as int;
    }
    final tombstones = (result['tombstones'] as List).cast<Map<String, dynamic>>();
    for (final collection in recordCollections.where((name) => name != 'tombstones')) {
      final records = (result[collection] as List).cast<Map<String, dynamic>>();
      result[collection] = records.where((record) {
        final deletion = tombstones.where((tombstone) =>
          (tombstone['record_id'] ?? tombstone['id']).toString() == record['id'].toString() &&
          (tombstone['collection'] == null || tombstone['collection'] == collection) &&
          BackupMerge.isDeleted(tombstone)).fold<DateTime?>(null, (latest, tombstone) {
            final deleted = DateTime.parse(tombstone['updated_at'] as String);
            return latest == null || deleted.isAfter(latest) ? deleted : latest;
          });
        if (deletion == null) return true;
        final updated = DateTime.parse(record['updated_at'] as String);
        return updated.isAfter(deletion);
      }).toList(growable: false);
    }
    result['_merge_summary'] = summary;
    return result;
  }

  String _newest(String a, String b) =>
      DateTime.parse(a).isAfter(DateTime.parse(b)) ? a : b;
}
