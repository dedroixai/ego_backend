import '../../core/network/api_client.dart';

/// `GET/POST/PATCH /api/v1/jobs...` - see backend/app/api/v1/endpoints/jobs.py.
/// The two `GET`s are public (no auth required server-side); `POST`/`PATCH`
/// require a Business profile - this class doesn't need to know or
/// enforce that itself, the backend does (403 otherwise) and
/// `AuthInterceptor` attaches whatever token is available, or none.
///
/// The job-scoped application endpoints (`POST/GET /jobs/{id}/applications`)
/// deliberately live in `ApplicationApiService`, not here - grouped by
/// domain concept (Application) to match the repository split Task 14
/// asks for (Step 7), even though the backend's own URL nests them under
/// `/jobs` (see backend/app/api/v1/endpoints/jobs.py's module docstring
/// for why the backend made that choice).
class JobApiService {
  JobApiService(this._client);

  final ApiClient _client;

  /// `GET /api/v1/jobs` - public. `status` defaults to `"open"` server-side
  /// when omitted (see docs/job-lifecycle.md) - pass it explicitly only to
  /// override that default.
  Future<List<dynamic>> listJobs({
    String? status,
    String? categoryId,
    String? location,
    String? search,
    int limit = 20,
    int offset = 0,
  }) async {
    final data = await _client.get(
      '/api/v1/jobs',
      queryParameters: {
        'status': ?status,
        'category_id': ?categoryId,
        'location': ?location,
        'search': ?search,
        'limit': limit,
        'offset': offset,
      },
    );
    return data as List<dynamic>;
  }

  /// `GET /api/v1/jobs/{id}` - public.
  Future<Map<String, dynamic>> getJob(String jobId) async {
    final data = await _client.get('/api/v1/jobs/$jobId');
    return data as Map<String, dynamic>;
  }

  /// `GET /api/v1/jobs/me` - Business-only. Every job the authenticated
  /// business posted, any status (unlike `listJobs`, which defaults to
  /// `open` only) - added to the backend during Task 18 specifically for
  /// this "My Jobs" screen; see backend/app/api/v1/endpoints/jobs.py's
  /// module docstring for why (`JobService.list_by_hiring_party` existed
  /// since backend Task 7 but had no route until now).
  Future<List<dynamic>> listMyJobs({int limit = 20, int offset = 0}) async {
    final data = await _client.get('/api/v1/jobs/me', queryParameters: {'limit': limit, 'offset': offset});
    return data as List<dynamic>;
  }

  /// `POST /api/v1/jobs` - Business-only. Every new job starts as
  /// `JobStatus.draft` server-side (`status` is never accepted here - see
  /// backend/app/schemas/job.py's `JobCreate`, which has no `status`
  /// field at all).
  Future<Map<String, dynamic>> createJob({
    required String categoryId,
    required String title,
    required String description,
    required String budget,
    required String location,
    String? duration,
    String? imageUrl,
  }) async {
    final body = {
      'category_id': categoryId,
      'title': title,
      'description': description,
      'budget': budget,
      'location': location,
      'duration': ?duration,
      'image_url': ?imageUrl,
    };
    final data = await _client.post('/api/v1/jobs', body: body);
    return data as Map<String, dynamic>;
  }

  /// `PATCH /api/v1/jobs/{id}` - Business-only, owner-only (403 for a
  /// different business - docs/mvp-backend-audit.md section 2). Content
  /// fields and a lifecycle `status` transition share one request body
  /// server-side (`JobPatchRequest`); pass only what you're changing.
  Future<Map<String, dynamic>> updateJob(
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
    final body = {
      'category_id': ?categoryId,
      'title': ?title,
      'description': ?description,
      'budget': ?budget,
      'location': ?location,
      'duration': ?duration,
      'status': ?status,
      'image_url': ?imageUrl,
    };
    final data = await _client.patch('/api/v1/jobs/$jobId', body: body);
    return data as Map<String, dynamic>;
  }
}
