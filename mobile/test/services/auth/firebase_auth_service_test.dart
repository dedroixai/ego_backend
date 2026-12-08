import 'package:inaivu_mobile/services/auth/firebase_auth_service.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _MockFirebaseAuth extends Mock implements FirebaseAuth {}

class _MockUser extends Mock implements User {}

class _MockUserCredential extends Mock implements UserCredential {}

class _MockPhoneAuthCredential extends Mock implements PhoneAuthCredential {}

/// Proves the app can determine sign-in state, read/refresh the Firebase
/// ID token, and drive phone-number + SMS OTP sign-in - WITHOUT a real
/// Firebase project configured (mocktail stands in for `firebase_auth`'s
/// `FirebaseAuth`).
void main() {
  late _MockFirebaseAuth firebaseAuth;
  late FirebaseAuthService service;

  setUpAll(() {
    registerFallbackValue(Duration.zero);
    registerFallbackValue(PhoneAuthProvider.credential(verificationId: 'fallback-id', smsCode: '000000'));
  });

  setUp(() {
    firebaseAuth = _MockFirebaseAuth();
    service = FirebaseAuthService(firebaseAuth);
  });

  test('isSignedIn is false when currentUser is null', () {
    when(() => firebaseAuth.currentUser).thenReturn(null);
    expect(service.isSignedIn, isFalse);
  });

  test('isSignedIn is true when a user is signed in', () {
    when(() => firebaseAuth.currentUser).thenReturn(_MockUser());
    expect(service.isSignedIn, isTrue);
  });

  test('getIdToken returns null when signed out (no crash, no token)', () async {
    when(() => firebaseAuth.currentUser).thenReturn(null);
    expect(await service.getIdToken(), isNull);
  });

  test('getIdToken returns the token from the signed-in user (refreshed transparently by the SDK)', () async {
    final user = _MockUser();
    when(() => user.getIdToken(any())).thenAnswer((_) async => 'a-fresh-id-token');
    when(() => firebaseAuth.currentUser).thenReturn(user);

    final token = await service.getIdToken();

    expect(token, 'a-fresh-id-token');
  });

  test('authStateChanges proxies FirebaseAuth.authStateChanges()', () {
    final user = _MockUser();
    when(() => firebaseAuth.authStateChanges()).thenAnswer((_) => Stream.value(user));

    expect(service.authStateChanges, emits(user));
  });

  test('signOut delegates to FirebaseAuth.signOut()', () async {
    when(() => firebaseAuth.signOut()).thenAnswer((_) async {});

    await service.signOut();

    verify(() => firebaseAuth.signOut()).called(1);
  });

  group('sendOtp', () {
    test('completes with OtpCodeSent once Firebase reports the SMS was sent', () async {
      when(
        () => firebaseAuth.verifyPhoneNumber(
          phoneNumber: any(named: 'phoneNumber'),
          verificationCompleted: any(named: 'verificationCompleted'),
          verificationFailed: any(named: 'verificationFailed'),
          codeSent: any(named: 'codeSent'),
          codeAutoRetrievalTimeout: any(named: 'codeAutoRetrievalTimeout'),
          timeout: any(named: 'timeout'),
        ),
      ).thenAnswer((invocation) async {
        final codeSent = invocation.namedArguments[#codeSent] as PhoneCodeSent;
        codeSent('verification-id-123', null);
      });

      final result = await service.sendOtp(phoneNumber: '+919876543210');

      expect(result, isA<OtpCodeSent>());
      expect((result as OtpCodeSent).verificationId, 'verification-id-123');
    });

    test('completes with OtpAutoVerified and signs in when Firebase auto-verifies with no SMS', () async {
      final credential = _MockPhoneAuthCredential();
      when(
        () => firebaseAuth.verifyPhoneNumber(
          phoneNumber: any(named: 'phoneNumber'),
          verificationCompleted: any(named: 'verificationCompleted'),
          verificationFailed: any(named: 'verificationFailed'),
          codeSent: any(named: 'codeSent'),
          codeAutoRetrievalTimeout: any(named: 'codeAutoRetrievalTimeout'),
          timeout: any(named: 'timeout'),
        ),
      ).thenAnswer((invocation) async {
        final verificationCompleted = invocation.namedArguments[#verificationCompleted] as PhoneVerificationCompleted;
        verificationCompleted(credential);
      });
      when(() => firebaseAuth.signInWithCredential(any())).thenAnswer((_) async => _MockUserCredential());

      final result = await service.sendOtp(phoneNumber: '+919876543210');

      expect(result, isA<OtpAutoVerified>());
      verify(() => firebaseAuth.signInWithCredential(credential)).called(1);
    });

    test('rethrows as a FirebaseAuthException when verification fails (e.g. invalid-phone-number)', () async {
      when(
        () => firebaseAuth.verifyPhoneNumber(
          phoneNumber: any(named: 'phoneNumber'),
          verificationCompleted: any(named: 'verificationCompleted'),
          verificationFailed: any(named: 'verificationFailed'),
          codeSent: any(named: 'codeSent'),
          codeAutoRetrievalTimeout: any(named: 'codeAutoRetrievalTimeout'),
          timeout: any(named: 'timeout'),
        ),
      ).thenAnswer((invocation) async {
        final verificationFailed = invocation.namedArguments[#verificationFailed] as PhoneVerificationFailed;
        verificationFailed(FirebaseAuthException(code: 'invalid-phone-number'));
      });

      await expectLater(
        service.sendOtp(phoneNumber: 'not-a-phone-number'),
        throwsA(isA<FirebaseAuthException>().having((e) => e.code, 'code', 'invalid-phone-number')),
      );
    });
  });

  group('verifyOtp', () {
    test('signs in with a PhoneAuthProvider credential built from the verification ID and SMS code', () async {
      when(() => firebaseAuth.signInWithCredential(any())).thenAnswer((_) async => _MockUserCredential());

      await service.verifyOtp(verificationId: 'verification-id-123', smsCode: '123456');

      verify(() => firebaseAuth.signInWithCredential(any(that: isA<PhoneAuthCredential>()))).called(1);
    });
  });
}
