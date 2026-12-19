import 'package:flutter_test/flutter_test.dart';
import 'package:cinetrack/services/backup_service.dart';
void main() {
  final service = BackupService();
  Map<String,dynamic> row(String id,String value)=>{'id':id,'value':value,'updated_at':'2026-12-19T12:00:00Z'};
  test('round-trips versioned JSON backup', () {
    final doc=service.createDocument(collections:{'media_items':[row('m1','Série')]},now:DateTime.utc(2026,12,19));
    final read=service.decode(service.encode(doc));
    expect(read['schema_version'],BackupService.currentSchemaVersion);
    expect((read['media_items'] as List).single['id'],'m1');
  });
  test('rejects malformed JSON and unsupported schema versions', () {
    expect(()=>service.decode('{broken'),throwsA(isA<BackupFormatException>()));
    final doc=service.createDocument(collections:{},now:DateTime.utc(2026));
    doc['schema_version']=88;
    expect(()=>service.validate(doc),throwsA(isA<BackupFormatException>()));
  });
  test('merges records and prefers local on timestamp tie', () {
    final local=service.createDocument(collections:{'media_items':[row('m1','local')]},now:DateTime.utc(2026,12,19));
    final remote=service.createDocument(collections:{'media_items':[row('m1','remote'),row('m2','remote-only')]},now:DateTime.utc(2026,12,18));
    final result=service.mergeDocuments(local:local,remote:remote);
    final entries=(result['media_items'] as List).cast<Map<String,dynamic>>();
    expect(entries,hasLength(2));
    expect(entries.singleWhere((e)=>e['id']=='m1')['value'],'local');
    expect(entries.singleWhere((e)=>e['id']=='m2')['value'],'remote-only');
  });
  test('rejects records missing ids or updated_at', () {
    final doc=service.createDocument(collections:{},now:DateTime.utc(2026));
    doc['ratings']=[{'rating':5}];
    expect(()=>service.validate(doc),throwsA(isA<BackupFormatException>()));
  });
}
