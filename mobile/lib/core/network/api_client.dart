import 'package:dio/dio.dart';

import '../config/app_config.dart';
import 'auth_interceptor.dart';
import 'error_mapper.dart';

/// The single centralized HTTP client every `*ApiService` uses to reach
/// FastAPI (Step 3). Nothing outside `lib/services/api/` should construct
/// its own `Dio` instance or call `dio.get/post/...` directly - this is
/// the only place base URL, headers, timeouts, and error translation are
/// configured, so there is exactly one place to change any of them.
///
/// Deliberately returns plain decoded JSON (`dynamic` - a `Map` or `List`
/// depending on the endpoint), not Dio's `Response` object - callers
/// (`*ApiService` classes) shouldn't need to know anything about Dio
/// either, only about JSON. Model parsing (`fromJson`) happens one layer
/// up, in the repositories - see `docs/flutter-architecture.md`'s data
/// flow diagram.
///
/// Every method throws [AppException] (never `DioException`) on failure -
/// see `error_mapper.dart`.
class ApiClient {
  ApiClient({required AppConfig config, required AuthInterceptor authInterceptor, Dio? dio})
    : _dio =
          dio ??
          Dio(
            BaseOptions(
              baseUrl: config.apiBaseUrl,
              connectTimeout: config.apiTimeout,
              sendTimeout: config.apiTimeout,
              receiveTimeout: config.apiTimeout,
              headers: const {'Content-Type': 'application/json', 'Accept': 'application/json'},
            ),
          ) {
    // AuthInterceptor first (attaches the token before the request is
    // sent); errors from either the request or the interceptor itself
    // surface as a normal DioException, caught uniformly in `_run` below.
    _dio.interceptors.add(authInterceptor);
  }

  final Dio _dio;

  Future<dynamic> get(String path, {Map<String, dynamic>? queryParameters}) {
    return _run(() => _dio.get(path, queryParameters: queryParameters));
  }

  Future<dynamic> post(String path, {Object? body}) {
    return _run(() => _dio.post(path, data: body));
  }

  Future<dynamic> patch(String path, {Object? body}) {
    return _run(() => _dio.patch(path, data: body));
  }

  Future<dynamic> delete(String path) {
    return _run(() => _dio.delete(path));
  }

  Future<dynamic> _run(Future<Response<dynamic>> Function() request) async {
    try {
      final response = await request();
      return response.data;
    } on DioException catch (exception) {
      throw mapDioException(exception);
    }
  }
}
