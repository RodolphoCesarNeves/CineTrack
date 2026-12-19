import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:cinetrack/models/media_item.dart';
import 'package:cinetrack/providers/app_state.dart';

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
  });

  test('library and theme survive AppState recreation', () async {
    final first = AppState();
    await first.ready;
    await first.toggleTheme();
    await first.toggleMovieWatched('tmdb:2001');
    await first.addMedia(const MediaItem(
      id: 'tmdb:3001',
      title: 'Novo filme',
      type: MediaType.movie,
      year: 2026,
    ));

    final second = AppState();
    await second.ready;

    expect(second.themeMode, ThemeMode.light);
    expect(second.items.map((item) => item.id), contains('tmdb:3001'));
    expect(second.items.singleWhere((item) => item.id == 'tmdb:2001').isWatched, isTrue);
    expect(second.watchedMovies, 1);
  });

  test('removing an item is persisted', () async {
    final first = AppState();
    await first.ready;
    await first.removeMedia('tmdb:2001');

    final second = AppState();
    await second.ready;
    expect(second.items.any((item) => item.id == 'tmdb:2001'), isFalse);
  });
}
