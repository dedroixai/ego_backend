import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import '../../models/job.dart';
import '../jobs/job_list_controller.dart';
import 'my_jobs_controller.dart';

/// Job creation (Task 18 Step 5-6) - same established shape as
/// `ApplyController`/`BusinessProfileFormController`
/// (`AsyncNotifier<void>`, `AsyncLoading` -> `AsyncValue.guard`):
///
///     Create Job form -> CreateJobController.submit() -> JobRepository.createJob()
///     -> ApiClient -> POST /api/v1/jobs -> FastAPI
///
/// No `hiring_party_id`/`status` is ever passed - the backend derives the
/// owning business from the authenticated user and always starts a new
/// job as `JobStatus.draft` (see `JobApiService.createJob`'s doc comment
/// and backend/app/schemas/job.py). `AsyncNotifier<void>` (not
/// `AsyncNotifier<Job>`) matches every other submit-style controller in
/// this app - the created `Job` is only needed transiently to navigate
/// away, not as ongoing state anything reads.
class CreateJobController extends AsyncNotifier<void> {
  @override
  FutureOr<void> build() {
    // No initial async work - state starts as `AsyncData(null)` (idle).
  }

  Future<Job?> submit({
    required String categoryId,
    required String title,
    required String description,
    required String budget,
    required String location,
    String? duration,
    String? imageUrl,
  }) async {
    state = const AsyncLoading();
    Job? created;
    state = await AsyncValue.guard(() async {
      created = await ref
          .read(jobRepositoryProvider)
          .createJob(
            categoryId: categoryId,
            title: title,
            description: description,
            budget: budget,
            location: location,
            duration: duration,
            imageUrl: imageUrl,
          );
      // Refresh both "My Jobs" (Business mode) and the public job list
      // (Worker mode) so the new job shows up immediately without a
      // manual pull-to-refresh - mirrors `ApplyController`'s post-success
      // refresh of `myApplicationsProvider`.
      await ref.read(myJobsProvider.notifier).refresh();
      ref.invalidate(jobListProvider);
    });
    return state.hasError ? null : created;
  }

  void reset() {
    state = const AsyncData(null);
  }
}

final createJobControllerProvider = AsyncNotifierProvider<CreateJobController, void>(CreateJobController.new);
