import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:cinetrack/services/backup_file_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('com.rodolphocesar.cinetrack/backup');
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  String? externalContent;
  String? selectedUri;
  String? selectedName;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    externalContent = null;
    selectedUri = null;
    selectedName = null;
    messenger.setMockMethodCallHandler(channel, (call) async {
      switch (call.method) {
        case 'pickBackupDocument':
          if (externalContent == null) return null;
          return {'uri': selectedUri, 'content': externalContent, 'name': selectedName};
        case 'readBackupDocument':
          if (call.arguments['uri'] != selectedUri) throw PlatformException(code: 'read_failed');
          return externalContent;
        case 'writeBackupDocument':
          if (call.arguments['uri'] != selectedUri) throw PlatformException(code: 'write_failed');
          externalContent = call.arguments['content'] as String;
          return true;
        default:
          throw MissingPluginException();
      }
    });
  });

  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test('links selected external JSON and restores URI from preferences', () async {
    final original = jsonEncode({'schema_version': 2, 'media_items': []});
    externalContent = original;
    selectedUri = 'content://provider/document/backup';
    selectedName = 'cinetrack.json';
    final store = BackupFileStore();
    expect(await store.pickContent(), original);
    expect(await store.linkedPath, 'cinetrack.json');
    final restoredStore = BackupFileStore();
    expect(await restoredStore.readLinked(), original);
    expect(await restoredStore.linkedPath, 'cinetrack.json');
  });

  test('writes merged JSON to selected external document and verifies it', () async {
    externalContent = '{"schema_version":2,"media_items":[]}';
    selectedUri = 'content://provider/document/backup';
    selectedName = 'cinetrack.json';
    final store = BackupFileStore();
    await store.pickContent();
    const updated = '{"schema_version":2,"media_items":[{"id":"movie-1","is_watched":true}]}';
    await store.writeLinked(updated);
    expect(externalContent, updated);
    expect(await store.readLinked(), updated);
  });

  test('fails synchronization when no external document is linked', () async {
    final store = BackupFileStore();
    await expectLater(store.writeLinked('{}'), throwsA(isA<FileSystemException>()));
  });
}
