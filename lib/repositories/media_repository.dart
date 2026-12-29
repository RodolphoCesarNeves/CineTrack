import '../models/media_item.dart';
import '../models/season_episode.dart';
import '../services/media_api_client.dart';

/// Cascading catalogue search. YouTube is deliberately excluded from catalogue
/// fallback: it is a video/trailer provider, not a source of canonical media.
class MediaRepository {
  static const defaultWorkerBaseUrl = 'https://cinetrack-api.meujardim-ai.workers.dev';

  MediaRepository({
    required this.client,
    this.traktClientId = '',
    this.workerBaseUrl = defaultWorkerBaseUrl,
  });

  final MediaApiClient client;
  final String traktClientId;
  final String workerBaseUrl;

  Future<Map<String, dynamic>?> search(String query, {String type = 'multi'}) async {
    final term = query.trim();
    if (term.isEmpty) return null;

    String? failure;
    try {
      final tmdbType = switch (type) {
        'series' || 'show' => 'tv',
        _ => type,
      };
      final data = await client.getJsonStrict(
        '$workerBaseUrl/api/search',
        query: {'q': term, 'type': tmdbType},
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

  Future<List<Season>> fetchSeasons(String mediaId) async {
    if (mediaId.startsWith('tvmaze:')) {
      final showId = mediaId.substring(7);
      final data = await client.getJson('https://api.tvmaze.com/shows/$showId/seasons');
      final rows = _asList(data?['results']) ?? const [];
      final seasons = <Season>[];
      for (final raw in rows) {
        final row = _asMap(raw);
        if (row == null || row['id'] == null) continue;
        final seasonId = row['id'].toString();
        final number = (row['number'] as num?)?.toInt();
        if (number == null || number < 0) continue;
        final episodeData = await client.getJson('https://api.tvmaze.com/seasons/$seasonId/episodes');
        final episodeRows = _asList(episodeData?['results']) ?? const [];
        final episodes = <Episode>[];
        for (final value in episodeRows) {
          final episode = _asMap(value);
          final episodeId = episode?['id'];
          final episodeNumber = (episode?['number'] as num?)?.toInt();
          if (episodeId == null || episodeNumber == null) continue;
          episodes.add(Episode(
            id: 'tvmaze:$episodeId',
            number: episodeNumber,
            name: episode?['name']?.toString() ?? 'Episódio $episodeNumber',
            overview: _stripHtml(episode?['summary']?.toString() ?? ''),
            airDate: episode?['airdate']?.toString(),
            runtimeMinutes: (episode?['runtime'] as num?)?.toInt(),
          ));
        }
        seasons.add(Season(
          id: 'tvmaze:$seasonId',
          number: number,
          name: row['name']?.toString() ?? 'Temporada $number',
          episodes: episodes,
        ));
      }
      return seasons;
    }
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
      rating: (row['vote_average'] as num?)?.toDouble(),
    );
  }

  MediaItem? _fromTrakt(Map<String, dynamic> row, String? requestedType) {
    final kind = row['type']?.toString();
    final raw = _asMap(row[kind]) ?? _asMap(row['movie']) ?? _asMap(row['show']);
    if (raw == null) return null;
    final isMovie = kind == 'movie' || (kind == null && requestedType == 'movie');
    final title = raw['title']?.toString();
    final ids = _asMap(raw['ids']);
    final tmdbId = ids?['tmdb'];
    final id = tmdbId ?? ids?['trakt'] ?? ids?['slug'];
    if (title == null || title.trim().isEmpty || id == null) return null;
    return MediaItem(
      id: '${tmdbId != null ? 'tmdb' : 'trakt'}:$id',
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
