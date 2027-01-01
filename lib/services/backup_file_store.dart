import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

/// Links the user-selected JSON through Android's Storage Access Framework.
/// The document itself (not an app-private copy) is the synchronization target.
class BackupFileStore {
  static const _channel = MethodChannel('com.rodolphocesar.cinetrack/backup');
  String? _linkedUri;
  String? _linkedName;

  Future<String?> get linkedPath async => _linkedName;

  Future<String?> pickContent() async {
    final selected = await _channel.invokeMapMethod<String, dynamic>('pickBackupDocument');
    if (selected == null) return null;
    final uri = selected['uri'] as String?;
    final content = selected['content'] as String?;
    final name = selected['name'] as String?;
    if (uri == null || content == null) {
      throw const FormatException('O Android não retornou um documento de backup válido.');
    }
    _linkedUri = uri;
    _linkedName = name ?? 'Backup JSON';
    return content;
  }

  Future<void> linkContent(String content) async {
    final uri = _linkedUri;
    if (uri == null) {
      throw const FileSystemException('Nenhum documento externo foi selecionado.');
    }
    await writeLinked(content);
  }

  Future<String?> readLinked() async {
    final uri = _linkedUri;
    if (uri == null) return null;
    return _channel.invokeMethod<String>('readBackupDocument', {'uri': uri});
  }

  Future<void> writeLinked(String content) async {
    final uri = _linkedUri;
    if (uri == null) {
      throw const FileSystemException('Nenhum documento externo está vinculado. Importe o JSON novamente.');
    }
    await _channel.invokeMethod<void>('writeBackupDocument', {'uri': uri, 'content': content});
    final persisted = await _channel.invokeMethod<String>('readBackupDocument', {'uri': uri});
    if (persisted == null || utf8.encode(persisted).length != utf8.encode(content).length ||
        persisted != content) {
      throw const FileSystemException('A validação da gravação do backup externo falhou.');
    }
  }

  Future<void> unlink() async {
    _linkedUri = null;
    _linkedName = null;
  }

  Future<void> shareExport(String content) async {
    final directory = await getTemporaryDirectory();
    final file = File(path.join(directory.path, 'cinetrack-backup.json'));
    await file.writeAsString(content, flush: true);
    await Share.shareXFiles([XFile(file.path)], text: 'Backup do CineTrack');
  }

  Future<Uint8List> readSelectedBytes() async {
    final content = await pickContent();
    if (content == null) {
      throw const FileSystemException('Seleção de arquivo cancelada.');
    }
    return Uint8List.fromList(utf8.encode(content));
  }
}
