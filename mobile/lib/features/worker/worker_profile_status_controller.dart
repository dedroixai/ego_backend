import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/errors/app_exception.dart';
import '../../core/providers.dart';
import '../../models/worker.dart';

/// Whether the signed-in user has a Worker profile yet (Task 16 Step 6:
/// "Use the backend/user profile information to determine available
/// capabilities. Do not assume a user has both Worker and Business
/// profiles"). Backed by a real `GET /api/v1/workers/me` call
/// (`WorkerRepository.getMyProfile`) - not inferred or guessed
/// client-side.
///
/// Lazy by design: only fetches when something actually watches
/// [workerProfileStatusProvider] - i.e. only when the dashboard is
/// showing Worker mode AND the user is signed in (`DashboardScreen` only
/// watches this inside that branch). Switching to Business mode, or being
/// signed out, never triggers this call.
///
/// `404` (`NotFoundException` - no Worker profile exists yet) is treated
/// as a normal, expected outcome (`WorkerProfileStatus.noProfile`), NOT
/// an error - a brand new user without a Worker profile yet is not a
/// failure state. Any other `AppException` (including today's `501` -
/// see `docs/mvp-backend-audit.md` section 12) is a real error, shown as
/// one (Step 7: "Do NOT simply hide authorization errors").
sealed class WorkerProfileStatus {
  const WorkerProfileStatus();
}

final class WorkerProfileLoading extends WorkerProfileStatus {
  const WorkerProfileLoading();
}

final class WorkerProfileFound extends WorkerProfileStatus {
  const WorkerProfileFound(this.worker);
  final Worker worker;
}

final class WorkerProfileMissing extends WorkerProfileStatus {
  const WorkerProfileMissing();
}

final class WorkerProfileError extends WorkerProfileStatus {
  const WorkerProfileError(this.exception);
  final AppException exception;
}

class WorkerProfileStatusController extends AsyncNotifier<WorkerProfileStatus> {
  @override
  FutureOr<WorkerProfileStatus> build() {
    // Both directions matter, not just "becomes unauthenticated" - this
    // provider isn't autoDispose, so once created (e.g. by
    // `NearbyJobsSection`, which watches it even while signed out - see
    // `nearby_jobs_provider.dart`) it stays alive and stuck on whatever
    // it first observed. Without also refetching on "becomes
    // authenticated," a Worker who opens the app signed out and THEN
    // signs in would be stuck reading the stale
    // `WorkerProfileLoading()` this returns below - never `Found`/
    // `Missing` - for the rest of the session, found via a real
    // onboarding-flow test where `WorkerProfileScreen`, reached
    // immediately after sign-in, never progressed past its own internal
    // loading state. Mirrors the already-correct pattern
    // `CurrentInaivuUserController._syncWithAuthState` established.
    ref.listen(authStateProvider, (previous, next) {
      if (previous?.status == next.status) return;
      if (next.isAuthenticated) {
        unawaited(refresh());
      } else {
        state = const AsyncData(WorkerProfileLoading());
      }
    });
    return _fetch();
  }

  Future<WorkerProfileStatus> _fetch() async {
    if (!ref.read(authStateProvider).isAuthenticated) {
      return const WorkerProfileLoading();
    }
    try {
      final worker = await ref.read(workerRepositoryProvider).getMyProfile();
      return WorkerProfileFound(worker);
    } on NotFoundException {
      return const WorkerProfileMissing();
    } on AppException catch (exception) {
      return WorkerProfileError(exception);
    }
  }

  Future<void> refresh() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(_fetch);
  }
}

final workerProfileStatusProvider = AsyncNotifierProvider<WorkerProfileStatusController, WorkerProfileStatus>(
  WorkerProfileStatusController.new,
);
