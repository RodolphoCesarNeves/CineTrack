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
    this.endYear,
    this.status,
    this.certification,
    this.rating,
    this.voteCount,
    this.providerNames = const [],
    this.providerLogoUrls = const [],
    this.personalRating,
    this.genreIds = const [],
    this.runtimeMinutes,
    this.totalEpisodes = 0,
    this.watchedEpisodes = 0,
    this.isFavorite = false,
    this.isWatched = false,
    this.isWatchlisted = false,
    this.isStarted = false,
    this.isTracked = true,
    this.seasons = const [],
    this.createdAt,
    this.updatedAt,
  });

  final String id, title, overview;
  final MediaType type;
  final String? posterUrl, backdropUrl;
  final int? year, endYear, runtimeMinutes;
  final String? status, certification;
  final double? rating;
  final int? voteCount;
  final List<String> providerNames, providerLogoUrls;
  /// User's own 1–5 star rating, separate from the catalogue score.
  final int? personalRating;
  final List<int> genreIds;
  final int totalEpisodes, watchedEpisodes;
  final bool isFavorite, isWatched, isWatchlisted, isStarted, isTracked;
  final List<Season> seasons;
  final DateTime? createdAt, updatedAt;

  int get computedTotalEpisodes => seasons.fold(0, (sum, season) => sum + season.episodes.length);
  int get computedWatchedEpisodes => seasons.fold(0, (sum, season) => sum + season.watchedCount);

  double get progress => totalEpisodes == 0
      ? (isWatched ? 1 : 0)
      : (watchedEpisodes / totalEpisodes).clamp(0, 1).toDouble();

  Map<String, dynamic> toJson() => {
    'id': id, 'title': title, 'type': type.name, 'overview': overview,
    'poster_url': posterUrl, 'backdrop_url': backdropUrl, 'year': year, 'end_year': endYear,
    'status': status, 'certification': certification,
    'rating': rating, 'vote_count': voteCount, 'provider_names': providerNames, 'provider_logo_urls': providerLogoUrls, 'personal_rating': personalRating, 'genre_ids': genreIds,
    'runtime_minutes': runtimeMinutes, 'total_episodes': totalEpisodes,
    'watched_episodes': watchedEpisodes, 'is_favorite': isFavorite,
    'is_watched': isWatched, 'is_watchlisted': isWatchlisted, 'is_started': isStarted, 'is_tracked': isTracked,
    'seasons': seasons.map((season) => season.toJson()).toList(),
    if (createdAt != null) 'created_at': createdAt!.toUtc().toIso8601String(),
    if (updatedAt != null) 'updated_at': updatedAt!.toUtc().toIso8601String(),
  };

  factory MediaItem.fromJson(Map<String, dynamic> json) => MediaItem(
    id: json['id'] as String,
    title: json['title'] as String,
    type: MediaType.values.firstWhere((value) => value.name == json['type']),
    overview: json['overview'] as String? ?? '',
    posterUrl: json['poster_url'] as String?,
    backdropUrl: json['backdrop_url'] as String?,
    year: json['year'] as int?,
    endYear: (json['end_year'] as num?)?.toInt(),
    status: json['status'] as String?,
    certification: json['certification'] as String?,
    rating: (json['rating'] as num?)?.toDouble(),
    voteCount: (json['vote_count'] as num?)?.toInt(),
    providerNames: (json['provider_names'] as List? ?? const []).whereType<String>().toList(),
    providerLogoUrls: (json['provider_logo_urls'] as List? ?? const []).whereType<String>().toList(),
    personalRating: (json['personal_rating'] as num?)?.toInt(),
    genreIds: (json['genre_ids'] as List? ?? const []).whereType<num>().map((v) => v.toInt()).toList(),
    runtimeMinutes: json['runtime_minutes'] as int?,
    totalEpisodes: (json['total_episodes'] as num?)?.toInt() ?? 0,
    watchedEpisodes: (json['watched_episodes'] as num?)?.toInt() ?? 0,
    isFavorite: json['is_favorite'] as bool? ?? false,
    isWatched: json['is_watched'] as bool? ?? false,
    isWatchlisted: json['is_watchlisted'] as bool? ?? false,
    isStarted: json['is_started'] as bool? ?? false,
    isTracked: json['is_tracked'] as bool? ?? json['type'] == 'series',
    seasons: (json['seasons'] as List? ?? const []).whereType<Map>()
        .map((row) => Season.fromJson(Map<String, dynamic>.from(row))).toList(),
    createdAt: DateTime.tryParse(json['created_at'] as String? ?? ''),
    updatedAt: DateTime.tryParse(json['updated_at'] as String? ?? ''),
  );

  MediaItem copyWith({
    String? overview,
    String? posterUrl,
    String? backdropUrl,
    int? watchedEpisodes,
    int? endYear,
    String? status,
    String? certification,
    int? totalEpisodes,
    bool? isFavorite,
    bool? isWatched,
    bool? isWatchlisted,
    bool? isStarted,
    bool? isTracked,
    int? personalRating,
    int? voteCount,
    List<String>? providerNames,
    List<String>? providerLogoUrls,
    List<int>? genreIds,
    List<Season>? seasons,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) => MediaItem(
    id: id, title: title, type: type,
    overview: overview ?? this.overview,
    posterUrl: posterUrl ?? this.posterUrl,
    backdropUrl: backdropUrl ?? this.backdropUrl,
    year: year, endYear: endYear ?? this.endYear, status: status ?? this.status,
    certification: certification ?? this.certification, rating: rating, voteCount: voteCount ?? this.voteCount, providerNames: providerNames ?? this.providerNames, providerLogoUrls: providerLogoUrls ?? this.providerLogoUrls, personalRating: personalRating ?? this.personalRating, genreIds: genreIds ?? this.genreIds, runtimeMinutes: runtimeMinutes,
    totalEpisodes: totalEpisodes ?? this.totalEpisodes,
    watchedEpisodes: watchedEpisodes ?? this.watchedEpisodes,
    isFavorite: isFavorite ?? this.isFavorite,
    isWatched: isWatched ?? this.isWatched,
    isWatchlisted: isWatchlisted ?? this.isWatchlisted,
    isStarted: isStarted ?? this.isStarted,
    isTracked: isTracked ?? this.isTracked,
    seasons: seasons ?? this.seasons,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
  );
}
