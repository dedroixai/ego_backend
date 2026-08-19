import 'package:dio/dio.dart';

import '../errors/app_exception.dart';

/// Translates a [DioException] (the only exception type `ApiClient`
/// should ever let escape from Dio) into the app's own [AppException]
/// vocabulary (Step 10). This is the single place that vocabulary is
/// decided - `ApiClient` calls this from one `catch` clause per request
/// method, so no `*ApiService`/repository/controller ever needs its own
/// status-code switch statement.
AppException mapDioException(DioException exception) {
  switch (exception.type) {
    case DioExceptionType.connectionTimeout:
    case DioExceptionType.sendTimeout:
    case DioExceptionType.receiveTimeout:
    case DioExceptionType.transformTimeout:
      return const TimeoutAppException();

    case DioExceptionType.connectionError:
      // Covers both "no internet at all" and "server unreachable" -
      // Dio/the underlying socket layer doesn't reliably distinguish the
      // two, and from the UI's perspective the right response is the same
      // either way ("check your connection and try again").
      return const NetworkException();

    case DioExceptionType.badCertificate:
      return const NetworkException('Could not establish a secure connection.');

    case DioExceptionType.cancel:
      return const UnknownAppException('Request was cancelled.');

    case DioExceptionType.badResponse:
      return _mapStatusCode(exception);

    case DioExceptionType.unknown:
      return const UnknownAppException();
  }
}

AppException _mapStatusCode(DioException exception) {
  final statusCode = exception.response?.statusCode;
  final detail = _extractDetail(exception.response?.data);

  switch (statusCode) {
    case 401:
      return UnauthorizedException(detail ?? 'Please sign in to continue.');
    case 403:
      return ForbiddenException(detail ?? 'You do not have permission to do that.');
    case 404:
      return NotFoundException(detail ?? 'Not found.');
    case 409:
      return ConflictException(detail ?? 'This could not be completed due to a conflict.');
    case 422:
      final data = exception.response?.data;
      final fieldErrors = (data is Map && data['detail'] is List) ? data['detail'] as List : null;
      return ValidationAppException(detail ?? 'Please check your input and try again.', fieldErrors);
    default:
      if (statusCode != null && statusCode >= 500) {
        return const ServerException();
      }
      return const UnknownAppException();
  }
}

/// The backend's error shape is always `{"detail": <string or list>}`
/// (`app/core/exceptions.py`/`app/api/exception_handlers.py`, reconfirmed
/// in `docs/mvp-backend-audit.md` section 4/5) - extract the string form
/// when present, and deliberately ignore anything else (never surface a
/// raw response body to the UI).
String? _extractDetail(Object? responseData) {
  if (responseData is Map && responseData['detail'] is String) {
    return responseData['detail'] as String;
  }
  return null;
}
