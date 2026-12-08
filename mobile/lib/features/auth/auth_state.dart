import 'package:equatable/equatable.dart';
import 'package:firebase_auth/firebase_auth.dart' as firebase_auth;

/// The three states Step 4 asks for. Deliberately just three - no
/// "authenticated but Inaivu profile pending" fourth state here, because
/// this is specifically Firebase identity state ("is someone signed
/// in"), not "has their Inaivu profile finished loading" - that's a
/// separate, later concern (see `UserRepository`/whatever future
/// controller calls `GET /api/v1/users/me` after this becomes
/// `authenticated` - Step 6). Conflating the two would mean a slow or
/// currently-blocked (`docs/mvp-backend-audit.md` section 12) backend
/// call could make the router think the user isn't signed in at all,
/// which isn't true and isn't this enum's job to represent.
enum AuthStatus {
  /// Firebase hasn't reported a definitive sign-in state yet - the very
  /// first moment after app launch, before `authStateChanges()` has
  /// emitted anything. Not the same as "unauthenticated" - the router
  /// should not redirect protected routes to sign-in while `initializing`
  /// is still possible to resolve to `authenticated` a moment later.
  initializing,
  unauthenticated,
  authenticated,
}

/// Centralized authentication state (Step 4) - `authStateProvider` in
/// `lib/core/providers.dart` is the single place this is computed, derived
/// from `AuthRepository.authStateChanges`
/// (Firebase Auth State -> Auth Repository -> Auth State -> Router/UI, per
/// this task's own diagram). No screen/widget should track its own
/// "am I logged in" boolean - they all read this instead.
class AuthState extends Equatable {
  const AuthState._({required this.status, this.firebaseUser});

  const AuthState.initializing() : this._(status: AuthStatus.initializing);

  const AuthState.unauthenticated() : this._(status: AuthStatus.unauthenticated);

  const AuthState.authenticated(firebase_auth.User user) : this._(status: AuthStatus.authenticated, firebaseUser: user);

  final AuthStatus status;

  /// Only non-null when [status] is [AuthStatus.authenticated]. The raw
  /// Firebase user - exposed for the rare case a widget needs e.g.
  /// `firebaseUser.phoneNumber` for display; nothing here is Inaivu
  /// application data (that's `UserRepository`'s `User` model, a
  /// different type).
  final firebase_auth.User? firebaseUser;

  bool get isAuthenticated => status == AuthStatus.authenticated;
  bool get isInitializing => status == AuthStatus.initializing;
  bool get isUnauthenticated => status == AuthStatus.unauthenticated;

  @override
  List<Object?> get props => [status, firebaseUser?.uid];
}
