import 'season_episode.dart';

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
    this.seasons = const [],
  });

  final String id, title, overview;
  final MediaType type;
  final String? posterUrl, backdropUrl;
  final int? year, runtimeMinutes;
  final int totalEpisodes, watchedEpisodes;
  final bool isFavorite, isWatched;
  final List<Season> seasons;

  int get computedTotalEpisodes => seasons.fold(0, (sum, season) => sum + season.episodes.length);
  int get computedWatchedEpisodes => seasons.fold(0, (sum, season) => sum + season.watchedCount);

  double get progress => totalEpisodes == 0
      ? (isWatched ? 1 : 0)
      : (watchedEpisodes / totalEpisodes).clamp(0, 1).toDouble();

  Map<String, dynamic> toJson() => {
    'id': id, 'title': title, 'type': type.name, 'overview': overview,
    'poster_url': posterUrl, 'backdrop_url': backdropUrl, 'year': year,
    'runtime_minutes': runtimeMinutes, 'total_episodes': totalEpisodes,
    'watched_episodes': watchedEpisodes, 'is_favorite': isFavorite,
    'is_watched': isWatched,
    'seasons': seasons.map((season) => season.toJson()).toList(),
  };

  factory MediaItem.fromJson(Map<String, dynamic> json) => MediaItem(
    id: json['id'] as String,
    title: json['title'] as String,
    type: MediaType.values.firstWhere((value) => value.name == json['type']),
    overview: json['overview'] as String? ?? '',
    posterUrl: json['poster_url'] as String?,
    backdropUrl: json['backdrop_url'] as String?,
    year: json['year'] as int?,
    runtimeMinutes: json['runtime_minutes'] as int?,
    totalEpisodes: (json['total_episodes'] as num?)?.toInt() ?? 0,
    watchedEpisodes: (json['watched_episodes'] as num?)?.toInt() ?? 0,
    isFavorite: json['is_favorite'] as bool? ?? false,
    isWatched: json['is_watched'] as bool? ?? false,
    seasons: (json['seasons'] as List? ?? const []).whereType<Map>().map((row) => Season.fromJson(Map<String, dynamic>.from(row))).toList(),
  );

  MediaItem copyWith({
    String? overview,
    String? posterUrl,
    String? backdropUrl,
    int? watchedEpisodes,
    int? totalEpisodes,
    bool? isFavorite,
    bool? isWatched,
    List<Season>? seasons,
  }) => MediaItem(
    id: id, title: title, type: type,
    overview: overview ?? this.overview,
    posterUrl: posterUrl ?? this.posterUrl,
    backdropUrl: backdropUrl ?? this.backdropUrl,
    year: year, runtimeMinutes: runtimeMinutes,
    totalEpisodes: totalEpisodes ?? this.totalEpisodes,
    watchedEpisodes: watchedEpisodes ?? this.watchedEpisodes,
    isFavorite: isFavorite ?? this.isFavorite,
    isWatched: isWatched ?? this.isWatched,
    seasons: seasons ?? this.seasons,
  );
}
