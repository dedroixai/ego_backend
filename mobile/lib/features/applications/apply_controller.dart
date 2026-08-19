import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import 'my_applications_controller.dart';

/// Application submission (Task 17 Step 8) - mirrors
/// `SignInController`/`RegisterController`'s established shape exactly
/// (`AsyncNotifier<void>`, an action method that sets
/// `AsyncLoading`/`AsyncValue.guard`, Step 1: reuse the existing pattern):
///
///     Apply button -> ApplyController.apply(jobId) -> ApplicationRepository.applyToJob()
///     -> ApiClient -> POST /api/v1/jobs/{jobId}/applications -> FastAPI
///
/// No Worker ID is ever passed here or anywhere below this - the backend
/// derives the applicant from the authenticated Firebase user
/// (`docs/application-api.md`'s Security section; `applyToJob(jobId)`
/// takes only the job ID, matching `ApplicationRepository`'s existing
/// signature from Task 14 - nothing new needed there, Step 1's "do not
/// duplicate").
///
/// On success, immediately refreshes [myApplicationsProvider] so the
/// "already applied" check (`ApplyButton`) and `MyApplicationsScreen` both
/// reflect the new application without a manual pull-to-refresh (Step
/// 10's "Application submitted -> confirmation -> My Applications" only
/// makes sense if the list is actually current by the time they get
/// there).
class ApplyController extends AsyncNotifier<void> {
  @override
  FutureOr<void> build() {
    // No initial async work - state starts as `AsyncData(null)` (idle).
  }

  Future<void> apply(String jobId) async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      await ref.read(applicationRepositoryProvider).applyToJob(jobId);
      await ref.read(myApplicationsProvider.notifier).refresh();
    });
  }

  /// Back to idle - e.g. after showing a duplicate/error message so a
  /// retry attempt isn't stuck reading the previous error.
  void reset() {
    state = const AsyncData(null);
  }
}

final applyControllerProvider = AsyncNotifierProvider<ApplyController, void>(ApplyController.new);
