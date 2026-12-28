import 'package:flutter_test/flutter_test.dart';
import 'package:cinetrack/models/media_item.dart';
import 'package:cinetrack/models/season_episode.dart';
import 'package:cinetrack/services/library_statistics.dart';

void main() {
  test('calculates movies, episode progress, favorites and known runtime', () {
    const items = [
      MediaItem(
        id: 'movie:1',
        title: 'Filme assistido',
        type: MediaType.movie,
        isWatched: true,
        isFavorite: true,
        runtimeMinutes: 120,
      ),
      MediaItem(
        id: 'movie:2',
        title: 'Filme sem duração',
        type: MediaType.movie,
        isWatched: true,
      ),
      MediaItem(
        id: 'series:1',
        title: 'Série em andamento',
        type: MediaType.series,
        seasons: [
          Season(id: 's1', number: 1, name: 'Temporada 1', episodes: [
            Episode(id: 'e1', number: 1, name: 'Piloto', isWatched: true, runtimeMinutes: 45),
            Episode(id: 'e2', number: 2, name: 'Segundo'),
          ]),
        ],
      ),
      MediaItem(
        id: 'series:2',
        title: 'Série concluída',
        type: MediaType.series,
        totalEpisodes: 3,
        watchedEpisodes: 3,
      ),
    ];

    final stats = LibraryStatistics.fromItems(items);

    expect(stats.totalTitles, 4);
    expect(stats.movieCount, 2);
    expect(stats.seriesCount, 2);
    expect(stats.watchedMovies, 2);
    expect(stats.completedSeries, 1);
    expect(stats.watchedEpisodes, 4);
    expect(stats.totalEpisodes, 5);
    expect(stats.favoriteCount, 1);
    expect(stats.knownWatchedMinutes, 165);
    expect(stats.titlesWithKnownRuntime, 2);
    expect(stats.episodeProgress, closeTo(0.8, 0.001));
  });

  test('does not invent a duration when no runtime metadata is available', () {
    const items = [
      MediaItem(id: 'm1', title: 'Sem duração', type: MediaType.movie, isWatched: true),
      MediaItem(id: 's1', title: 'Série sem episódios', type: MediaType.series),
    ];

    final stats = LibraryStatistics.fromItems(items);

    expect(stats.knownWatchedMinutes, 0);
    expect(stats.titlesWithKnownRuntime, 0);
    expect(stats.episodeProgress, 0);
  });

  test('prefers episode details over potentially stale aggregate counters', () {
    const item = MediaItem(
      id: 's1',
      title: 'Série',
      type: MediaType.series,
      totalEpisodes: 20,
      watchedEpisodes: 15,
      seasons: [
        Season(id: 's1-1', number: 1, name: 'Temporada 1', episodes: [
          Episode(id: 'e1', number: 1, name: 'Um', isWatched: true),
          Episode(id: 'e2', number: 2, name: 'Dois'),
        ]),
      ],
    );

    final stats = LibraryStatistics.fromItems([item]);

    expect(stats.totalEpisodes, 2);
    expect(stats.watchedEpisodes, 1);
  });
}
