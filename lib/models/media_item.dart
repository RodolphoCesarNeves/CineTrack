enum MediaType { series, movie }

class MediaItem {
  const MediaItem({
    required this.id,
    required this.title,
    required this.type,
    this.overview = '',
    this.posterUrl,
    this.backdropUrl,
    this.year,
    this.runtimeMinutes,
    this.totalEpisodes = 0,
    this.watchedEpisodes = 0,
    this.isFavorite = false,
    this.isWatched = false,
  });

  final String id, title, overview;
  final MediaType type;
  final String? posterUrl, backdropUrl;
  final int? year, runtimeMinutes;
  final int totalEpisodes, watchedEpisodes;
  final bool isFavorite, isWatched;

  double get progress => totalEpisodes == 0
      ? (isWatched ? 1 : 0)
      : (watchedEpisodes / totalEpisodes).clamp(0, 1).toDouble();

  MediaItem copyWith({
    String? overview,
    String? posterUrl,
    String? backdropUrl,
    int? watchedEpisodes,
    bool? isFavorite,
    bool? isWatched,
  }) => MediaItem(
    id: id, title: title, type: type,
    overview: overview ?? this.overview,
    posterUrl: posterUrl ?? this.posterUrl,
    backdropUrl: backdropUrl ?? this.backdropUrl,
    year: year, runtimeMinutes: runtimeMinutes,
    totalEpisodes: totalEpisodes,
    watchedEpisodes: watchedEpisodes ?? this.watchedEpisodes,
    isFavorite: isFavorite ?? this.isFavorite,
    isWatched: isWatched ?? this.isWatched,
  );
}
