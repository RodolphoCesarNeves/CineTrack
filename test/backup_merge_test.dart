import 'package:flutter_test/flutter_test.dart';
import 'package:cinetrack/services/backup_merge.dart';

void main() {
  group('BackupMerge', () {
    test('keeps newest record per id and records unique to both sides', () {
      final result = BackupMerge.mergeRecords(idField: 'id', local: [
        {'id':'a','value':'local-new','updated_at':'2026-12-19T12:00:00Z'},
        {'id':'c','value':'local-only','updated_at':'2026-12-19T12:00:00Z'}
      ], remote: [
        {'id':'a','value':'remote-old','updated_at':'2026-12-19T11:00:00Z'},
        {'id':'b','value':'remote-only','updated_at':'2026-12-19T12:00:00Z'}
      ]);
      final rows = (result['records'] as List).cast<Map<String, dynamic>>();
      expect(rows.map((e) => e['id']).toSet(), {'a','b','c'});
      expect(rows.singleWhere((e) => e['id'] == 'a')['value'], 'local-new');
      expect(result['local_newer'], 2);
    });

    test('local wins timestamp ties', () {
      final result = BackupMerge.mergeRecords(idField: 'id', local: [
        {'id':'x','value':'local','updated_at':'2026-12-19T12:00:00Z'}
      ], remote: [
        {'id':'x','value':'remote','updated_at':'2026-12-19T12:00:00Z'}
      ]);
      expect((result['records'] as List).single['value'], 'local');
    });

    test('ignores rows without stable ids', () {
      final result = BackupMerge.mergeRecords(idField: 'id', local: [
        {'value':'no-id'}
      ], remote: []);
      expect(result['records'], isEmpty);
    });

    test('preserves deletion tombstones as versioned records', () {
      final deleted = {
        'id': 'x',
        'updated_at': '2026-12-19T12:00:00Z',
        'deleted_at': '2026-12-19T12:00:00Z',
      };
      final old = {'id': 'x', 'updated_at': '2026-12-19T11:00:00Z', 'title': 'old'};
      final result = BackupMerge.mergeRecords(idField: 'id', local: [deleted], remote: [old]);
      final record = (result['records'] as List).single as Map<String, dynamic>;
      expect(BackupMerge.isDeleted(record), isTrue);
    });
  });
}
