import 'package:dio/dio.dart';

class MediaApiClient {
  MediaApiClient({Dio? dio}) : _dio = dio ?? Dio(BaseOptions(
    connectTimeout: const Duration(seconds: 5),
    receiveTimeout: const Duration(seconds: 7),
    sendTimeout: const Duration(seconds: 5),
    headers: {'accept': 'application/json'},
  ));
  final Dio _dio;

  Future<Map<String, dynamic>?> getJson(String url, {Map<String, dynamic>? query, Map<String, String>? headers}) async {
    try {
      final response = await _dio.get<dynamic>(url, queryParameters: query, options: Options(headers: headers));
      final status = response.statusCode;
      if (status != null && status >= 200 && status < 300 && response.data is Map) {
        return Map<String, dynamic>.from(response.data as Map);
      }
      return null;
    } on DioException {
      return null;
    } on FormatException {
      return null;
    }
  }
}
