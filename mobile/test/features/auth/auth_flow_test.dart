import 'dart:async';

import 'package:inaivu_mobile/core/providers.dart';
import 'package:inaivu_mobile/features/auth/auth_state.dart';
import 'package:inaivu_mobile/features/auth/phone_auth_controller.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _MockFirebaseAuth extends Mock implements FirebaseAuth {}

class _MockUser extends Mock implements User {}

class _MockUserCredential extends Mock implements UserCredential {}

/// Covers the phone+OTP sign-in flow end to end (send code -> verify code
/// -> authenticated), plus logout - as one realistic, continuous flow
/// through the REAL `AuthRepository`/`authStateProvider`, with only
/// `FirebaseAuth` itself mocked (via a controllable stream, simulating
/// how the real SDK emits a new user immediately after
/// `signInWithCredential`, and `null` after sign-out).
///
/// IMPORTANT ordering note: `firebaseAuth.authStateChanges()` returns a
/// BROADCAST stream (`authStateController.stream`) - broadcast streams do
/// NOT replay past events to a listener that subscribes late. Every test
/// below therefore establishes a subscription (`container.listen(...)`)
/// BEFORE pushing anything into `authStateController`, exactly mirroring
/// how `authStateProvider`/`_firebaseUserStreamProvider` only start
/// listening to the real `FirebaseAuth.authStateChanges()` once something
/// first reads them.
void main() {
  late _MockFirebaseAuth firebaseAuth;
  late StreamController<User?> authStateController;
  late ProviderContainer container;

  setUpAll(() {
    registerFallbackValue(Duration.zero);
    registerFallbackValue(PhoneAuthProvider.credential(verificationId: 'fallback-id', smsCode: '000000'));
  });

  setUp(() {
    firebaseAuth = _MockFirebaseAuth();
    authStateController = StreamController<User?>.broadcast();
    when(() => firebaseAuth.authStateChanges()).thenAnswer((_) => authStateController.stream);
    when(() => firebaseAuth.currentUser).thenReturn(null);

    container = ProviderContainer(overrides: [firebaseAuthProvider.overrideWithValue(firebaseAuth)]);
    addTearDown(container.dispose);
    addTearDown(authStateController.close);
  });

  test('starts initializing, then unauthenticated once Firebase reports no user', () async {
    final states = <AuthStatus>[];
    container.listen(authStateProvider, (previous, next) => states.add(next.status), fireImmediately: true);
    await pumpEventQueue();

    expect(states, [AuthStatus.initializing]);

    authStateController.add(null);
    await pumpEventQueue();

    expect(states, [AuthStatus.initializing, AuthStatus.unauthenticated]);
  });

  test('sending a code, then verifying it -> authenticated state', () async {
    final newUser = _MockUser();
    when(() => newUser.uid).thenReturn('new-user-uid');
    when(
      () => firebaseAuth.verifyPhoneNumber(
        phoneNumber: '+919876543210',
        verificationCompleted: any(named: 'verificationCompleted'),
        verificationFailed: any(named: 'verificationFailed'),
        codeSent: any(named: 'codeSent'),
        codeAutoRetrievalTimeout: any(named: 'codeAutoRetrievalTimeout'),
        timeout: any(named: 'timeout'),
      ),
    ).thenAnswer((invocation) async {
      final codeSent = invocation.namedArguments[#codeSent] as PhoneCodeSent;
      codeSent('verification-id-abc', null);
    });
    when(() => firebaseAuth.signInWithCredential(any())).thenAnswer((_) async {
      authStateController.add(newUser); // mirrors the real SDK's sign-in
      return _MockUserCredential();
    });

    // Subscribe before anything is emitted (see class doc comment).
    container.listen(authStateProvider, (previous, next) {});
    await pumpEventQueue();

    final controller = container.read(phoneAuthControllerProvider.notifier);
    final verificationId = await controller.sendOtp(phoneNumber: '+919876543210');
    expect(verificationId, 'verification-id-abc');
    expect(container.read(phoneAuthControllerProvider).hasError, isFalse);

    final success = await controller.verifyOtp(verificationId: verificationId!, smsCode: '123456');
    await pumpEventQueue();

    expect(success, isTrue);
    expect(container.read(phoneAuthControllerProvider).hasError, isFalse);
    expect(container.read(authStateProvider).isAuthenticated, isTrue);
    expect(container.read(authStateProvider).firebaseUser, newUser);
  });

  test('an incorrect code leaves the session unauthenticated with a mapped error', () async {
    when(
      () => firebaseAuth.signInWithCredential(any()),
    ).thenThrow(FirebaseAuthException(code: 'invalid-verification-code'));

    container.listen(authStateProvider, (previous, next) {});
    await pumpEventQueue();
    authStateController.add(null); // establishes unauthenticated before the failed attempt
    await pumpEventQueue();

    final controller = container.read(phoneAuthControllerProvider.notifier);
    final success = await controller.verifyOtp(verificationId: 'verification-id-abc', smsCode: 'wrong-code');

    expect(success, isFalse);
    expect(container.read(phoneAuthControllerProvider).hasError, isTrue);
    expect(container.read(authStateProvider).isUnauthenticated, isTrue);
  });

  test('logout: signOut() ends the session -> unauthenticated state', () async {
    final user = _MockUser();
    when(() => user.uid).thenReturn('some-uid');
    when(() => firebaseAuth.signOut()).thenAnswer((_) async {
      authStateController.add(null);
    });

    container.listen(authStateProvider, (previous, next) {});
    await pumpEventQueue();

    // Start authenticated.
    authStateController.add(user);
    await pumpEventQueue();
    expect(container.read(authStateProvider).isAuthenticated, isTrue);

    await container.read(authRepositoryProvider).signOut();
    await pumpEventQueue();

    verify(() => firebaseAuth.signOut()).called(1);
    expect(container.read(authStateProvider).isUnauthenticated, isTrue);
  });
}
