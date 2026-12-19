import 'package:flutter_test/flutter_test.dart';
import 'package:cinetrack/services/backup_service.dart';
import 'package:cinetrack/services/backup_merge.dart';

void main() {
  final service = BackupService();
  Map<String, dynamic> row(String id, String value, String updatedAt) =>
      {'id': id, 'value': value, 'updated_at': updatedAt};

  test('round-trips versioned JSON backup', () {
    final doc = service.createDocument(
      collections: {'media_items': [row('m1', 'Série', '2026-12-19T12:00:00Z')]},
      now: DateTime.utc(2026, 12, 19),
    );
    final read = service.decode(service.encode(doc));
    expect(read['schema_version'], BackupService.currentSchemaVersion);
    expect((read['media_items'] as List).single['id'], 'm1');
  });

  test('rejects malformed JSON and unsupported schema versions', () {
    expect(() => service.decode('{broken'), throwsA(isA<BackupFormatException>()));
    final doc = service.createDocument(collections: {}, now: DateTime.utc(2026));
    doc['schema_version'] = 88;
    expect(() => service.validate(doc), throwsA(isA<BackupFormatException>()));
  });

  test('merges records and prefers local on timestamp tie', () {
    final local = service.createDocument(collections: {
      'media_items': [row('m1', 'local', '2026-12-19T12:00:00Z')]
    }, now: DateTime.utc(2026, 12, 19));
    final remote = service.createDocument(collections: {
      'media_items': [
        row('m1', 'remote', '2026-12-19T12:00:00Z'),
        row('m2', 'remote-only', '2026-12-18T12:00:00Z'),
      ]
    }, now: DateTime.utc(2026, 12, 18));
    final result = service.mergeDocuments(local: local, remote: remote);
    final entries = (result['media_items'] as List).cast<Map<String, dynamic>>();
    expect(entries, hasLength(2));
    expect(entries.singleWhere((e) => e['id'] == 'm1')['value'], 'local');
    expect(entries.singleWhere((e) => e['id'] == 'm2')['value'], 'remote-only');
  });

  test('rejects records missing ids or updated_at and duplicate ids', () {
    final doc = service.createDocument(collections: {}, now: DateTime.utc(2026));
    doc['ratings'] = [{'rating': 5}];
    expect(() => service.validate(doc), throwsA(isA<BackupFormatException>()));
    doc['ratings'] = [
      row('r1', 'one', '2026-12-19T12:00:00Z'),
      row('r1', 'two', '2026-12-19T12:01:00Z'),
    ];
    expect(() => service.validate(doc), throwsA(isA<BackupFormatException>()));
  });

  test('newer tombstone wins over an older live record and is idempotent', () {
    final deletedAt = '2026-12-19T13:00:00Z';
    final local = service.createDocument(collections: {
      'tombstones': [{
        'id': 'm1', 'updated_at': deletedAt, 'deleted_at': deletedAt,
      }]
    }, now: DateTime.utc(2026, 12, 19, 13));
    final remote = service.createDocument(collections: {
      'media_items': [row('m1', 'must not return', '2026-12-19T12:00:00Z')]
    }, now: DateTime.utc(2026, 12, 19, 12));
    final merged = service.mergeDocuments(local: local, remote: remote);
    final tombstone = (merged['tombstones'] as List).single as Map<String, dynamic>;
    expect(BackupMerge.isDeleted(tombstone), isTrue);
    expect(merged['media_items'], isEmpty);
    expect((service.mergeDocuments(local: merged, remote: remote)['tombstones'] as List), hasLength(1));
  });

  test('rejects invalid deleted_at and credentials', () {
    final doc = service.createDocument(collections: {
      'tombstones': [{'id': 'm1', 'updated_at': '2026-12-19T12:00:00Z', 'deleted_at': 'bad'}]
    }, now: DateTime.utc(2026));
    expect(() => service.validate(doc), throwsA(isA<BackupFormatException>()));
    doc['tombstones'] = [];
    doc['preferences'] = {'tmdb_api_key': 'secret'};
    expect(() => service.validate(doc), throwsA(isA<BackupFormatException>()));
  });
}
