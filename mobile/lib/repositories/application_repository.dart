import '../models/applicant_application.dart';
import '../models/application.dart';
import '../services/api/application_api_service.dart';

class ApplicationRepository {
  ApplicationRepository(this._applicationApiService);

  final ApplicationApiService _applicationApiService;

  /// Worker-only. No body - see `ApplicationApiService.applyToJob`.
  Future<Application> applyToJob(String jobId) async {
    final json = await _applicationApiService.applyToJob(jobId);
    return Application.fromJson(json);
  }

  /// Business-only, job-owner-only. Returns [ApplicantApplication] (Task
  /// 19) - the backend now embeds a `WorkerSummary` per application so
  /// the Business can see who they're reviewing, not just an opaque
  /// `worker_id` (`JobMatchWithWorkerResponse`,
  /// backend/app/schemas/job_match.py).
  Future<List<ApplicantApplication>> listApplicationsForJob(String jobId, {int limit = 20, int offset = 0}) async {
    final jsonList = await _applicationApiService.listApplicationsForJob(jobId, limit: limit, offset: offset);
    return jsonList.map((json) => ApplicantApplication.fromJson(json as Map<String, dynamic>)).toList();
  }

  /// Worker-only, always the caller's own applications.
  Future<List<Application>> listMyApplications({int limit = 20, int offset = 0}) async {
    final jsonList = await _applicationApiService.listMyApplications(limit: limit, offset: offset);
    return jsonList.map((json) => Application.fromJson(json as Map<String, dynamic>)).toList();
  }

  /// Applicant worker OR owning business - see docs/access-control.md.
  /// Returns [ApplicantApplication] (Task 19) - this endpoint is always
  /// worker-enriched now, harmless when the viewer is the applicant
  /// themselves (it's just their own summary).
  Future<ApplicantApplication> getApplication(String applicationId) async {
    final json = await _applicationApiService.getApplication(applicationId);
    return ApplicantApplication.fromJson(json);
  }

  /// Worker-only, own application only. Not a physical delete server-side.
  Future<Application> withdrawApplication(String applicationId) async {
    final json = await _applicationApiService.withdrawApplication(applicationId);
    return Application.fromJson(json);
  }

  /// Business-only, job-owner-only. `status` must be
  /// `ApplicationStatus.accepted`/`.rejected`.
  Future<Application> reviewApplication(String applicationId, {required String status}) async {
    final json = await _applicationApiService.reviewApplication(applicationId, status: status);
    return Application.fromJson(json);
  }
}
