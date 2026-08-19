import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import 'applicants_controller.dart';
import 'application_details_controller.dart';

/// Accept/Reject an application (Task 19 Step 7) - the same established
/// action-controller shape as `JobStatusController`/`ApplyController`
/// (`AsyncNotifier<void>`, `AsyncLoading` -> `AsyncValue.guard`):
///
///     Accept/Reject button -> ReviewApplicationController.review()
///     -> ApplicationRepository.reviewApplication() -> ApiClient
///     -> PATCH /api/v1/applications/{id} -> FastAPI
///
/// Only ever called with `ApplicationStatus.accepted`/`.rejected` - the
/// only two values `JobMatchService.review_application`'s business
/// transition table allows (docs/application-api.md); an already-terminal
/// application still gets a real `409` here, this UI just never offers
/// the buttons once accepted/rejected (see `application_details_screen.dart`).
///
/// On success, invalidates both `applicantsProvider(jobId)` (Step 9: "refresh
/// application details/list") and `applicationDetailsProvider(applicationId)`
/// so the new status is visible immediately without a manual pull-to-refresh -
/// the same "refresh from the source of truth, never fabricate the new
/// state locally" discipline `ApplyController`/`CreateJobController`
/// already established.
class ReviewApplicationController extends AsyncNotifier<void> {
  @override
  FutureOr<void> build() {
    // No initial async work - state starts as `AsyncData(null)` (idle).
  }

  Future<bool> review({required String applicationId, required String jobId, required String status}) async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      await ref.read(applicationRepositoryProvider).reviewApplication(applicationId, status: status);
      ref.invalidate(applicationDetailsProvider(applicationId));
      ref.invalidate(applicantsProvider(jobId));
      // Step 10's Worker-side sync is NOT done via provider invalidation
      // here - the Worker is a different account/device/app instance
      // entirely, with its own separate Riverpod container, so
      // invalidating anything in THIS container has no effect on theirs.
      // The real mechanism is `my_applications_screen.dart`'s
      // refresh-on-enter: the Worker's `GET /applications/me` simply
      // re-fetches from Supabase (already updated by this very request)
      // the next time they open My Applications.
    });
    return !state.hasError;
  }

  void reset() {
    state = const AsyncData(null);
  }
}

final reviewApplicationControllerProvider = AsyncNotifierProvider<ReviewApplicationController, void>(
  ReviewApplicationController.new,
);
