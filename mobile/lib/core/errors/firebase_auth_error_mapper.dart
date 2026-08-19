import 'package:firebase_auth/firebase_auth.dart';

import 'app_exception.dart';

/// Translates a `FirebaseAuthException` into this app's own
/// [AppException] vocabulary - the same principle `error_mapper.dart`
/// applies to backend/Dio errors, applied here to Firebase's own errors.
/// `PhoneAuthController` calls this instead of duplicating error-handling
/// logic in the screen.
///
/// Switches on `FirebaseAuthException.code` (the SDK's stable,
/// documented error identifier - see
/// https://firebase.google.com/docs/auth/admin/errors) rather than
/// pattern-matching `exception.toString()`, which is not a stable or
/// exhaustive contract.
AppException mapFirebaseAuthException(FirebaseAuthException exception) {
  switch (exception.code) {
    case 'invalid-phone-number':
      return const ValidationAppException('Enter a valid phone number.');

    case 'missing-phone-number':
      return const ValidationAppException('Enter your phone number.');

    case 'invalid-verification-code':
      return const ValidationAppException('That code is incorrect. Please try again.');

    case 'invalid-verification-id':
    case 'session-expired':
    case 'code-expired':
      return const ValidationAppException('That code has expired. Request a new one.');

    case 'user-disabled':
      return const ForbiddenException('This account has been disabled.');

    case 'too-many-requests':
      return const UnknownAppException('Too many attempts. Please wait a moment and try again.');

    case 'quota-exceeded':
      // The Firebase project's SMS quota for the day/project has been
      // used up - a project configuration/billing problem, not something
      // the user did wrong.
      return const UnknownAppException('Unable to send a code right now. Please try again later.');

    case 'captcha-check-failed':
    case 'app-not-authorized':
      // Web's invisible reCAPTCHA (or app verification generally) failed
      // - a configuration problem, not a user error.
      return const UnknownAppException('Verification failed. Please try again.');

    case 'network-request-failed':
      return const NetworkException();

    case 'operation-not-allowed':
      // Either the Phone sign-in provider isn't enabled, or Firebase's
      // SMS region policy (Authentication -> Settings -> SMS region
      // policy) hasn't allowed the number's country yet - a project
      // configuration problem, not something the user did wrong.
      return const UnknownAppException('Sign-in is not available right now. Please try again later.');

    default:
      return const UnknownAppException('Could not complete that request. Please try again.');
  }
}
