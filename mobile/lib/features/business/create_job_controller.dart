import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import '../../models/job.dart';
import '../jobs/job_list_controller.dart';
import 'my_jobs_controller.dart';

/// Outcome of "Post job": the created job, and whether it also went live.
/// A job is always created as a `draft` by the backend (`POST /jobs`), then
/// published with the same `PATCH /jobs/{id}` status transition the Manage
/// job screen uses. If only that second call fails, the draft still exists
/// and can be published from Manage job - never silently lost.
typedef CreateJobResult = ({Job job, bool published});

class CreateJobController extends AsyncNotifier<void> {
  @override
  FutureOr<void> build() {
    // No initial async work - state starts as `AsyncData(null)` (idle).
  }

  /// Returns `null` on a failed CREATE (read `state.error`), otherwise
  /// the created job and whether publishing it succeeded.
  Future<CreateJobResult?> submit({
    required String categoryId,
    required String title,
    required String description,
    required String budget,
    required String location,
    String? duration,
    String? imageUrl,
    bool publish = false,
  }) async {
    state = const AsyncLoading();
    Job? created;
    var published = false;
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
      if (publish) {
        try {
          created = await ref.read(jobRepositoryProvider).updateJob(created!.jobId, status: JobStatus.open);
          published = true;
        } catch (_) {
          // Draft exists; the caller tells the user to publish it from
          // Manage job.
        }
      }
      await ref.read(myJobsProvider.notifier).refresh();
      ref.invalidate(jobListProvider);
    });
    final job = created;
    if (state.hasError || job == null) return null;
    return (job: job, published: published);
  }

  void reset() {
    state = const AsyncData(null);
  }
}

final createJobControllerProvider = AsyncNotifierProvider<CreateJobController, void>(CreateJobController.new);
