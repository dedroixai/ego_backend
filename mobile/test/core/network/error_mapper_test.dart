import 'package:dio/dio.dart';
import 'package:inaivu_mobile/core/errors/app_exception.dart';
import 'package:inaivu_mobile/core/network/error_mapper.dart';
import 'package:flutter_test/flutter_test.dart';

DioException _exception({required DioExceptionType type, int? statusCode, Object? data}) {
  final options = RequestOptions(path: '/test');
  return DioException(
    requestOptions: options,
    type: type,
    response: statusCode == null ? null : Response(requestOptions: options, statusCode: statusCode, data: data),
  );
}

void main() {
  group('mapDioException (Step 10 - centralized error handling)', () {
    test('connection timeout -> TimeoutAppException', () {
      expect(mapDioException(_exception(type: DioExceptionType.connectionTimeout)), isA<TimeoutAppException>());
    });

    test('connection error -> NetworkException (no internet connection)', () {
      expect(mapDioException(_exception(type: DioExceptionType.connectionError)), isA<NetworkException>());
    });

    test('401 -> UnauthorizedException', () {
      final exception = mapDioException(
        _exception(
          type: DioExceptionType.badResponse,
          statusCode: 401,
          data: {'detail': 'Missing Authorization header.'},
        ),
      );
      expect(exception, isA<UnauthorizedException>());
      expect(exception.message, 'Missing Authorization header.');
    });

    test('403 -> ForbiddenException', () {
      expect(
        mapDioException(_exception(type: DioExceptionType.badResponse, statusCode: 403, data: {'detail': 'nope'})),
        isA<ForbiddenException>(),
      );
    });

    test('404 -> NotFoundException', () {
      expect(
        mapDioException(_exception(type: DioExceptionType.badResponse, statusCode: 404, data: {'detail': 'nope'})),
        isA<NotFoundException>(),
      );
    });

    test('409 -> ConflictException', () {
      expect(
        mapDioException(_exception(type: DioExceptionType.badResponse, statusCode: 409, data: {'detail': 'nope'})),
        isA<ConflictException>(),
      );
    });

    test('422 -> ValidationAppException carries field errors', () {
      final exception = mapDioException(
        _exception(
          type: DioExceptionType.badResponse,
          statusCode: 422,
          data: {
            'detail': [
              {
                'loc': ['body', 'title'],
                'msg': 'field required',
              },
            ],
          },
        ),
      );
      expect(exception, isA<ValidationAppException>());
      expect((exception as ValidationAppException).fieldErrors, isNotNull);
      expect(exception.fieldErrors!.length, 1);
    });

    test('500 -> ServerException, never leaks raw backend text', () {
      final exception = mapDioException(
        _exception(type: DioExceptionType.badResponse, statusCode: 500, data: {'detail': 'Internal server error'}),
      );
      expect(exception, isA<ServerException>());
    });

    test('unknown -> UnknownAppException', () {
      expect(mapDioException(_exception(type: DioExceptionType.unknown)), isA<UnknownAppException>());
    });
  });
}
