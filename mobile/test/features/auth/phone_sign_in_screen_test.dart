import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../test_support/test_app.dart';

class _MockUserCredential extends Mock implements UserCredential {}

/// The single phone+OTP sign-in screen (`sign_in_screen.dart`) - replaces
/// the old email/password sign-in and register screens. Covers both
/// steps (phone entry, code entry), the validation/error states on each,
/// and that a successful verification actually leaves the app
/// authenticated (proving the tap really drove real sign-in, not a
/// no-op) - the same "the app, minus a network and a Firebase project"
/// approach as every other widget test in this project.
const phoneField = Key('phone-number-field');
const otpField = Key('otp-field');

void main() {
  setUpAll(() {
    registerFallbackValue(Duration.zero);
    registerFallbackValue(PhoneAuthProvider.credential(verificationId: 'fallback-id', smsCode: '000000'));
  });

  void stubCodeSent(MockFirebaseAuth auth, {required String verificationId}) {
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
      codeSent(verificationId, null);
    });
  }

  void stubVerificationFailed(MockFirebaseAuth auth, {required String code}) {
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
      final verificationFailed = invocation.namedArguments[#verificationFailed] as PhoneVerificationFailed;
      verificationFailed(FirebaseAuthException(code: code));
    });
  }

  testWidgets('1. shows the phone-entry step first', (tester) async {
    await tester.pumpWidget(buildTestApp(firebaseAuth: signedOutFirebaseAuth()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();

    expect(find.text('Enter your mobile number'), findsOneWidget);
    expect(find.byKey(phoneField), findsOneWidget);
    expect(find.text('+91'), findsOneWidget); // default country code
  });

  testWidgets('2. an invalid phone number is rejected client-side before any Firebase call', (tester) async {
    final auth = signedOutFirebaseAuth();
    await tester.pumpWidget(buildTestApp(firebaseAuth: auth));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(phoneField), '123');
    await tester.tap(find.text('Send code'));
    await tester.pumpAndSettle();

    expect(find.text('Enter a valid mobile number'), findsOneWidget);
    verifyNever(
      () => auth.verifyPhoneNumber(
        phoneNumber: any(named: 'phoneNumber'),
        verificationCompleted: any(named: 'verificationCompleted'),
        verificationFailed: any(named: 'verificationFailed'),
        codeSent: any(named: 'codeSent'),
        codeAutoRetrievalTimeout: any(named: 'codeAutoRetrievalTimeout'),
        timeout: any(named: 'timeout'),
      ),
    );
  });

  testWidgets('3. a valid phone number requests a code and moves to the code-entry step', (tester) async {
    final auth = signedOutFirebaseAuth();
    stubCodeSent(auth, verificationId: 'verification-id-1');

    await tester.pumpWidget(buildTestApp(firebaseAuth: auth));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(phoneField), '9876543210');
    await tester.tap(find.text('Send code'));
    await tester.pumpAndSettle();

    expect(find.text('Enter the code'), findsOneWidget);
    expect(find.textContaining('Sent to +91 9876543210'), findsOneWidget);
  });

  testWidgets('4. Firebase rejecting the phone number shows a clean error, staying on the phone step', (tester) async {
    final auth = signedOutFirebaseAuth();
    stubVerificationFailed(auth, code: 'invalid-phone-number');

    await tester.pumpWidget(buildTestApp(firebaseAuth: auth));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(phoneField), '9876543210');
    await tester.tap(find.text('Send code'));
    await tester.pumpAndSettle();

    expect(find.text('Enter a valid phone number.'), findsOneWidget);
    expect(find.text('Enter the code'), findsNothing); // never advanced to the OTP step
  });

  testWidgets('5. entering the correct code signs the user in (real navigation away from sign-in)', (tester) async {
    final auth = signedOutFirebaseAuth();
    stubCodeSent(auth, verificationId: 'verification-id-1');
    final signedInUser = MockUser();
    when(() => signedInUser.uid).thenReturn('new-user-uid');
    when(() => signedInUser.phoneNumber).thenReturn('+919876543210');
    when(() => auth.signInWithCredential(any())).thenAnswer((_) async {
      when(() => auth.currentUser).thenReturn(signedInUser);
      return _MockUserCredential();
    });

    await tester.pumpWidget(buildTestApp(firebaseAuth: auth));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(phoneField), '9876543210');
    await tester.tap(find.text('Send code'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(otpField), '123456');
    await tester.tap(find.text('Verify & continue'));
    await tester.pumpAndSettle();

    // Explicit navigation on success lands on the dashboard immediately -
    // proves the tap really drove real sign-in, not a no-op.
    expect(find.text('Find work'), findsOneWidget);
    expect(find.text('Enter your mobile number'), findsNothing);
  });

  testWidgets('6. an incorrect code shows a clean error and keeps the verification ID for a retry', (tester) async {
    final auth = signedOutFirebaseAuth();
    stubCodeSent(auth, verificationId: 'verification-id-1');
    when(() => auth.signInWithCredential(any())).thenThrow(FirebaseAuthException(code: 'invalid-verification-code'));

    await tester.pumpWidget(buildTestApp(firebaseAuth: auth));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(phoneField), '9876543210');
    await tester.tap(find.text('Send code'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(otpField), '000000');
    await tester.tap(find.text('Verify & continue'));
    await tester.pumpAndSettle();

    expect(find.text('That code is incorrect. Please try again.'), findsOneWidget);
    // Still on the code-entry step - no new SMS needed to retry.
    expect(find.text('Enter the code'), findsOneWidget);
  });

  testWidgets('7. "Edit" returns to the phone-entry step', (tester) async {
    final auth = signedOutFirebaseAuth();
    stubCodeSent(auth, verificationId: 'verification-id-1');

    await tester.pumpWidget(buildTestApp(firebaseAuth: auth));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(phoneField), '9876543210');
    await tester.tap(find.text('Send code'));
    await tester.pumpAndSettle();
    expect(find.text('Enter the code'), findsOneWidget);

    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();

    expect(find.text('Enter your mobile number'), findsOneWidget);
  });

  testWidgets('8. "Resend code" requests a new SMS for the same number', (tester) async {
    final auth = signedOutFirebaseAuth();
    stubCodeSent(auth, verificationId: 'verification-id-1');

    await tester.pumpWidget(buildTestApp(firebaseAuth: auth));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(phoneField), '9876543210');
    await tester.tap(find.text('Send code'));
    await tester.pumpAndSettle();

    // "Resend code" unlocks once the 30s countdown finishes.
    expect(find.text('Resend code'), findsNothing);
    await tester.pump(const Duration(seconds: 31));
    await tester.tap(find.text('Resend code'));
    await tester.pumpAndSettle();

    verify(
      () => auth.verifyPhoneNumber(
        phoneNumber: '+919876543210',
        verificationCompleted: any(named: 'verificationCompleted'),
        verificationFailed: any(named: 'verificationFailed'),
        codeSent: any(named: 'codeSent'),
        codeAutoRetrievalTimeout: any(named: 'codeAutoRetrievalTimeout'),
        timeout: any(named: 'timeout'),
      ),
    ).called(2); // initial send + resend
  });

  testWidgets('10. the in-screen keypad types the number and backspace deletes', (tester) async {
    await tester.pumpWidget(buildTestApp(firebaseAuth: signedOutFirebaseAuth()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();

    for (final digit in ['9', '8', '7', '6', '5', '4']) {
      await tester.tap(find.text(digit).last);
      await tester.pump();
    }
    await tester.tap(find.byTooltip('Delete'));
    await tester.pump();

    expect(find.text('98765 4'), findsNothing);
    expect(find.text('98765'), findsOneWidget); // grouped as typed, last digit removed
  });

  testWidgets('9. a redirect target survives the sign-in detour', (tester) async {
    final auth = signedOutFirebaseAuth();
    stubCodeSent(auth, verificationId: 'verification-id-1');
    final signedInUser = MockUser();
    when(() => signedInUser.uid).thenReturn('new-user-uid');
    when(() => signedInUser.phoneNumber).thenReturn('+919876543210');
    when(() => auth.signInWithCredential(any())).thenAnswer((_) async {
      when(() => auth.currentUser).thenReturn(signedInUser);
      return _MockUserCredential();
    });

    await tester.pumpWidget(buildTestApp(firebaseAuth: auth));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Applied')); // protected -> redirected to sign-in
    await tester.pumpAndSettle();
    expect(find.text('Enter your mobile number'), findsOneWidget);

    await tester.enterText(find.byKey(phoneField), '9876543210');
    await tester.tap(find.text('Send code'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(otpField), '123456');
    await tester.tap(find.text('Verify & continue'));
    await tester.pumpAndSettle();

    // Landed back on the originally-intended protected route, not the
    // dashboard.
    expect(find.text('My applications'), findsOneWidget);
  });
}
