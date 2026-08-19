import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import '../../models/applicant_application.dart';

/// Applicants for one job (Task 19 Step 2) - `GET /jobs/{job_id}/applications`,
/// Business-only, job-owner-only (enforced server-side; see
/// docs/access-control.md - "Do not rely only on Flutter UI restrictions").
/// `.family` keyed by `jobId`, same shape as `jobDetailsProvider`
/// (`lib/features/jobs/job_details_controller.dart`, Task 17) - refresh
/// after Accept/Reject is `ref.invalidate(applicantsProvider(jobId))`, the
/// same pattern `job_status_controller.dart` already established for
/// `jobDetailsProvider`.
///
/// `isAutoDispose: true` - a worker applying happens on an entirely
/// separate device/app session, so nothing here can proactively push a
/// refresh into an already-cached list the way Accept/Reject's own
/// `ref.invalidate` can. Without this, re-visiting the same job's
/// Applicants screen later in one business session would keep serving
/// the stale list from the first visit; auto-disposing when the screen
/// isn't watching it means every fresh visit re-fetches for real,
/// so a new application always shows up (plus the existing
/// `RefreshIndicator` for an in-place refresh without leaving the screen).
///
///     ApplicantsScreen -> applicantsProvider(jobId) -> ApplicationRepository.listApplicationsForJob()
///     -> ApiClient -> GET /api/v1/jobs/{jobId}/applications -> FastAPI
final applicantsProvider = FutureProvider.family<List<ApplicantApplication>, String>((ref, jobId) {
  return ref.read(applicationRepositoryProvider).listApplicationsForJob(jobId);
}, isAutoDispose: true);
