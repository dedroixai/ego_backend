import 'package:inaivu_mobile/core/errors/app_exception.dart';
import 'package:inaivu_mobile/core/errors/firebase_auth_error_mapper.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';

/// Covers every `FirebaseAuthException.code` the phone+OTP sign-in flow
/// can produce - see `docs/flutter-authentication.md`'s error table.
void main() {
  group('mapFirebaseAuthException', () {
    test('invalid-phone-number -> ValidationAppException', () {
      final result = mapFirebaseAuthException(FirebaseAuthException(code: 'invalid-phone-number'));
      expect(result, isA<ValidationAppException>());
      expect(result.message, contains('valid phone number'));
    });

    test('missing-phone-number -> ValidationAppException', () {
      final result = mapFirebaseAuthException(FirebaseAuthException(code: 'missing-phone-number'));
      expect(result, isA<ValidationAppException>());
    });

    test('invalid-verification-code -> ValidationAppException', () {
      final result = mapFirebaseAuthException(FirebaseAuthException(code: 'invalid-verification-code'));
      expect(result, isA<ValidationAppException>());
      expect(result.message, contains('incorrect'));
    });

    test('invalid-verification-id / session-expired / code-expired -> the same expired-code message', () {
      final invalidId = mapFirebaseAuthException(FirebaseAuthException(code: 'invalid-verification-id'));
      final sessionExpired = mapFirebaseAuthException(FirebaseAuthException(code: 'session-expired'));
      final codeExpired = mapFirebaseAuthException(FirebaseAuthException(code: 'code-expired'));
      expect(invalidId, isA<ValidationAppException>());
      expect(invalidId.message, sessionExpired.message);
      expect(invalidId.message, codeExpired.message);
    });

    test('user-disabled -> ForbiddenException', () {
      expect(mapFirebaseAuthException(FirebaseAuthException(code: 'user-disabled')), isA<ForbiddenException>());
    });

    test('too-many-requests -> a clean, non-raw message', () {
      final result = mapFirebaseAuthException(FirebaseAuthException(code: 'too-many-requests'));
      expect(result, isA<UnknownAppException>());
      expect(result.message, isNot(contains('FirebaseAuthException')));
    });

    test('quota-exceeded -> a clean message about trying again later (project SMS quota)', () {
      final result = mapFirebaseAuthException(FirebaseAuthException(code: 'quota-exceeded'));
      expect(result, isA<UnknownAppException>());
      expect(result.message, isNot(contains('quota')));
    });

    test('captcha-check-failed -> a clean verification-failed message (web reCAPTCHA)', () {
      final result = mapFirebaseAuthException(FirebaseAuthException(code: 'captcha-check-failed'));
      expect(result, isA<UnknownAppException>());
    });

    test('app-not-authorized -> the same clean message as captcha-check-failed', () {
      final captcha = mapFirebaseAuthException(FirebaseAuthException(code: 'captcha-check-failed'));
      final appNotAuthorized = mapFirebaseAuthException(FirebaseAuthException(code: 'app-not-authorized'));
      expect(appNotAuthorized.message, captcha.message);
    });

    test('network-request-failed -> NetworkException', () {
      expect(mapFirebaseAuthException(FirebaseAuthException(code: 'network-request-failed')), isA<NetworkException>());
    });

    test('operation-not-allowed -> a clean message (provider disabled or SMS region not allowed)', () {
      final result = mapFirebaseAuthException(FirebaseAuthException(code: 'operation-not-allowed'));
      expect(result, isA<UnknownAppException>());
      expect(result.message, isNot(contains('operation-not-allowed')));
    });

    test('an unrecognized code -> a clean generic message, never the raw Firebase code/text', () {
      final result = mapFirebaseAuthException(FirebaseAuthException(code: 'some-new-code-this-app-has-never-seen'));
      expect(result, isA<UnknownAppException>());
      expect(result.message, isNot(contains('some-new-code-this-app-has-never-seen')));
    });
  });
}
