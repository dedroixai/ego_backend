import 'package:dio/dio.dart';
import 'package:inaivu_mobile/core/config/app_config.dart';
import 'package:inaivu_mobile/core/errors/app_exception.dart';
import 'package:inaivu_mobile/core/network/api_client.dart';
import 'package:inaivu_mobile/core/network/auth_interceptor.dart';
import 'package:inaivu_mobile/services/auth/token_provider.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_http_client_adapter.dart';

class _FakeTokenProvider implements TokenProvider {
  _FakeTokenProvider(this.token);
  String? token;

  @override
  Future<String?> getIdToken() async => token;
}

void main() {
  group('ApiClient + AuthInterceptor (Steps 3, 5, 10)', () {
    test('a public GET works with no token attached (item 6: public requests work without auth)', () async {
      final tokenProvider = _FakeTokenProvider(null);
      final dio = Dio();
      final adapter = FakeHttpClientAdapter(
        (options) => (
          200,
          [
            {
              'job_id': '1',
              'hiring_party_id': 'h1',
              'category_id': 'c1',
              'title': 'Fix pipe',
              'budget': '100.00',
              'status': 'open',
              'location': 'Mumbai',
              'created_at': '2026-01-01T00:00:00Z',
            },
          ],
        ),
      );
      dio.httpClientAdapter = adapter;
      final client = ApiClient(
        config: AppConfig.forTesting(),
        authInterceptor: AuthInterceptor(tokenProvider),
        dio: dio,
      );

      final result = await client.get('/api/v1/jobs');

      expect(result, isA<List<dynamic>>());
      expect(adapter.lastRequest!.headers.containsKey('Authorization'), isFalse);
    });

    test('a protected request automatically attaches Authorization: Bearer <token> (item 5)', () async {
      final tokenProvider = _FakeTokenProvider('fake-firebase-id-token');
      final dio = Dio();
      final adapter = FakeHttpClientAdapter((options) => (200, {'user_id': 'u1'}));
      dio.httpClientAdapter = adapter;
      final client = ApiClient(
        config: AppConfig.forTesting(),
        authInterceptor: AuthInterceptor(tokenProvider),
        dio: dio,
      );

      await client.get('/api/v1/users/me');

      expect(adapter.lastRequest!.headers['Authorization'], 'Bearer fake-firebase-id-token');
    });

    test('a protected request with no signed-in user gets a clean UnauthorizedException (item 7)', () async {
      final tokenProvider = _FakeTokenProvider(null);
      final dio = Dio();
      final adapter = FakeHttpClientAdapter((options) => (401, {'detail': 'Missing Authorization header.'}));
      dio.httpClientAdapter = adapter;
      final client = ApiClient(
        config: AppConfig.forTesting(),
        authInterceptor: AuthInterceptor(tokenProvider),
        dio: dio,
      );

      await expectLater(client.get('/api/v1/users/me'), throwsA(isA<UnauthorizedException>()));
      // Never a raw DioException/stack trace - confirmed by the throwsA
      // type check above accepting only the app's own exception type.
    });

    test('never throws a raw DioException - every failure is an AppException', () async {
      final tokenProvider = _FakeTokenProvider(null);
      final dio = Dio();
      final adapter = FakeHttpClientAdapter((options) => (500, {'detail': 'Internal server error'}));
      dio.httpClientAdapter = adapter;
      final client = ApiClient(
        config: AppConfig.forTesting(),
        authInterceptor: AuthInterceptor(tokenProvider),
        dio: dio,
      );

      try {
        await client.get('/api/v1/jobs/does-not-matter');
        fail('expected an exception');
      } catch (exception) {
        expect(exception, isA<AppException>());
        expect(exception, isNot(isA<DioException>()));
      }
    });
  });
}
