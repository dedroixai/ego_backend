import '../models/job.dart';
import '../services/api/job_api_service.dart';

class JobRepository {
  JobRepository(this._jobApiService);

  final JobApiService _jobApiService;

  /// Public - no sign-in required. Defaults to `status="open"`
  /// server-side (see `JobApiService.listJobs`).
  Future<List<Job>> listJobs({
    String? status,
    String? categoryId,
    String? location,
    String? search,
    int limit = 20,
    int offset = 0,
  }) async {
    final jsonList = await _jobApiService.listJobs(
      status: status,
      categoryId: categoryId,
      location: location,
      search: search,
      limit: limit,
      offset: offset,
    );
    return jsonList.map((json) => Job.fromJson(json as Map<String, dynamic>)).toList();
  }

  /// Public - no sign-in required.
  Future<Job> getJob(String jobId) async {
    final json = await _jobApiService.getJob(jobId);
    return Job.fromJson(json);
  }

  /// Business-only. Every job the authenticated business posted, any
  /// status - see `JobApiService.listMyJobs`.
  Future<List<Job>> listMyJobs({int limit = 20, int offset = 0}) async {
    final jsonList = await _jobApiService.listMyJobs(limit: limit, offset: offset);
    return jsonList.map((json) => Job.fromJson(json as Map<String, dynamic>)).toList();
  }

  /// Business-only (enforced server-side, 403 otherwise).
  Future<Job> createJob({
    required String categoryId,
    required String title,
    required String description,
    required String budget,
    required String location,
    String? duration,
    String? imageUrl,
  }) async {
    final json = await _jobApiService.createJob(
      categoryId: categoryId,
      title: title,
      description: description,
      budget: budget,
      location: location,
      duration: duration,
      imageUrl: imageUrl,
    );
    return Job.fromJson(json);
  }

  /// Business-only, owner-only. Pass `status` to also transition the
  /// job's lifecycle (e.g. `JobStatus.open` to publish a draft) - see
  /// docs/job-lifecycle.md for the allowed transitions.
  Future<Job> updateJob(
    String jobId, {
    String? categoryId,
    String? title,
    String? description,
    String? budget,
    String? location,
    String? duration,
    String? status,
    String? imageUrl,
  }) async {
    final json = await _jobApiService.updateJob(
      jobId,
      categoryId: categoryId,
      title: title,
      description: description,
      budget: budget,
      location: location,
      duration: duration,
      status: status,
      imageUrl: imageUrl,
    );
    return Job.fromJson(json);
  }
}
