import 'dart:async';

import 'package:inaivu_mobile/core/errors/app_exception.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../test_support/test_app.dart';

class _MockUserCredential extends Mock implements UserCredential {}

/// Registration/onboarding flow (`sign_in_screen.dart`'s `_isNewUser`,
/// `role_selection_screen.dart`, `kyc_placeholder_screen.dart`) - a
/// brand-new sign-in (neither a Worker nor a Business profile exists
/// yet) is routed through role selection -> profile creation -> a KYC
/// placeholder -> the dashboard, instead of straight to the dashboard.
/// Reached the real way: phone entry -> OTP -> real navigation, exactly
/// like `phone_sign_in_screen_test.dart`.
///
/// Uses a real `StreamController`-backed `authStateChanges()` (not the
/// shared `signedOutFirebaseAuth()` helper's fixed `Stream.value(null)`)
/// and actually pushes the signed-in user onto it once
/// `signInWithCredential` succeeds - `WorkerProfileStatusController`/
/// `BusinessProfileStatusController` (reached immediately after sign-in
/// here, unlike every other flow that only reaches them from an
/// already-settled dashboard) gate on `authStateProvider`, which is
/// itself derived from this stream, not from `FirebaseAuth.currentUser`
/// directly - a one-shot stream that never emits the transition would
/// leave them stuck reporting "loading" forever. Same pattern
/// `job_details_screen_test.dart`'s "Step 16" 401 test already
/// established for the reverse (signed-in -> signed-out) transition.
void main() {
  setUpAll(() {
    registerFallbackValue(Duration.zero);
    registerFallbackValue(PhoneAuthProvider.credential(verificationId: 'fallback-id', smsCode: '000000'));
  });

  (MockFirebaseAuth, StreamController<User?>) newUserAuth() {
    final auth = MockFirebaseAuth();
    final authStateController = StreamController<User?>.broadcast();
    when(() => auth.authStateChanges()).thenAnswer((_) => authStateController.stream);
    User? currentUser;
    when(() => auth.currentUser).thenAnswer((_) => currentUser);

    when(
      () => auth.verifyPhoneNumber(
        phoneNumber: any(named: 'phoneNumber'),
        verificationCompleted: any(named: 'verificationCompleted'),
        verificationFailed: any(named: 'verificationFailed'),
        codeSent: any(named: 'codeSent'),
        codeAutoRetrievalTimeout: any(named: 'codeAutoRetrievalTimeout'),
        timeout: any(named: 'timeout'),
      ),
    ).thenAnswer((invocation) async {
      final codeSent = invocation.namedArguments[#codeSent] as PhoneCodeSent;
      codeSent('verification-id-1', null);
    });

    final signedInUser = MockUser();
    when(() => signedInUser.uid).thenReturn('new-user-uid');
    when(() => signedInUser.phoneNumber).thenReturn('+919876543210');
    when(() => auth.signInWithCredential(any())).thenAnswer((_) async {
      currentUser = signedInUser;
      authStateController.add(signedInUser);
      return _MockUserCredential();
    });

    return (auth, authStateController);
  }

  Future<void> signIn(WidgetTester tester, MockFirebaseAuth auth, StreamController<User?> authStateController) async {
    authStateController.add(null); // establish the subscription as signed-out first
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('phone-number-field')), '9876543210');
    await tester.tap(find.text('Send code'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('otp-field')), '123456');
    await tester.tap(find.text('Verify & continue'));
    await tester.pumpAndSettle();
  }

  testWidgets('A brand-new user is routed through role selection, not straight to the dashboard', (tester) async {
    final (auth, authStateController) = newUserAuth();
    addTearDown(authStateController.close);

    final workerApiService = MockWorkerApiService();
    when(() => workerApiService.getMyProfile()).thenThrow(const NotFoundException());
    final businessApiService = MockBusinessApiService();
    when(() => businessApiService.getMyProfile()).thenThrow(const NotFoundException());

    await tester.pumpWidget(
      buildTestApp(firebaseAuth: auth, workerApiService: workerApiService, businessApiService: businessApiService),
    );
    await signIn(tester, auth, authStateController);

    expect(find.text('What brings you here?'), findsOneWidget);
    expect(find.text('Enter your mobile number'), findsNothing);
  });

  testWidgets('Choosing "I want work" creates a Worker profile then continues through KYC to the dashboard', (
    tester,
  ) async {
    final (auth, authStateController) = newUserAuth();
    addTearDown(authStateController.close);

    final workerApiService = MockWorkerApiService();
    final businessApiService = MockBusinessApiService();
    when(() => businessApiService.getMyProfile()).thenThrow(const NotFoundException());

    var created = false;
    when(() => workerApiService.getMyProfile()).thenAnswer((_) async {
      if (!created) throw const NotFoundException();
      return fakeWorkerJson(name: 'Asha');
    });
    when(
      () => workerApiService.createMyProfile(
        name: any(named: 'name'),
        skills: any(named: 'skills'),
        serviceLocations: any(named: 'serviceLocations'),
        experience: any(named: 'experience'),
        expectedWage: any(named: 'expectedWage'),
        availability: any(named: 'availability'),
      ),
    ).thenAnswer((_) async {
      created = true;
      return fakeWorkerJson(name: 'Asha');
    });

    await tester.pumpWidget(
      buildTestApp(firebaseAuth: auth, workerApiService: workerApiService, businessApiService: businessApiService),
    );
    await signIn(tester, auth, authStateController);

    expect(find.text('What brings you here?'), findsOneWidget);
    await tester.tap(find.text('I want work'));
    await tester.pumpAndSettle();

    expect(find.text('Tell us about you'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('worker-name-field')), 'Asha');
    await tester.tap(find.text('Electrician'));
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(find.text('Where do you work?'), findsOneWidget);
    await tester.tap(find.text('Create profile'));
    await tester.pumpAndSettle();

    // Profile creation continues to the KYC placeholder, not back to
    // the dashboard directly.
    expect(find.text('Identity verification'), findsOneWidget);

    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();

    expect(find.text('Hi Asha 👋'), findsOneWidget);
    expect(find.text('Identity verification'), findsNothing);
    verify(
      () => workerApiService.createMyProfile(
        name: 'Asha',
        skills: ['Electrician'],
        serviceLocations: ['Mumbai'], // prefilled from the device location
        experience: any(named: 'experience'),
        expectedWage: any(named: 'expectedWage'),
        availability: any(named: 'availability'),
      ),
    ).called(1);
  });

  testWidgets('Choosing "I want to hire" requires an account type before the profile can be created', (tester) async {
    final (auth, authStateController) = newUserAuth();
    addTearDown(authStateController.close);

    final workerApiService = MockWorkerApiService();
    when(() => workerApiService.getMyProfile()).thenThrow(const NotFoundException());
    final businessApiService = MockBusinessApiService();
    when(() => businessApiService.getMyProfile()).thenThrow(const NotFoundException());

    await tester.pumpWidget(
      buildTestApp(firebaseAuth: auth, workerApiService: workerApiService, businessApiService: businessApiService),
    );
    await signIn(tester, auth, authStateController);

    await tester.tap(find.text('I want to hire'));
    await tester.pumpAndSettle();

    expect(find.text('Set up your business'), findsOneWidget);
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(find.text('How are you hiring?'), findsOneWidget);
    expect(find.text('Company / Organization'), findsOneWidget);
    expect(find.text('Individual / Household'), findsOneWidget);

    await tester.tap(find.text('Create profile'));
    await tester.pump();

    expect(find.text('Please choose an account type'), findsOneWidget);
    verifyNever(
      () => businessApiService.createMyProfile(
        accountType: any(named: 'accountType'),
        businessName: any(named: 'businessName'),
        address: any(named: 'address'),
      ),
    );
  });

  testWidgets('A returning user with an existing Worker profile skips onboarding entirely', (tester) async {
    final (auth, authStateController) = newUserAuth();
    addTearDown(authStateController.close);

    final workerApiService = MockWorkerApiService();
    when(() => workerApiService.getMyProfile()).thenAnswer((_) async => fakeWorkerJson());

    await tester.pumpWidget(buildTestApp(firebaseAuth: auth, workerApiService: workerApiService));
    await signIn(tester, auth, authStateController);

    expect(find.text('Find work'), findsOneWidget);
    expect(find.text('What brings you here?'), findsNothing);
  });

  testWidgets('A role picked on the welcome screen skips role selection after OTP', (tester) async {
    final (auth, authStateController) = newUserAuth();
    addTearDown(authStateController.close);

    final workerApiService = MockWorkerApiService();
    when(() => workerApiService.getMyProfile()).thenThrow(const NotFoundException());
    final businessApiService = MockBusinessApiService();
    when(() => businessApiService.getMyProfile()).thenThrow(const NotFoundException());

    await tester.pumpWidget(
      buildTestApp(
        firebaseAuth: auth,
        workerApiService: workerApiService,
        businessApiService: businessApiService,
        initialLocation: '/welcome',
      ),
    );
    authStateController.add(null);
    await tester.pumpAndSettle();
    await tester.tap(find.text('I want to hire'));
    await tester.pumpAndSettle();
    await signIn(tester, auth, authStateController);

    expect(find.text('What brings you here?'), findsNothing);
    expect(find.text('Set up your business'), findsOneWidget);
  });
}
