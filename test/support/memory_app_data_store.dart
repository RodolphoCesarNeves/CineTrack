import 'package:cinetrack/data/app_data_store.dart';
import 'package:cinetrack/models/media_item.dart';

class MemoryAppDataStore implements AppDataStore {
  List<MediaItem> items = [];
  List<Map<String, dynamic>> lists = [];
  @override Future<void> initialize() async {}
  @override Future<List<MediaItem>> loadItems() async => List.of(items);
  @override Future<void> saveItems(List<MediaItem> value) async { items = List.of(value); }
  @override Future<List<Map<String, dynamic>>> loadLists() async => lists.map((row) => Map<String, dynamic>.from(row)).toList();
  @override Future<void> saveLists(List<Map<String, dynamic>> value) async { lists = value.map((row) => Map<String, dynamic>.from(row)).toList(); }
}
