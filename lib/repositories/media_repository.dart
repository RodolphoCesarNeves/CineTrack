class Episode {
  const Episode({
    required this.id,
    required this.number,
    required this.name,
    this.overview = '',
    this.airDate,
    this.stillUrl,
    this.runtimeMinutes,
    this.isWatched = false,
  });

  final String id;
  final int number;
  final String name;
  final String overview;
  final String? airDate, stillUrl;
  final int? runtimeMinutes;
  final bool isWatched;

  bool get isReleased {
    final value = airDate;
    if (value == null || value.isEmpty) return false;
    final date = DateTime.tryParse(value);
    if (date == null) return false;
    final today = DateTime.now();
    return !date.isAfter(DateTime(today.year, today.month, today.day));
  }

  Episode copyWith({bool? isWatched}) => Episode(
    id: id, number: number, name: name, overview: overview,
    airDate: airDate, stillUrl: stillUrl, runtimeMinutes: runtimeMinutes,
    isWatched: isWatched ?? this.isWatched,
  );

  Map<String, dynamic> toJson() => {
    'id': id, 'number': number, 'name': name, 'overview': overview,
    'air_date': airDate, 'still_url': stillUrl, 'runtime_minutes': runtimeMinutes,
    'is_watched': isWatched,
  };

  factory Episode.fromJson(Map<String, dynamic> json) => Episode(
    id: json['id'] as String,
    number: (json['number'] as num).toInt(),
    name: json['name'] as String? ?? 'Episódio',
    overview: json['overview'] as String? ?? '',
    airDate: json['air_date'] as String?,
    stillUrl: json['still_url'] as String?,
    runtimeMinutes: (json['runtime_minutes'] as num?)?.toInt(),
    isWatched: json['is_watched'] as bool? ?? false,
  );
}

class Season {
  const Season({
    required this.id,
    required this.number,
    required this.name,
    this.episodes = const [],
  });

  final String id;
  final int number;
  final String name;
  final List<Episode> episodes;

  int get watchedCount => episodes.where((episode) => episode.isWatched).length;
  double get progress => episodes.isEmpty ? 0 : watchedCount / episodes.length;

  Season copyWith({List<Episode>? episodes}) => Season(
    id: id, number: number, name: name, episodes: episodes ?? this.episodes,
  );

  Map<String, dynamic> toJson() => {
    'id': id, 'number': number, 'name': name,
    'episodes': episodes.map((episode) => episode.toJson()).toList(),
  };

  factory Season.fromJson(Map<String, dynamic> json) => Season(
    id: json['id'] as String,
    number: (json['number'] as num).toInt(),
    name: json['name'] as String? ?? 'Temporada',
    episodes: (json['episodes'] as List? ?? const []).whereType<Map>()
      .map((row) => Episode.fromJson(Map<String, dynamic>.from(row))).toList(),
  );
}
