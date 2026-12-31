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
      endYear: 2026,
      status: 'Ended',
      certification: '16',
      totalEpisodes: 12,
      watchedEpisodes: 4,
      isFavorite: true,
    );

    final restored = MediaItem.fromJson(item.toJson());

    expect(restored.id, item.id);
    expect(restored.title, item.title);
    expect(restored.type, item.type);
    expect(restored.endYear, 2026);
    expect(restored.status, 'Ended');
    expect(restored.certification, '16');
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

  test('starting an unstarted series moves it to in-progress and persists the state', () async {
    final store = MemoryAppDataStore();
    final first = AppState(dataStore: store);
    await first.ready;
    await first.addMedia(const MediaItem(
      id: 'tmdb:series-start',
      title: 'Série para começar',
      type: MediaType.series,
      posterUrl: 'https://image.tmdb.org/t/p/w500/poster.jpg',
      overview: 'Sinopse da série',
      isFavorite: true,
    ));

    expect(first.unstartedSeries, hasLength(1));
    expect(first.inProgressSeries, isEmpty);

    await first.startSeries('tmdb:series-start');
    expect(first.unstartedSeries, isEmpty);
    expect(first.inProgressSeries.single.isStarted, isTrue);

    final restored = AppState(dataStore: store);
    await restored.ready;
    expect(restored.inProgressSeries.single.isStarted, isTrue);
    expect(restored.inProgressSeries.single.posterUrl, 'https://image.tmdb.org/t/p/w500/poster.jpg');
  });

  test('series are tracked by default and can be removed from TV Shows without deleting the library record', () async {
    final store = MemoryAppDataStore();
    final state = AppState(dataStore: store);
    await state.ready;
    await state.addMedia(const MediaItem(
      id: 'tmdb:tracked-series',
      title: 'Série acompanhada',
      type: MediaType.series,
    ));

    expect(state.trackedSeries.map((item) => item.id), ['tmdb:tracked-series']);
    await state.toggleSeriesTracking('tmdb:tracked-series');
    expect(state.trackedSeries, isEmpty);
    expect(state.items.single.title, 'Série acompanhada');

    final restored = AppState(dataStore: store);
    await restored.ready;
    expect(restored.trackedSeries, isEmpty);
    expect(restored.items.single.isTracked, isFalse);
  });

  test('watchlist is independent from favorites and watched state', () async {
    final state = AppState(dataStore: MemoryAppDataStore());
    await state.ready;
    await state.addMedia(const MediaItem(
      id: 'tmdb:603', title: 'Matrix', type: MediaType.movie,
    ));

    await state.toggleWatchlist('tmdb:603');
    expect(state.items.single.isWatchlisted, isTrue);
    expect(state.items.single.isFavorite, isFalse);
    expect(state.items.single.isWatched, isFalse);

    await state.toggleFavorite('tmdb:603');
    expect(state.items.single.isWatchlisted, isTrue);
    expect(state.favorites.map((item) => item.id), ['tmdb:603']);

    await state.toggleWatchlist('tmdb:603');
    expect(state.items.single.isWatchlisted, isFalse);
    expect(state.items.single.isFavorite, isTrue);
  });

  test('removing a title from a list does not remove the title or favorite state', () async {
    final state = AppState(dataStore: MemoryAppDataStore());
    await state.ready;
    await state.addMedia(const MediaItem(
      id: 'tmdb:603', title: 'Matrix', type: MediaType.movie, isFavorite: true,
    ));
    await state.createList('Favoritos pessoais');
    final listId = state.userLists.single['id'] as String;
    await state.toggleItemInList(listId, 'tmdb:603');
    expect(state.itemsInList(listId), hasLength(1));

    await state.toggleItemInList(listId, 'tmdb:603');
    expect(state.itemsInList(listId), isEmpty);
    expect(state.items.single.isFavorite, isTrue);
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
