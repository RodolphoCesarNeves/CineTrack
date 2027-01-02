import 'package:flutter_test/flutter_test.dart';
import 'package:dio/dio.dart';
import 'package:cinetrack/models/media_item.dart';
import 'package:cinetrack/repositories/media_repository.dart';
import 'package:cinetrack/services/media_api_client.dart';

void main() {
  group('MediaRepository.normalizeResults', () {
    final repository = MediaRepository(client: MediaApiClient());

    test('normalizes TMDB movie and series with Portuguese metadata fields', () {
      final items = repository.normalizeResults({
        '_source': 'tmdb',
        'results': [
          {
            'id': 101,
            'media_type': 'movie',
            'title': 'Filme de teste',
            'overview': 'Sinopse',
            'release_date': '2024-05-01',
            'poster_path': '/poster.jpg',
            'vote_average': 7.8,
            'vote_count': 456,
          },
          {
            'id': 202,
            'media_type': 'tv',
            'name': 'Série de teste',
            'first_air_date': '2023-02-03',
          },
        ],
      });
      expect(items, hasLength(2));
      expect(items[0].id, 'tmdb:101');
      expect(items[0].type, MediaType.movie);
      expect(items[0].year, 2024);
      expect(items[0].posterUrl, 'https://image.tmdb.org/t/p/w500/poster.jpg');
      expect(items[0].rating, 7.8);
      expect(items[0].voteCount, 456);
      expect(items[1].type, MediaType.series);
      expect(items[1].title, 'Série de teste');
    });

    test('normalizes the Worker catalogue response shape', () {
      final items = repository.normalizeResults({
        '_source': 'tmdb',
        'results': [
          {
            'id': '603',
            'type': 'movie',
            'title': 'Matrix',
            'overview': 'Sinopse',
            'release_date': '1999-03-31',
            'poster_path': '/matrix.jpg',
            'vote_average': 8.2,
          },
        ],
      });
      expect(items.single.id, 'tmdb:603');
      expect(items.single.title, 'Matrix');
      expect(items.single.overview, 'Sinopse');
      expect(items.single.year, 1999);
      expect(items.single.posterUrl, 'https://image.tmdb.org/t/p/w500/matrix.jpg');
      expect(items.single.rating, 8.2);
    });

    test('normalizes Trakt wrapped movie/show records', () {
      final items = repository.normalizeResults({
        '_source': 'trakt',
        'results': [
          {'type': 'movie', 'movie': {'title': 'Trakt filme', 'year': 2020, 'ids': {'tmdb': 8}}},
          {'type': 'show', 'show': {'title': 'Trakt série', 'year': 2021, 'ids': {'slug': 'trakt-serie'}}},
        ],
      });
      expect(items, hasLength(2));
      expect(items[0].type, MediaType.movie);
      expect(items[0].id, 'trakt:8');
      expect(items[1].type, MediaType.series);
    });

    test('normalizes TVMaze nested shows and strips summary markup', () {
      final items = repository.normalizeResults({
        '_source': 'tvmaze',
        'results': [
          {'score': 12, 'show': {
            'id': 55,
            'name': 'TVMaze show',
            'premiered': '2019-10-10',
            'summary': '<p>Uma <b>sinopse</b> &amp; texto.</p>',
            'image': {'medium': 'https://img.test/medium.jpg'},
          }},
        ],
      });
      expect(items.single.id, 'tvmaze:55');
      expect(items.single.year, 2019);
      expect(items.single.overview, 'Uma sinopse & texto.');
      expect(items.single.posterUrl, 'https://img.test/medium.jpg');
    });

    test('drops malformed and duplicate records', () {
      final items = repository.normalizeResults({
        '_source': 'tmdb',
        'results': [
          {'id': 1, 'media_type': 'movie', 'title': 'Duplicado'},
          {'id': 1, 'media_type': 'movie', 'title': 'Duplicado'},
          {'id': null, 'media_type': 'movie', 'title': 'Inválido'},
          {'id': 3, 'media_type': 'person', 'name': 'Pessoa'},
        ],
      });
      expect(items, hasLength(1));
    });

    test('does not treat YouTube payloads as catalogue results', () {
      final items = repository.normalizeResults({
        '_source': 'youtube',
        'results': [{'id': {'videoId': 'x'}, 'snippet': {'title': 'Trailer'}}],
      });
      expect(items, isEmpty);
    });
  });

  test('catalog search calls the configured Worker without a TMDB credential', () async {
    final dio = Dio();
    RequestOptions? captured;
    dio.interceptors.add(InterceptorsWrapper(
      onRequest: (options, handler) {
        captured = options;
        handler.resolve(Response(
          requestOptions: options,
          data: {
            'provider': 'tmdb',
            'results': [
              {'id': '603', 'type': 'movie', 'title': 'Matrix'},
            ],
          },
        ));
      },
    ));
    final repository = MediaRepository(client: MediaApiClient(dio: dio));

    final response = await repository.search('matrix', type: 'movie');

    expect(captured?.uri.host, 'cinetrack.meujardim-ai.workers.dev');
    expect(captured?.uri.path, '/api/search');
    expect(captured?.queryParameters['q'], 'matrix');
    expect(captured?.queryParameters['type'], 'movie');
    expect(captured?.headers.containsKey('Authorization'), isFalse);
    expect(repository.normalizeResults(response!).single.id, 'tmdb:603');
  });

  test('loads Brazilian TV certification and streaming providers from dedicated TMDB endpoints', () async {
  final dio = Dio();
  final requestedPaths = <String>[];
  dio.interceptors.add(InterceptorsWrapper(
    onRequest: (options, handler) {
      requestedPaths.add(options.uri.path);
      final data = switch (options.uri.path) {
        '/api/tv/250307' => {
          'id': 250307,
          'status': 'Returning Series',
          'genres': [{'id': 18, 'name': 'Drama'}],
          'last_air_date': '2025-01-01',
          'vote_count': 1200,
        },
        '/api/tv/250307/content-ratings' => {
          'results': [
            {'iso_3166_1': 'US', 'rating': 'TV-MA'},
            {'iso_3166_1': 'BR', 'rating': '14'},
          ],
        },
        '/api/tv/250307/providers' => {
          'results': {
            'BR': {
              'flatrate': [
                {'provider_name': 'Prime Video', 'logo_path': '/prime.jpg'},
              ],
            },
          },
        },
        _ => <String, dynamic>{},
      };
      handler.resolve(Response(requestOptions: options, data: data));
    },
  ));
  final repository = MediaRepository(client: MediaApiClient(dio: dio));

  final metadata = await repository.fetchMediaMetadata('tmdb:250307', MediaType.series);

  expect(requestedPaths, containsAll([
    '/api/tv/250307',
    '/api/tv/250307/content-ratings',
    '/api/tv/250307/providers',
  ]));
  expect(metadata?['certification'], '14');
  expect(metadata?['provider_names'], ['Prime Video']);
  expect(metadata?['provider_logo_urls'], ['https://image.tmdb.org/t/p/w500/prime.jpg']);
  });
}
