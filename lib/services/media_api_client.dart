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
      final response = await _dio.get<dynamic>(url, queryParameters: query, options: Options(headers: headers, validateStatus: (status) => status != null && status < 500));
      final status = response.statusCode;
      if (status == null) return null;
      if (status < 200 || status >= 300) {
        if (response.data is Map) return Map<String, dynamic>.from(response.data as Map);
        return null;
      }
      if (response.data is Map) {
        return Map<String, dynamic>.from(response.data as Map);
      }
      // TVMaze and Trakt may return a top-level JSON array.
      if (response.data is List) {
        return {'results': List<dynamic>.from(response.data as List)};
      }
      return null;
    } on DioException catch (error) {
      final data = error.response?.data;
      if (data is Map) return Map<String, dynamic>.from(data);
      return null;
    } on FormatException {
      return null;
    }
  }
}
