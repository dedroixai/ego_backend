import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import '../jobs/job_details_controller.dart';
import '../jobs/job_list_controller.dart';
import 'my_jobs_controller.dart';

/// Lifecycle status transitions (Task 18 Step 13) - one controller,
/// `.family` per job ID so the Job Management screen's button state
/// (loading/error) is scoped to the specific job being changed, not
/// global. Only ever called with a `status` value that
/// `docs/job-lifecycle.md` / `JobService._VALID_TRANSITIONS`
/// (backend/app/services/job_service.py) actually allows for the job's
/// CURRENT status - `JobManagementScreen` computes which buttons to show
/// from that same table, this controller doesn't re-validate it
/// client-side (the backend is the authority; an invalid transition still
/// surfaces as a real `422`/`409` here, not silently allowed).
class JobStatusController extends AsyncNotifier<void> {
  @override
  FutureOr<void> build() {
    // No initial async work - state starts as `AsyncData(null)` (idle).
  }

  Future<bool> updateStatus(String jobId, String status) async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      await ref.read(jobRepositoryProvider).updateJob(jobId, status: status);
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

final jobStatusControllerProvider = AsyncNotifierProvider<JobStatusController, void>(JobStatusController.new);
