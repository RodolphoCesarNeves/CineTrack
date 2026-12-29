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
  test('personal ratings persist independently from catalogue score', () async {
    final store = MemoryAppDataStore();
    final first = AppState(dataStore: store);
    await first.ready;
    await first.addMedia(const MediaItem(
      id: 'tmdb:rating-1',
      title: 'Filme avaliado',
      type: MediaType.movie,
    ));
    await first.rateMedia('tmdb:rating-1', 5);

    final second = AppState(dataStore: store);
    await second.ready;
    final restored = second.items.single;
    expect(restored.personalRating, 5);
    expect(restored.rating, isNull);
  });

  test('episode actions reject future release dates', () async {
    final state = AppState(dataStore: MemoryAppDataStore());
    await state.ready;
    final tomorrow = DateTime.now().add(const Duration(days: 2)).toIso8601String().substring(0, 10);
    const released = Episode(id: 'e1', number: 1, name: 'Já lançado', airDate: '2000-01-01');
    final future = Episode(id: 'e2', number: 2, name: 'Futuro');
    final futureWithDate = Episode(id: future.id, number: future.number, name: future.name, airDate: tomorrow);
    expect(state.isEpisodeReleased(released), isTrue);
    expect(state.isEpisodeReleased(futureWithDate), isFalse);
    expect(state.isEpisodeReleased(future), isFalse);
  });

}
