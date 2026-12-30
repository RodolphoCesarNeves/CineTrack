import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:cinetrack/models/media_item.dart';
import 'package:cinetrack/models/season_episode.dart';
import 'package:cinetrack/providers/app_state.dart';
import 'support/memory_app_data_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('media item JSON round trip preserves tracking fields', () {
    const item = MediaItem(
      id: 'tmdb:42',
      title: 'Exemplo',
      type: MediaType.series,
      year: 2025,
      totalEpisodes: 12,
      watchedEpisodes: 4,
      isFavorite: true,
    );

    final restored = MediaItem.fromJson(item.toJson());

    expect(restored.id, item.id);
    expect(restored.title, item.title);
    expect(restored.type, item.type);
    expect(restored.progress, closeTo(1 / 3, 0.0001));
    expect(restored.isFavorite, isTrue);
    expect(restored.createdAt, isNull);
    expect(restored.updatedAt, isNull);
  });

  test('library and theme survive AppState recreation', () async {
    final store = MemoryAppDataStore();
    final first = AppState(dataStore: store);
    await first.ready;
    await first.addMedia(const MediaItem(id: 'tmdb:2001', title: 'Duna: Parte Dois', type: MediaType.movie));
    expect(first.items.single.createdAt, isNotNull);
    expect(first.items.single.updatedAt, isNotNull);
    await first.toggleTheme();
    await first.toggleMovieWatched('tmdb:2001');
    await first.addMedia(const MediaItem(
      id: 'tmdb:3001',
      title: 'Novo filme',
      type: MediaType.movie,
      year: 2026,
    ));

    final second = AppState(dataStore: store);
    await second.ready;

    expect(second.themeMode, ThemeMode.light);
    expect(second.items.map((item) => item.id), contains('tmdb:3001'));
    expect(second.items.singleWhere((item) => item.id == 'tmdb:2001').isWatched, isTrue);
    expect(second.watchedMovies, 1);
  });

  test('season and series actions never mark episodes before release', () async {
    final store = MemoryAppDataStore();
    final state = AppState(dataStore: store);
    await state.ready;
    final yesterday = DateTime.now().subtract(const Duration(days: 2)).toIso8601String().substring(0, 10);
    final tomorrow = DateTime.now().add(const Duration(days: 2)).toIso8601String().substring(0, 10);
    await state.addMedia(MediaItem(
      id: 'tmdb:series-1',
      title: 'Série teste',
      type: MediaType.series,
      seasons: [
        Season(id: 's1', number: 1, name: 'Temporada 1', episodes: [
          Episode(id: 'e1', number: 1, name: 'Já lançado', airDate: yesterday),
          Episode(id: 'e2', number: 2, name: 'Futuro', airDate: tomorrow),
        ]),
      ],
    ));

    await state.markSeasonWatched('tmdb:series-1', 's1', true);
    var episodes = state.items.single.seasons.single.episodes;
    expect(episodes[0].isWatched, isTrue);
    expect(episodes[1].isWatched, isFalse);

    await state.markSeriesWatched('tmdb:series-1', false);
    episodes = state.items.single.seasons.single.episodes;
    expect(episodes[0].isWatched, isFalse);
    expect(episodes[1].isWatched, isFalse);
  });

  test('removing an item is persisted', () async {
    final store = MemoryAppDataStore();
    final first = AppState(dataStore: store);
    await first.addMedia(const MediaItem(id: 'tmdb:2001', title: 'Duna: Parte Dois', type: MediaType.movie));
    await first.ready;
    await first.removeMedia('tmdb:2001');

    final second = AppState(dataStore: store);
    await second.ready;
    expect(second.items.any((item) => item.id == 'tmdb:2001'), isFalse);
    await Future<void>.delayed(Duration.zero);
    final prefs = await SharedPreferences.getInstance();
    final tombstones = prefs.getString('cinetrack.backup.tombstones.v1');
    expect(tombstones, contains('tmdb:2001'));
    expect(tombstones, contains('media_items'));
  });
}
