import '../models/media_item.dart';
import '../models/season_episode.dart';
import '../services/media_api_client.dart';

/// Cascading catalogue search. YouTube is deliberately excluded from catalogue
/// fallback: it is a video/trailer provider, not a source of canonical media.
class MediaRepository {
  static const defaultWorkerBaseUrl = 'https://cinetrack.meujardim-ai.workers.dev';

  MediaRepository({
    required this.client,
    this.traktClientId = '',
    this.workerBaseUrl = defaultWorkerBaseUrl,
  });

  final MediaApiClient client;
  final String traktClientId;
  final String workerBaseUrl;

  Future<Map<String, dynamic>?> search(String query, {String type = 'multi', int? year, int? genreId, String? certification, String sortBy = 'popular'}) async {
    final term = query.trim();
    if (term.isEmpty && year == null) return {'_error': 'yearRequired'};

    String? failure;
    try {
      final tmdbType = switch (type) {
        'series' || 'show' => 'tv',
        _ => type,
      };
      final data = await client.getJsonStrict(
        '$workerBaseUrl/api/search',
        query: {
          'q': term,
          'type': tmdbType,
          if (year != null) 'year': year,
          if (genreId != null) 'genre': genreId,
          if (certification != null && certification != 'Todos') 'certification': certification,
          'sort': sortBy == 'rating' ? 'rating' : 'popular',
        },
      );
      if (_has(data, 'results')) return _tag(data, 'tmdb');
    } on MediaApiException catch (error) {
      failure = error.failure.name;
    }

    if (traktClientId.isNotEmpty) {
      final traktType = type == 'movie' || type == 'show' ? type : 'show,movie';
      final data = await client.getJson(
        'https://api.trakt.tv/search/$traktType',
        query: {'query': term, 'extended': 'full'},
        headers: {
          'trakt-api-version': '2',
          'trakt-api-key': traktClientId,
        },
      );
      final rows = _asList(data?['results']) ?? _asList(data?['items']);
      if (rows != null && rows.isNotEmpty) return _tag({'results': rows}, 'trakt');
    }

    if (type == 'multi' || type == 'tv' || type == 'series' || type == 'show') {
      final data = await client.getJson(
        'https://api.tvmaze.com/search/shows',
        query: {'q': term},
      );
      final rows = _asList(data?['results']) ?? _asList(data?['items']);
      if (rows != null && rows.isNotEmpty) return _tag({'results': rows}, 'tvmaze');
    }
    return failure == null ? null : {'_error': failure};
  }

  Future<Map<String, dynamic>?> fetchMediaMetadata(String mediaId, MediaType type) async {
    if (!mediaId.startsWith('tmdb:')) return null;
    final id = mediaId.substring(5);
    final endpoint = type == MediaType.series ? '$workerBaseUrl/api/tv/$id' : '$workerBaseUrl/api/movie/$id';
    final data = await client.getJson(endpoint);
    if (data == null) return null;

    // TMDB exposes Brazilian ratings and streaming availability as dedicated
    // sub-resources. Fetch them independently so a missing field in the
    // localized details response cannot silently erase valid BR metadata.
    final certificationData = type == MediaType.series
        ? await client.getJson('$workerBaseUrl/api/tv/$id/content-ratings')
        : await client.getJson('$workerBaseUrl/api/movie/$id/release-dates');
    String? certification;
    if (type == MediaType.movie) {
      final releases = _asList(certificationData?['results']) ?? const [];
      certification = _movieCertification(releases, 'BR');
    } else {
      final ratings = _asList(certificationData?['results']) ?? const [];
      certification = _seriesCertification(ratings, 'BR');
    }
    final providersData = await client.getJson('$workerBaseUrl/api/${type == MediaType.series ? 'tv' : 'movie'}/$id/providers');
    final results = _asMap(providersData?['results']);
    final brazil = _asMap(results?['BR']);
    final providerRows = [...?_asList(brazil?['flatrate']), ...?_asList(brazil?['free']),
      ...?_asList(brazil?['ads']), ...?_asList(brazil?['rent']), ...?_asList(brazil?['buy'])];
    final seenProviders = <String>{};
    final providers = providerRows.map(_asMap).whereType<Map<String, dynamic>>()
      .where((row) {
        final name = row['provider_name']?.toString().trim() ?? '';
        return name.isNotEmpty && seenProviders.add(name);
      }).toList();
    return {
      'status': data['status']?.toString(),
      'genre_ids': (_asList(data['genres']) ?? const []).map(_asMap).whereType<Map<String, dynamic>>()
          .map((genre) => genre['id']).whereType<num>().map((id) => id.toInt()).toList(),
      'end_year': _year((data['last_air_date'] ?? data['release_date'])?.toString()),
      'vote_count': (data['vote_count'] as num?)?.toInt(),
      // Keep each provider name paired with its own logo (some entries have no logo).
      'provider_names': providers.map((row) => row['provider_name'].toString()).toList(),
      'provider_logo_urls': providers.map((row) => _tmdbImage(row['logo_path']) ?? '').toList(),
      if (certification != null) 'certification': certification,
    };
  }

  String? _movieCertification(List<dynamic> releases, String country) {
    for (final raw in releases) {
      final row = _asMap(raw);
      if (row?['iso_3166_1'] != country) continue;
      final dates = _asList(row?['release_dates']) ?? const [];
      for (final entry in dates) {
        final value = _asMap(entry)?['certification']?.toString().trim();
        if (value != null && value.isNotEmpty) {
          return country == 'US' ? _mapUsMovieRating(value) : value;
        }
      }
    }
    return null;
  }

  String? _seriesCertification(List<dynamic> ratings, String country) {
    for (final raw in ratings) {
      final row = _asMap(raw);
      if (row?['iso_3166_1'] != country) continue;
      final value = row?['rating']?.toString().trim();
      if (value != null && value.isNotEmpty) {
        return country == 'US' ? _mapUsTvRating(value) : value;
      }
    }
    return null;
  }

  // Retained for parsing compatibility; current metadata selection is BR-only.
  String _mapUsMovieRating(String value) => switch (value.toUpperCase()) {
    'G' => 'L',
    'PG' => '10',
    'PG-13' => '12',
    'R' => '16',
    'NC-17' => '18',
    _ => value,
  };

  String _mapUsTvRating(String value) => switch (value.toUpperCase()) {
    'TV-Y' || 'TV-G' => 'L',
    'TV-Y7' || 'TV-PG' => '10',
    'TV-14' => '14',
    'TV-MA' => '18',
    _ => value,
  };

  Future<List<Season>> fetchSeasons(String mediaId) async {
    if (!mediaId.startsWith('tmdb:')) return const [];
    final showId = mediaId.substring(5);
    final details = await client.getJson(
      '$workerBaseUrl/api/tv/$showId',
    );
    final rows = details?['seasons'];
    if (rows is! List) return const [];
    final seasons = <Season>[];
    for (final raw in rows) {
      if (raw is! Map) continue;
      final row = Map<String, dynamic>.from(raw);
      final number = (row['season_number'] as num?)?.toInt();
      final id = row['id'];
      if (number == null || id == null || number == 0) continue;
      final data = await client.getJson(
        '$workerBaseUrl/api/tv/$showId/season/$number',
      );
      final episodeRows = data?['episodes'];
      final episodes = <Episode>[];
      if (episodeRows is List) {
        for (final value in episodeRows) {
          if (value is! Map) continue;
          final episode = Map<String, dynamic>.from(value);
          final episodeId = episode['id'];
          final episodeNumber = (episode['episode_number'] as num?)?.toInt();
          if (episodeId == null || episodeNumber == null) continue;
          episodes.add(Episode(
            id: 'tmdb:$episodeId',
            number: episodeNumber,
            name: episode['name']?.toString() ?? 'Episódio $episodeNumber',
            overview: episode['overview']?.toString() ?? '',
            airDate: episode['air_date']?.toString(),
            runtimeMinutes: (episode['runtime'] as num?)?.toInt(),
            stillUrl: _tmdbStill(episode['still_path']),
          ));
        }
      }
      seasons.add(Season(
        id: 'tmdb:$id',
        number: number,
        name: row['name']?.toString() ?? 'Temporada $number',
        episodes: episodes,
      ));
    }
    return seasons;
  }

  /// Converts provider-specific search payloads into the app's stable model.
  List<MediaItem> normalizeResults(
    Map<String, dynamic> response, {
    String? requestedType,
  }) {
    final source = response['_source'] as String? ?? 'tmdb';
    final rows = _asList(response['results']) ?? const [];
    final normalized = <MediaItem>[];
    for (final raw in rows) {
      final row = _asMap(raw);
      if (row == null) continue;
      final item = switch (source) {
        'tmdb' => _fromTmdb(row, requestedType),
        'trakt' => _fromTrakt(row, requestedType),
        'tvmaze' => _fromTvMaze(row),
        _ => null,
      };
      if (item != null && item.title.trim().isNotEmpty) normalized.add(item);
    }
    final seen = <String>{};
    return normalized.where((item) => seen.add(item.id)).toList(growable: false);
  }

  MediaItem? _fromTmdb(Map<String, dynamic> row, String? requestedType) {
    final mediaType = row['media_type']?.toString() ?? switch (row['type']?.toString()) {
      'movie' => 'movie',
      'tv' || 'series' || 'show' => 'tv',
      _ => null,
    };
    final isMovie = mediaType == 'movie' || (mediaType == null && requestedType == 'movie');
    final isSeries = mediaType == 'tv' || (mediaType == null && (requestedType == 'tv' || requestedType == 'series' || requestedType == 'show'));
    if (!isMovie && !isSeries) return null;
    final id = row['id'];
    final title = (row['title'] ?? (isMovie ? row['title'] : row['name']))?.toString();
    if (id == null || title == null || title.trim().isEmpty) return null;
    final date = (row['release_date'] ?? (isMovie ? row['release_date'] : row['first_air_date']))?.toString();
    return MediaItem(
      id: 'tmdb:$id',
      title: title.trim(),
      type: isMovie ? MediaType.movie : MediaType.series,
      overview: row['overview']?.toString() ?? '',
      posterUrl: _tmdbImage(row['poster_path']),
      backdropUrl: _tmdbImage(row['backdrop_path']),
      year: _year(date),
      endYear: _year((isSeries ? row['last_air_date'] : row['release_date'])?.toString()),
      status: row['status']?.toString(),
      certification: row['certification']?.toString(),
      rating: (row['vote_average'] as num?)?.toDouble(),
      voteCount: (row['vote_count'] as num?)?.toInt(),
      genreIds: (row['genre_ids'] as List? ?? const []).whereType<num>().map((v) => v.toInt()).toList(),
    );
  }

  MediaItem? _fromTrakt(Map<String, dynamic> row, String? requestedType) {
    final kind = row['type']?.toString();
    final raw = _asMap(row[kind]) ?? _asMap(row['movie']) ?? _asMap(row['show']);
    if (raw == null) return null;
    final isMovie = kind == 'movie' || (kind == null && requestedType == 'movie');
    final title = raw['title']?.toString();
    final ids = _asMap(raw['ids']);
    final id = ids?['tmdb'] ?? ids?['trakt'] ?? ids?['slug'];
    if (title == null || title.trim().isEmpty || id == null) return null;
    return MediaItem(
      id: 'trakt:$id',
      title: title.trim(),
      type: isMovie ? MediaType.movie : MediaType.series,
      year: (raw['year'] as num?)?.toInt(),
      overview: raw['overview']?.toString() ?? '',
      runtimeMinutes: (raw['runtime'] as num?)?.toInt(),
    );
  }

  MediaItem? _fromTvMaze(Map<String, dynamic> row) {
    final show = _asMap(row['show']) ?? row;
    final id = show['id'];
    final title = show['name']?.toString();
    if (id == null || title == null || title.trim().isEmpty) return null;
    final image = _asMap(show['image']);
    final premiered = show['premiered']?.toString();
    return MediaItem(
      id: 'tvmaze:$id',
      title: title.trim(),
      type: MediaType.series,
      overview: _stripHtml(show['summary']?.toString() ?? ''),
      posterUrl: image?['medium']?.toString(),
      backdropUrl: image?['original']?.toString(),
      year: _year(premiered),
      runtimeMinutes: (show['runtime'] as num?)?.toInt(),
    );
  }

  String? _tmdbStill(dynamic path) {
    final value = path?.toString();
    if (value == null || value.isEmpty || value == 'null') return null;
    return 'https://image.tmdb.org/t/p/w300$value';
  }

  String? _tmdbImage(dynamic path) {
    final value = path?.toString();
    if (value == null || value.isEmpty || value == 'null') return null;
    return 'https://image.tmdb.org/t/p/w500$value';
  }

  int? _year(String? value) {
    if (value == null || value.length < 4) return null;
    return int.tryParse(value.substring(0, 4));
  }

  String _stripHtml(String value) => value
      .replaceAll(RegExp(r'<[^>]*>'), ' ')
      .replaceAll(RegExp(r'&nbsp;'), ' ')
      .replaceAll(RegExp(r'&amp;'), '&')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  List<dynamic>? _asList(dynamic value) => value is List ? value : null;
  Map<String, dynamic>? _asMap(dynamic value) =>
      value is Map ? Map<String, dynamic>.from(value) : null;
  bool _has(Map<String, dynamic>? data, String key) =>
      data?[key] is List && (data![key] as List).isNotEmpty;
  Map<String, dynamic> _tag(Map<String, dynamic> data, String source) =>
      {...data, '_source': source};
}
