import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import '../../models/user.dart' as inaivu;
import 'auth_state.dart';

/// Step 6's flow, implemented once, centrally, rather than duplicated
/// inside `SignInController`/`RegisterController`:
///
///     Firebase Auth State -> Firebase UID -> Firebase ID Token
///        -> GET /api/v1/users/me -> FastAPI verifies token -> Inaivu User
///
/// Automatically re-fetches the Inaivu `User` (`UserRepository.getCurrentUser`)
/// every time [authStateProvider] transitions to [AuthStatus.authenticated]
/// (a different Firebase UID signing in triggers a fresh fetch too - the
/// controller doesn't cache across identities), and clears back to
/// `AsyncData(null)` on sign-out. No screen calls `GET /api/v1/users/me`
/// itself.
///
/// ## The known backend gap this deliberately does NOT paper over
///
/// As of this task, `GET /api/v1/users/me` unconditionally returns `501`
/// for every request - `users` has no `firebase_uid` column, so the
/// backend cannot look up "the Inaivu User for this Firebase UID" at all
/// (`docs/mvp-backend-audit.md` section 12, `docs/authentication.md`'s
/// "AUTHENTICATION SCHEMA DECISION REQUIRED"). There is also currently no
/// `POST /api/v1/users` (or any other) endpoint for creating an Inaivu User
/// in the first place - "follow the backend's existing synchronization
/// mechanism" (this task's Step 6/7) is honored literally: there IS no
/// such mechanism yet to follow, so none is invented here. Concretely,
/// this means:
///
/// - Firebase sign-in/registration (Steps 3, 7-9) work completely and are
///   fully testable independent of this gap - `AuthState.authenticated`
///   reflects real, successful Firebase identity, regardless of what
///   happens next.
/// - This controller's state will currently always resolve to
///   `AsyncError` (a `ServerException`/`UnknownAppException`-shaped
///   `AppException`, via the same centralized `ApiClient`/`error_mapper.dart`
///   every other backend call uses - never a raw 501 body) immediately
///   after a real sign-in/registration, until that backend gap is closed.
/// - This is surfaced, not hidden: `inaivuUserProvider`'s `AsyncError` state
///   is exactly what a future screen (or `docs/flutter-authentication.md`'s
///   manual-verification notes) would render as "signed in, but your Inaivu
///   profile could not be loaded yet" - never silently swallowed, and
///   never a reason to invent a client-side workaround (e.g. guessing at
///   a sync endpoint, or trusting a client-supplied user ID) that would
///   violate "the client can never supply a user ID" (docs/user-api.md)
///   or this task's own Step 14 security checklist.
class CurrentInaivuUserController extends AsyncNotifier<inaivu.User?> {
  @override
  FutureOr<inaivu.User?> build() {
    _syncWithAuthState();
    return _fetchIfAuthenticated();
  }

  void _syncWithAuthState() {
    ref.listen(authStateProvider, (previous, next) {
      if (previous?.status == next.status && previous?.firebaseUser?.uid == next.firebaseUser?.uid) {
        return;
      }
      if (next.isAuthenticated) {
        unawaited(refresh());
      } else {
        state = const AsyncData(null);
      }
    });
  }

  Future<inaivu.User?> _fetchIfAuthenticated() async {
    final authState = ref.read(authStateProvider);
    if (!authState.isAuthenticated) return null;
    return ref.read(userRepositoryProvider).getCurrentUser();
  }

  /// Manual retry - e.g. a future "try again" button on a sync-error
  /// banner.
  Future<void> refresh() async {
    if (!ref.read(authStateProvider).isAuthenticated) return;
    state = const AsyncLoading();
    state = await AsyncValue.guard(() => ref.read(userRepositoryProvider).getCurrentUser());
  }
}

final inaivuUserProvider = AsyncNotifierProvider<CurrentInaivuUserController, inaivu.User?>(CurrentInaivuUserController.new);
