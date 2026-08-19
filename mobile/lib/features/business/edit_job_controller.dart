import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import '../jobs/job_details_controller.dart';
import '../jobs/job_list_controller.dart';
import 'my_jobs_controller.dart';

/// Job content edits (Task 18 Step 11) - `PATCH /api/v1/jobs/{id}` via
/// the existing `JobRepository.updateJob`, content fields only (no
/// `status` - lifecycle transitions are `JobStatusController`'s job, kept
/// separate to match Step 10/13's "Edit" vs. "Change Status" being
/// distinct actions in the UI). Ownership is verified server-side (a
/// `403` from a non-owner surfaces as a real error here, same as
/// `JobManagementScreen`'s client-side check - see its doc comment for
/// why both exist).
class EditJobController extends AsyncNotifier<void> {
  @override
  FutureOr<void> build() {
    // No initial async work - state starts as `AsyncData(null)` (idle).
  }

  Future<bool> submit(
    String jobId, {
    required String categoryId,
    required String title,
    required String description,
    required String budget,
    required String location,
    String? duration,
  }) async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      await ref
          .read(jobRepositoryProvider)
          .updateJob(
            jobId,
            categoryId: categoryId,
            title: title,
            description: description,
            budget: budget,
            location: location,
            duration: duration,
          );
      ref.invalidate(jobDetailsProvider(jobId));
      await ref.read(myJobsProvider.notifier).refresh();
      ref.invalidate(jobListProvider);
    });
    return !state.hasError;
  }

  void reset() {
    state = const AsyncData(null);
  }
}

final editJobControllerProvider = AsyncNotifierProvider<EditJobController, void>(EditJobController.new);
