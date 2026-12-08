import 'package:firebase_auth/firebase_auth.dart';

import '../services/auth/firebase_auth_service.dart';

/// Identity/session repository - wraps [FirebaseAuthService] for
/// controllers/widgets, the same role every other `*Repository` plays for
/// its corresponding `*ApiService`, even though this one talks to
/// Firebase instead of FastAPI. Kept separate from `UserRepository`
/// (which talks to `GET/PATCH /api/v1/users/me`) deliberately - "am I
/// signed in, and as whom" (Firebase identity) and "what's my Inaivu profile"
/// (backend data) are different concerns.
class AuthRepository {
  AuthRepository(this._firebaseAuthService);

  final FirebaseAuthService _firebaseAuthService;

  Stream<User?> get authStateChanges => _firebaseAuthService.authStateChanges;

  User? get currentUser => _firebaseAuthService.currentUser;

  bool get isSignedIn => _firebaseAuthService.isSignedIn;

  /// Starts phone verification - see [FirebaseAuthService.sendOtp] for the
  /// full contract (E.164 phone number in, an [OtpRequestResult] out).
  Future<OtpRequestResult> sendOtp({required String phoneNumber}) {
    return _firebaseAuthService.sendOtp(phoneNumber: phoneNumber);
  }

  /// Completes sign-in with the SMS code the user typed in. Whether this
  /// is a brand-new account or a returning one is indistinguishable here
  /// (and irrelevant) - Firebase Phone Auth creates the account on first
  /// successful verification automatically.
  Future<void> verifyOtp({required String verificationId, required String smsCode}) {
    return _firebaseAuthService.verifyOtp(verificationId: verificationId, smsCode: smsCode);
  }

  Future<void> signOut() => _firebaseAuthService.signOut();
}
