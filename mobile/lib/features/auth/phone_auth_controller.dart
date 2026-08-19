import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/errors/firebase_auth_error_mapper.dart';
import '../../core/providers.dart';
import '../../services/auth/firebase_auth_service.dart';

/// Wraps phone sign-in's loading/error state so `sign_in_screen.dart`
/// only ever renders `AsyncValue` states (loading/error/data) - it never
/// manages a `setState` boolean or try/catch itself. Mirrors the old
/// `SignInController`/`RegisterController` shape exactly (same
/// `AsyncNotifier<void>`, same Firebase-error-mapping approach); the only
/// difference is there are now two actions (send code, verify code)
/// instead of one, and each returns its own result directly rather than
/// only mutating `state` - `state` still drives the loading/error UI the
/// same way, but the screen needs the `verificationId`/success flag back
/// to decide which of its two local steps (phone entry vs code entry) to
/// show. That step itself is plain widget-local state in
/// `sign_in_screen.dart`, exactly like the old screens tracked their own
/// `TextEditingController`s - this controller only ever tracks "is an
/// action in flight, did it fail," never which screen/step is showing.
class PhoneAuthController extends AsyncNotifier<void> {
  @override
  FutureOr<void> build() {
    // No initial async work - state starts as `AsyncData(null)` (idle).
  }

  /// Starts phone verification. Returns the `verificationId` once an SMS
  /// has actually been sent, or `null` if either (a) the number was
  /// auto-verified with no SMS at all (some Android devices - the user is
  /// already signed in at that point, so there's nothing left to verify),
  /// or (b) the request failed (check `state.hasError` to distinguish
  /// from case (a) - both return `null`).
  Future<String?> sendOtp({required String phoneNumber}) async {
    state = const AsyncLoading();
    String? verificationId;
    state = await AsyncValue.guard(() async {
      try {
        final result = await ref.read(authRepositoryProvider).sendOtp(phoneNumber: phoneNumber);
        if (result is OtpCodeSent) verificationId = result.verificationId;
      } on FirebaseAuthException catch (exception) {
        throw mapFirebaseAuthException(exception);
      }
    });
    if (state.hasError) return null;
    return verificationId;
  }

  /// Completes sign-in with the code the user typed in. Returns `true` on
  /// success (Firebase is now signed in; `authStateProvider`/the router
  /// handle navigating away) or `false` on failure (check `state.error`
  /// for the message to show - the caller stays on the code-entry step so
  /// the user can retry without a new SMS).
  Future<bool> verifyOtp({required String verificationId, required String smsCode}) async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      try {
        await ref.read(authRepositoryProvider).verifyOtp(verificationId: verificationId, smsCode: smsCode);
      } on FirebaseAuthException catch (exception) {
        throw mapFirebaseAuthException(exception);
      }
    });
    return !state.hasError;
  }
}

final phoneAuthControllerProvider = AsyncNotifierProvider<PhoneAuthController, void>(PhoneAuthController.new);
