import 'package:dio/dio.dart';

class MediaApiClient {
  MediaApiClient({Dio? dio}) : _dio = dio ?? Dio(BaseOptions(
    connectTimeout: const Duration(seconds: 10),
    receiveTimeout: const Duration(seconds: 30),
    sendTimeout: const Duration(seconds: 10),
    headers: {'accept': 'application/json'},
  ));
  final Dio _dio;

  Future<Map<String, dynamic>?> getJson(String url, {Map<String, dynamic>? query, Map<String, String>? headers}) async {
    try {
      return await getJsonStrict(url, query: query, headers: headers);
    } on MediaApiException {
      return null;
    }
  }

  Future<Map<String, dynamic>> getJsonStrict(
    String url, {
    Map<String, dynamic>? query,
    Map<String, String>? headers,
  }) async {
    try {
      final response = await _dio.get<dynamic>(url, queryParameters: query, options: Options(headers: headers));
      if (response.data is Map) return Map<String, dynamic>.from(response.data as Map);
      // TVMaze and Trakt may return a top-level JSON array.
      if (response.data is List) return {'results': List<dynamic>.from(response.data as List)};
      throw const MediaApiException(MediaApiFailure.invalidResponse);
    } on DioException catch (error) {
      final status = error.response?.statusCode;
      final data = error.response?.data;
      final code = data is Map ? data['error']?.toString() : null;
      if (code == 'provider_not_configured') {
        throw const MediaApiException(MediaApiFailure.configuration);
      }
      if (code == 'upstream_authentication_failed' || status == 401) {
        throw const MediaApiException(MediaApiFailure.authentication);
      }
      if (code == 'rate_limited' || status == 429) {
        throw const MediaApiException(MediaApiFailure.rateLimited);
      }
      if (status == 504 || code == 'upstream_timeout' || error.type == DioExceptionType.connectionTimeout ||
          error.type == DioExceptionType.sendTimeout || error.type == DioExceptionType.receiveTimeout) {
        throw const MediaApiException(MediaApiFailure.timeout);
      }
      if (status != null && status >= 500) throw const MediaApiException(MediaApiFailure.unavailable);
      if (status == null) throw const MediaApiException(MediaApiFailure.network);
      throw const MediaApiException(MediaApiFailure.unavailable);
    } on FormatException {
      throw const MediaApiException(MediaApiFailure.invalidResponse);
    }
  }
}

enum MediaApiFailure { configuration, authentication, rateLimited, timeout, network, unavailable, invalidResponse }

class MediaApiException implements Exception {
  const MediaApiException(this.failure);
  final MediaApiFailure failure;
}
