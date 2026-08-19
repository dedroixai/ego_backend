import 'dart:async';

import 'package:ego_mobile/core/errors/app_exception.dart';
import 'package:ego_mobile/core/providers.dart';
import 'package:ego_mobile/features/auth/current_ego_user_controller.dart';
import 'package:ego_mobile/services/api/user_api_service.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _MockFirebaseAuth extends Mock implements FirebaseAuth {}

class _MockUser extends Mock implements User {}

class _MockUserApiService extends Mock implements UserApiService {}

/// Covers Step 15's "backend integration" cases 13 (`GET /users/me`
/// succeeds - client-side correctness, assuming a working backend
/// response) and 14 (invalid/expired auth results in appropriate
/// handling). Case 12 ("a valid Firebase token reaches FastAPI") is
/// proven at the transport layer by `test/core/network/api_client_test.dart`
/// (Task 14) - this file is about what happens to the RESPONSE, not
/// whether the token was sent.
///
/// Ordering note: see `auth_flow_test.dart`'s doc comment - every test
/// subscribes to `egoUserProvider` (which transitively subscribes to the
/// broadcast `authStateController.stream`) BEFORE pushing any event into
/// it.
void main() {
  late _MockFirebaseAuth firebaseAuth;
  late _MockUserApiService userApiService;
  late StreamController<User?> authStateController;
  late ProviderContainer container;

  setUp(() {
    firebaseAuth = _MockFirebaseAuth();
    userApiService = _MockUserApiService();
    authStateController = StreamController<User?>.broadcast();
    when(() => firebaseAuth.authStateChanges()).thenAnswer((_) => authStateController.stream);
    when(() => firebaseAuth.currentUser).thenReturn(null);

    container = ProviderContainer(
      overrides: [
        firebaseAuthProvider.overrideWithValue(firebaseAuth),
        userApiServiceProvider.overrideWithValue(userApiService),
      ],
    );
    addTearDown(container.dispose);
    addTearDown(authStateController.close);
  });

  test('case 13: GET /users/me succeeds -> egoUserProvider resolves with the User', () async {
    when(() => userApiService.getCurrentUser()).thenAnswer(
      (_) async => {
        'user_id': 'u1',
        'phone': '+911234567890',
        'language': 'en',
        'role': 'worker',
        'kyc_status': 'pending',
        'created_at': '2026-01-01T00:00:00Z',
        'dob': null,
      },
    );

    container.listen(egoUserProvider, (previous, next) {});
    await pumpEventQueue();

    final user = _MockUser();
    when(() => user.uid).thenReturn('firebase-uid-1');
    authStateController.add(user);
    await pumpEventQueue();

    final state = container.read(egoUserProvider);
    expect(state.hasError, isFalse);
    expect(state.value?.userId, 'u1');
    verify(() => userApiService.getCurrentUser()).called(1);
  });

  test(
    'case 14: an authentication failure from the backend (e.g. invalid/expired token) '
    'surfaces as a clean AppException, not a raw error, and never crashes the app',
    () async {
      when(() => userApiService.getCurrentUser()).thenThrow(const UnauthorizedException('Invalid authentication token.'));

      container.listen(egoUserProvider, (previous, next) {});
      await pumpEventQueue();

      final user = _MockUser();
      when(() => user.uid).thenReturn('firebase-uid-2');
      authStateController.add(user);
      await pumpEventQueue();

      final state = container.read(egoUserProvider);
      expect(state.hasError, isTrue);
      expect(state.error, isA<UnauthorizedException>());
    },
  );

  test(
    'the current, real backend behavior (501 - no firebase_uid mapping yet, '
    'docs/mvp-backend-audit.md section 12) also surfaces cleanly, not as a crash',
    () async {
      when(() => userApiService.getCurrentUser()).thenThrow(const ServerException());

      container.listen(egoUserProvider, (previous, next) {});
      await pumpEventQueue();

      final user = _MockUser();
      when(() => user.uid).thenReturn('firebase-uid-3');
      authStateController.add(user);
      await pumpEventQueue();

      final state = container.read(egoUserProvider);
      expect(state.hasError, isTrue);
      expect(state.error, isA<ServerException>());
    },
  );

  test('signing out clears the EGO user back to null, without calling the API', () async {
    when(() => userApiService.getCurrentUser()).thenAnswer(
      (_) async => {
        'user_id': 'u1',
        'phone': '+911234567890',
        'language': 'en',
        'role': 'worker',
        'kyc_status': 'pending',
        'created_at': '2026-01-01T00:00:00Z',
        'dob': null,
      },
    );

    container.listen(egoUserProvider, (previous, next) {});
    await pumpEventQueue();

    final user = _MockUser();
    when(() => user.uid).thenReturn('firebase-uid-4');
    authStateController.add(user);
    await pumpEventQueue();
    expect(container.read(egoUserProvider).value, isNotNull);

    authStateController.add(null);
    await pumpEventQueue();

    expect(container.read(egoUserProvider).value, isNull);
    expect(container.read(egoUserProvider).hasError, isFalse);
  });
}
