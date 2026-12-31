import 'package:flutter_test/flutter_test.dart';
import 'package:cinetrack/models/media_item.dart';
import 'package:cinetrack/models/season_episode.dart';

void main() {
  test('episode watch state round-trips with its parent media item', () {
    const item = MediaItem(
      id: 'tmdb:100',
      title: 'Série de teste',
      type: MediaType.series,
      seasons: [
        Season(id: 'tmdb:10', number: 1, name: 'Temporada 1', episodes: [
          Episode(id: 'tmdb:101', number: 1, name: 'Piloto', isWatched: true),
          Episode(id: 'tmdb:102', number: 2, name: 'Segundo episódio'),
        ]),
      ],
      totalEpisodes: 2,
      watchedEpisodes: 1,
    );
    final restored = MediaItem.fromJson(item.toJson());
    expect(restored.seasons.single.episodes.first.isWatched, isTrue);
    expect(restored.seasons.single.episodes.last.isWatched, isFalse);
    expect(restored.computedTotalEpisodes, 2);
    expect(restored.computedWatchedEpisodes, 1);
    expect(restored.progress, 0.5);
  });

  test('episode still image survives JSON persistence', () {
    const episode = Episode(
      id: 'tmdb:101', number: 1, name: 'Piloto',
      stillUrl: 'https://image.tmdb.org/t/p/w300/still.jpg',
    );
    final restored = Episode.fromJson(episode.toJson());
    expect(restored.stillUrl, episode.stillUrl);
  });

  test('genre IDs and personal rating survive JSON persistence', () {
    const item = MediaItem(
      id: 'tmdb:200', title: 'Filme', type: MediaType.movie,
      genreIds: [28, 878], personalRating: 4,
    );
    final restored = MediaItem.fromJson(item.toJson());
    expect(restored.genreIds, [28, 878]);
    expect(restored.personalRating, 4);
  });

  test('episodes are only eligible for watch marking after their release date', () {
    final yesterday = DateTime.now().subtract(const Duration(days: 1)).toIso8601String().substring(0, 10);
    expect(Episode(id: 'old', number: 1, name: 'Lançado', airDate: yesterday).isReleased, isTrue);
    expect(const Episode(id: 'new', number: 2, name: 'Futuro', airDate: '2099-01-01').isReleased, isFalse);
    expect(const Episode(id: 'unknown', number: 3, name: 'Sem data').isReleased, isFalse);
  });

  test('season progress is derived from episode states', () {
    const season = Season(id: 's1', number: 1, name: 'Temporada 1', episodes: [
      Episode(id: 'e1', number: 1, name: 'Um', isWatched: true),
      Episode(id: 'e2', number: 2, name: 'Dois'),
    ]);
    expect(season.watchedCount, 1);
    expect(season.progress, 0.5);
  });
}
