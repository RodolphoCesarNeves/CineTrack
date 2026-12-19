import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:cinetrack/data/app_data_store.dart';
import 'package:cinetrack/models/media_item.dart';
import 'package:cinetrack/models/season_episode.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    sqfliteFfiInit();
  });

  test('migrates legacy library, lists and episode progress atomically', () async {
    const item = MediaItem(
      id: 'tmdb:77',
      title: 'Série migrada',
      type: MediaType.series,
      totalEpisodes: 2,
      watchedEpisodes: 1,
      seasons: [
        Season(id: 's1', number: 1, name: 'Temporada 1', episodes: [
          Episode(id: 'e1', number: 1, name: 'Piloto', isWatched: true),
          Episode(id: 'e2', number: 2, name: 'Final'),
        ]),
      ],
    );
    SharedPreferences.setMockInitialValues({
      'cinetrack.media_items.v1': jsonEncode([item.toJson()]),
      'cinetrack.user_lists.v1': jsonEncode([
        {'id': 'list-1', 'name': 'Minha lista', 'item_ids': ['tmdb:77']},
      ]),
    });

    final store = SqliteAppDataStore(
      databaseFactory: databaseFactoryFfi,
      databasePath: inMemoryDatabasePath,
    );
    await store.initialize();

    final restoredItems = await store.loadItems();
    final restoredLists = await store.loadLists();
    expect(restoredItems, hasLength(1));
    expect(restoredItems.single.seasons.single.episodes.first.isWatched, isTrue);
    expect(restoredItems.single.seasons.single.episodes.last.isWatched, isFalse);
    expect(restoredLists.single['name'], 'Minha lista');

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('cinetrack.media_items.v1'), isNull);
    expect(prefs.getString('cinetrack.user_lists.v1'), isNull);
    await store.close();
  });

  test('does not delete legacy preferences when migration fails', () async {
    SharedPreferences.setMockInitialValues({
      'cinetrack.media_items.v1': '{invalid',
    });
    final store = SqliteAppDataStore(
      databaseFactory: databaseFactoryFfi,
      databasePath: inMemoryDatabasePath,
    );
    await expectLater(store.initialize(), throwsFormatException);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('cinetrack.media_items.v1'), '{invalid');
    await store.close();
  });
}
