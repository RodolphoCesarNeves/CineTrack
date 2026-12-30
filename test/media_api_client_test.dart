import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:cinetrack/services/media_api_client.dart';

void main() {
  test('missing TMDB server secret is reported as configuration, not connectivity', () async {
    final dio = Dio();
    dio.interceptors.add(InterceptorsWrapper(
      onRequest: (options, handler) => handler.reject(DioException(
        requestOptions: options,
        response: Response(
          requestOptions: options,
          statusCode: 503,
          data: {'error': 'provider_not_configured', 'provider': 'tmdb'},
        ),
      )),
    ));
    final client = MediaApiClient(dio: dio);
    await expectLater(
      client.getJsonStrict('https://worker.test/api/search'),
      throwsA(isA<MediaApiException>().having(
        (error) => error.failure, 'failure', MediaApiFailure.configuration,
      )),
    );
  });

  test(
    'strict requests classify authentication and rate limit responses',
    () async {
      final dio = Dio();
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            final status = options.path.endsWith('/auth') ? 502 : 429;
            final error = options.path.endsWith('/auth')
                ? {'error': 'upstream_authentication_failed'}
                : {'error': 'rate_limited'};
            handler.reject(
              DioException(
                requestOptions: options,
                response: Response(
                  requestOptions: options,
                  statusCode: status,
                  data: error,
                ),
              ),
            );
          },
        ),
      );
      final client = MediaApiClient(dio: dio);

      await expectLater(
        client.getJsonStrict('https://worker.test/auth'),
        throwsA(
          isA<MediaApiException>().having(
            (error) => error.failure,
            'failure',
            MediaApiFailure.authentication,
          ),
        ),
      );
      await expectLater(
        client.getJsonStrict('https://worker.test/rate'),
        throwsA(
          isA<MediaApiException>().having(
            (error) => error.failure,
            'failure',
            MediaApiFailure.rateLimited,
          ),
        ),
      );
    },
  );

  test(
    'network errors are classified without exposing provider details',
    () async {
      final dio = Dio();
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) => handler.reject(
            DioException(
              requestOptions: options,
              type: DioExceptionType.connectionError,
            ),
          ),
        ),
      );
      final client = MediaApiClient(dio: dio);

      await expectLater(
        client.getJsonStrict('https://worker.test/search'),
        throwsA(
          isA<MediaApiException>().having(
            (error) => error.failure,
            'failure',
            MediaApiFailure.network,
          ),
        ),
      );
    },
  );
}
