import '../../core/network/api_client.dart';

/// Every application-related route - see backend/app/api/v1/endpoints/jobs.py
/// (the two job-scoped ones) and backend/app/api/v1/endpoints/applications.py
/// (the rest). All five require auth; see docs/access-control.md for the
/// exact profile/ownership requirement each one enforces server-side.
class ApplicationApiService {
  ApplicationApiService(this._client);

  final ApiClient _client;

  /// `POST /api/v1/jobs/{jobId}/applications` - Worker-only. No request
  /// body at all server-side - the applicant and job are both derived
  /// from the URL and the authenticated Worker, never client-supplied
  /// (docs/application-api.md's Security section).
  Future<Map<String, dynamic>> applyToJob(String jobId) async {
    final data = await _client.post('/api/v1/jobs/$jobId/applications');
    return data as Map<String, dynamic>;
  }

  /// `GET /api/v1/jobs/{jobId}/applications` - Business-only, job-owner-only.
  Future<List<dynamic>> listApplicationsForJob(String jobId, {int limit = 20, int offset = 0}) async {
    final data = await _client.get(
      '/api/v1/jobs/$jobId/applications',
      queryParameters: {'limit': limit, 'offset': offset},
    );
    return data as List<dynamic>;
  }

  /// `GET /api/v1/applications/me` - Worker-only, always the caller's own.
  Future<List<dynamic>> listMyApplications({int limit = 20, int offset = 0}) async {
    final data = await _client.get('/api/v1/applications/me', queryParameters: {'limit': limit, 'offset': offset});
    return data as List<dynamic>;
  }

  /// `GET /api/v1/applications/{id}` - the applicant worker OR the owning
  /// business; anyone else gets a 403 (mapped to [ForbiddenException] by
  /// `ApiClient`).
  Future<Map<String, dynamic>> getApplication(String applicationId) async {
    final data = await _client.get('/api/v1/applications/$applicationId');
    return data as Map<String, dynamic>;
  }

  /// `DELETE /api/v1/applications/{id}` - Worker-only, own application
  /// only. Not a physical delete server-side - transitions to
  /// `ApplicationStatus.withdrawn` (docs/application-api.md).
  Future<Map<String, dynamic>> withdrawApplication(String applicationId) async {
    final data = await _client.delete('/api/v1/applications/$applicationId');
    return data as Map<String, dynamic>;
  }

  /// `PATCH /api/v1/applications/{id}` - Business-only, job-owner-only.
  /// `status` must be `ApplicationStatus.accepted`/`.rejected`
  /// (docs/application-api.md's transition table) - any other value is
  /// rejected server-side with a 409.
  Future<Map<String, dynamic>> reviewApplication(String applicationId, {required String status}) async {
    final data = await _client.patch('/api/v1/applications/$applicationId', body: {'status': status});
    return data as Map<String, dynamic>;
  }
}
