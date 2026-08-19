import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import '../../models/job.dart';

/// A single job, by ID (Task 17 Step 2) - `GET /api/v1/jobs/{job_id}`,
/// public, no sign-in required. `.family` because the dashboard's
/// `jobListProvider` (Task 16) caches the whole open-jobs list, not one
/// job by ID - this is a separate fetch, but goes through the exact same
/// `JobRepository`:
///
///     JobDetailsScreen -> jobDetailsProvider(jobId) -> JobRepository.getJob()
///     -> ApiClient -> GET /api/v1/jobs/{jobId} -> FastAPI
///
/// A `404` (job doesn't exist) surfaces as `AsyncError(NotFoundException)` -
/// `JobDetailsScreen` renders that as a distinct "Job not found" state
/// (Step 4), never a generic error.
final jobDetailsProvider = FutureProvider.family<Job, String>((ref, jobId) {
  return ref.read(jobRepositoryProvider).getJob(jobId);
});
