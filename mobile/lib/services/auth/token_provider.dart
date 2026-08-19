/// Narrow interface the networking layer depends on to attach an
/// `Authorization` header - deliberately NOT a dependency on
/// `FirebaseAuthService` directly. This keeps `core/network` ignorant of
/// Firebase entirely (it only knows "something can hand me a token
/// string") and lets tests supply a fake token source without touching
/// Firebase at all (see `test/core/network/auth_interceptor_test.dart`).
abstract interface class TokenProvider {
  /// The current user's Firebase ID token, or `null` if signed out.
  /// Implementations are expected to return an already-valid (auto
  /// refreshed if necessary) token - callers never need to think about
  /// expiry themselves.
  Future<String?> getIdToken();
}
