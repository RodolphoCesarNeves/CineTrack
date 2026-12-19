import '../services/media_api_client.dart';

/// Cascading catalogue search. YouTube enriches trailers; it is not a full catalogue.
class MediaRepository {
  MediaRepository({required this.client, this.tmdbKey = '', this.traktClientId = '', this.youtubeKey = ''});
  final MediaApiClient client;
  final String tmdbKey, traktClientId, youtubeKey;

  Future<Map<String, dynamic>?> search(String query, {String type = 'multi'}) async {
    if (query.trim().isEmpty) return null;
    if (tmdbKey.isNotEmpty) {
      final data = await client.getJson('https://api.themoviedb.org/3/search/$type',
        query: {'api_key': tmdbKey, 'query': query, 'language': 'pt-BR', 'region': 'BR'});
      if (_has(data, 'results')) return _tag(data!, 'tmdb');
    }
    if (traktClientId.isNotEmpty) {
      final traktType = type == 'movie' || type == 'show' ? type : 'show,movie';
      final data = await client.getJson('https://api.trakt.tv/search/$traktType', query: {'query': query, 'extended': 'full'},
        headers: {'trakt-api-version': '2', 'trakt-api-key': traktClientId});
      if (data != null && data.isNotEmpty) return _tag({'results': data.values.first is List ? data.values.first : data}, 'trakt');
    }
    if (type == 'multi' || type == 'tv' || type == 'series' || type == 'show') {
      final data = await client.getJson('https://api.tvmaze.com/search/shows', query: {'q': query});
      if (data != null && data.isNotEmpty) return _tag({'results': data.values.first is List ? data.values.first : data}, 'tvmaze');
    }
    if (youtubeKey.isNotEmpty) {
      final data = await client.getJson('https://www.googleapis.com/youtube/v3/search',
        query: {'part': 'snippet', 'type': 'video', 'q': '$query trailer', 'key': youtubeKey});
      if (_has(data, 'items')) return _tag(data!, 'youtube');
    }
    return null;
  }

  bool _has(Map<String, dynamic>? data, String key) => data?[key] is List && (data![key] as List).isNotEmpty;
  Map<String, dynamic> _tag(Map<String, dynamic> data, String source) => {...data, '_source': source};
}
