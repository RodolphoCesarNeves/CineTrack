import 'dart:io';
import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Stores an app-owned copy of the selected JSON in persistent app storage.
/// The linked copy survives process restarts and is only replaced on explicit
/// import of another document. Export shares a copy without changing the link.
class BackupFileStore {
  static const _linkedPathKey = 'cinetrack.backup.linked_path.v1';
  static const _fileName = 'cinetrack-linked-backup.json';

  Future<String?> get linkedPath async =>
      (await SharedPreferences.getInstance()).getString(_linkedPathKey);

  Future<String?> pickContent() async {
    final selected = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['json'],
      withData: true,
    );
    if (selected == null || selected.files.isEmpty) return null;
    final file = selected.files.single;
    final bytes = file.bytes ?? (file.path == null ? null : await File(file.path!).readAsBytes());
    if (bytes == null) throw const FileSystemException('Não foi possível ler o arquivo selecionado.');
    return utf8.decode(bytes);
  }

  Future<void> linkContent(String content) async {
    final directory = await getApplicationSupportDirectory();
    final target = File(path.join(directory.path, _fileName));
    await target.parent.create(recursive: true);
    await target.writeAsString(content, flush: true);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_linkedPathKey, target.path);
  }

  Future<String?> readLinked() async {
    final current = await linkedPath;
    if (current == null) return null;
    final file = File(current);
    if (!await file.exists()) return null;
    return file.readAsString();
  }

  Future<void> writeLinked(String content) async {
    final current = await linkedPath;
    if (current == null) throw const FileSystemException('Nenhum backup está vinculado.');
    final file = File(current);
    await file.parent.create(recursive: true);
    await file.writeAsString(content, flush: true);
  }

  Future<void> unlink() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_linkedPathKey);
  }

  Future<void> shareExport(String content) async {
    final directory = await getTemporaryDirectory();
    final file = File(path.join(directory.path, 'cinetrack-backup.json'));
    await file.writeAsString(content, flush: true);
    await Share.shareXFiles([XFile(file.path)], text: 'Backup do CineTrack');
  }

  Future<Uint8List> readSelectedBytes() async {
    final selected = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['json'],
      withData: true,
    );
    if (selected == null || selected.files.isEmpty) {
      throw const FileSystemException('Seleção de arquivo cancelada.');
    }
    final file = selected.files.single;
    final bytes = file.bytes ?? (file.path == null ? null : await File(file.path!).readAsBytes());
    if (bytes == null) throw const FileSystemException('Não foi possível ler o arquivo selecionado.');
    return bytes;
  }
}
