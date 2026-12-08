// Live-backend integration check - the strongest verification available
// for Step 13 items 4, 6, 7: a REAL `ApiClient` talking to a REAL running
// FastAPI instance over actual HTTP, not a mock. Mirrors exactly how the
// backend's own test suite skips gracefully when its disposable database
// isn't available (backend/tests/conftest.py) rather than failing the
// whole suite - this file does the same via `INAIVU_API_BASE_URL`, so
// `flutter test` still passes in an environment with no backend running
// (e.g. a fresh checkout, CI with no Postgres/uvicorn set up).
//
// To actually exercise this file, start the backend the same way
// docs/mvp-backend-audit.md's audit did (disposable local Postgres +
// `alembic upgrade head` + `uvicorn app.main:app --port 8099`), then run:
//
//   INAIVU_API_BASE_URL=http://127.0.0.1:8099 flutter test test/integration/backend_connectivity_test.dart
//
// See docs/flutter-development.md's "Verifying backend connectivity"
// section for the full recipe and expected output.
import 'dart:io';

import 'package:inaivu_mobile/core/config/app_config.dart';
import 'package:inaivu_mobile/core/errors/app_exception.dart';
import 'package:inaivu_mobile/core/network/api_client.dart';
import 'package:inaivu_mobile/core/network/auth_interceptor.dart';
import 'package:inaivu_mobile/repositories/application_repository.dart';
import 'package:inaivu_mobile/repositories/job_category_repository.dart';
import 'package:inaivu_mobile/repositories/job_repository.dart';
import 'package:inaivu_mobile/repositories/user_repository.dart';
import 'package:inaivu_mobile/services/api/application_api_service.dart';
import 'package:inaivu_mobile/services/api/job_api_service.dart';
import 'package:inaivu_mobile/services/api/job_category_api_service.dart';
import 'package:inaivu_mobile/services/api/user_api_service.dart';
import 'package:inaivu_mobile/services/auth/token_provider.dart';
import 'package:flutter_test/flutter_test.dart';

class _NoOpTokenProvider implements TokenProvider {
  @override
  Future<String?> getIdToken() async => null;
}

class _FakeTokenProvider implements TokenProvider {
  @override
  Future<String?> getIdToken() async => 'not-a-real-firebase-token';
}

void main() {
  final baseUrl = Platform.environment['INAIVU_API_BASE_URL'];

  group('Live backend connectivity (Step 13 items 4, 6, 7)', () {
    test('a real public GET reaches a real running FastAPI backend with no auth', () async {
      if (baseUrl == null) {
        markTestSkipped('INAIVU_API_BASE_URL not set - see docs/flutter-development.md');
        return;
      }

      final config = AppConfig.forTesting(apiBaseUrl: baseUrl);
      final client = ApiClient(config: config, authInterceptor: AuthInterceptor(_NoOpTokenProvider()));
      final jobs = await JobRepository(JobApiService(client)).listJobs();

      // No assumption about how many jobs exist - just that a real HTTP
      // round-trip to a real backend succeeded and decoded correctly.
      expect(jobs, isA<List>());
    });

    test('a real protected GET with an invalid token gets a clean UnauthorizedException, not a raw error', () async {
      if (baseUrl == null) {
        markTestSkipped('INAIVU_API_BASE_URL not set - see docs/flutter-development.md');
        return;
      }

      final config = AppConfig.forTesting(apiBaseUrl: baseUrl);
      final client = ApiClient(config: config, authInterceptor: AuthInterceptor(_FakeTokenProvider()));

      await expectLater(UserRepository(UserApiService(client)).getCurrentUser(), throwsA(isA<UnauthorizedException>()));
    });

    // Task 18 - the two backend routes added this task, verified against a
    // real running FastAPI instance, not just mocks or backend pytest.
    test('a real public GET reaches the new GET /job-categories route with no auth', () async {
      if (baseUrl == null) {
        markTestSkipped('INAIVU_API_BASE_URL not set - see docs/flutter-development.md');
        return;
      }

      final config = AppConfig.forTesting(apiBaseUrl: baseUrl);
      final client = ApiClient(config: config, authInterceptor: AuthInterceptor(_NoOpTokenProvider()));
      final categories = await JobCategoryRepository(JobCategoryApiService(client)).listJobCategories();

      expect(categories, isA<List>());
    });

    test('the new GET /jobs/me route requires authentication (never silently public)', () async {
      if (baseUrl == null) {
        markTestSkipped('INAIVU_API_BASE_URL not set - see docs/flutter-development.md');
        return;
      }

      final config = AppConfig.forTesting(apiBaseUrl: baseUrl);
      final client = ApiClient(config: config, authInterceptor: AuthInterceptor(_NoOpTokenProvider()));

      await expectLater(JobRepository(JobApiService(client)).listMyJobs(), throwsA(isA<UnauthorizedException>()));
    });

    // Task 19 - Applicant Management. No Firebase project is configured in
    // this sandbox, so a real end-to-end accept/reject can't be driven
    // from here (see docs/flutter-applicant-management.md's manual
    // verification section for the disposable-Postgres + dependency-override
    // route that actually exercises the full flow) - what CAN be proven
    // against a real running server, with no auth override at all, is that
    // every applicant-management route genuinely requires authentication
    // and was actually reached (not silently 404ing due to a route
    // registration mistake).
    test('GET /jobs/{id}/applications requires authentication', () async {
      if (baseUrl == null) {
        markTestSkipped('INAIVU_API_BASE_URL not set - see docs/flutter-development.md');
        return;
      }

      final config = AppConfig.forTesting(apiBaseUrl: baseUrl);
      final client = ApiClient(config: config, authInterceptor: AuthInterceptor(_NoOpTokenProvider()));

      await expectLater(
        ApplicationRepository(
          ApplicationApiService(client),
        ).listApplicationsForJob('00000000-0000-0000-0000-000000000000'),
        throwsA(isA<UnauthorizedException>()),
      );
    });

    test('GET /applications/{id} requires authentication', () async {
      if (baseUrl == null) {
        markTestSkipped('INAIVU_API_BASE_URL not set - see docs/flutter-development.md');
        return;
      }

      final config = AppConfig.forTesting(apiBaseUrl: baseUrl);
      final client = ApiClient(config: config, authInterceptor: AuthInterceptor(_NoOpTokenProvider()));

      await expectLater(
        ApplicationRepository(ApplicationApiService(client)).getApplication('00000000-0000-0000-0000-000000000000'),
        throwsA(isA<UnauthorizedException>()),
      );
    });

    test('PATCH /applications/{id} (Accept/Reject) requires authentication', () async {
      if (baseUrl == null) {
        markTestSkipped('INAIVU_API_BASE_URL not set - see docs/flutter-development.md');
        return;
      }

      final config = AppConfig.forTesting(apiBaseUrl: baseUrl);
      final client = ApiClient(config: config, authInterceptor: AuthInterceptor(_NoOpTokenProvider()));

      await expectLater(
        ApplicationRepository(
          ApplicationApiService(client),
        ).reviewApplication('00000000-0000-0000-0000-000000000000', status: 'accepted'),
        throwsA(isA<UnauthorizedException>()),
      );
    });
  });
}
