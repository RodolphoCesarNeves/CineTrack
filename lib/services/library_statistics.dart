import '../models/media_item.dart';

/// Estatísticas calculadas exclusivamente a partir dos dados locais da biblioteca.
class LibraryStatistics {
  const LibraryStatistics({
    required this.totalTitles,
    required this.movieCount,
    required this.seriesCount,
    required this.watchedMovies,
    required this.completedSeries,
    required this.watchedEpisodes,
    required this.totalEpisodes,
    required this.favoriteCount,
    required this.knownWatchedMinutes,
    required this.titlesWithKnownRuntime,
  });

  final int totalTitles;
  final int movieCount;
  final int seriesCount;
  final int watchedMovies;
  final int completedSeries;
  final int watchedEpisodes;
  final int totalEpisodes;
  final int favoriteCount;
  final int knownWatchedMinutes;
  final int titlesWithKnownRuntime;

  double get episodeProgress =>
      totalEpisodes == 0 ? 0 : (watchedEpisodes / totalEpisodes).clamp(0, 1).toDouble();
  
  static LibraryStatistics fromItems(Iterable<MediaItem> source) {
    final items = source.toList(growable: false);
    var movies = 0;
    var series = 0;
    var watchedMovies = 0;
    var completedSeries = 0;
    var watchedEpisodes = 0;
    var totalEpisodes = 0;
    var favorites = 0;
    var knownMinutes = 0;
    var knownRuntimeTitles = 0;

    for (final item in items) {
      if (item.isFavorite) favorites++;
      if (item.type == MediaType.movie) {
        movies++;
        if (item.isWatched) {
          watchedMovies++;
          if (item.runtimeMinutes != null && item.runtimeMinutes! > 0) {
            knownMinutes += item.runtimeMinutes!;
            knownRuntimeTitles++;
          }
        }
        continue;
      }

      series++;
      final hasEpisodeDetails = item.seasons.any((season) => season.episodes.isNotEmpty);
      final itemTotal = hasEpisodeDetails
          ? item.computedTotalEpisodes
          : item.totalEpisodes;
      final itemWatched = hasEpisodeDetails
          ? item.computedWatchedEpisodes
          : item.watchedEpisodes.clamp(0, itemTotal).toInt();
      totalEpisodes += itemTotal;
      watchedEpisodes += itemWatched;
      if (itemTotal > 0 && itemWatched >= itemTotal) completedSeries++;

      if (hasEpisodeDetails) {
        for (final episode in item.seasons.expand((season) => season.episodes)) {
          final runtime = episode.runtimeMinutes;
          if (episode.isWatched && runtime != null && runtime > 0) {
            knownMinutes += runtime;
            knownRuntimeTitles++;
          }
        }
      }
    }

    return LibraryStatistics(
      totalTitles: items.length,
      movieCount: movies,
      seriesCount: series,
      watchedMovies: watchedMovies,
      completedSeries: completedSeries,
      watchedEpisodes: watchedEpisodes,
      totalEpisodes: totalEpisodes,
      favoriteCount: favorites,
      knownWatchedMinutes: knownMinutes,
      titlesWithKnownRuntime: knownRuntimeTitles,
    );
  }
}
