import '../../core/network/api_client.dart';

/// `GET /api/v1/job-categories` - public, read-only. See
/// backend/app/api/v1/endpoints/job_categories.py's module docstring for
/// why this exists and why there's no create/update/delete here.
class JobCategoryApiService {
  JobCategoryApiService(this._client);

  final ApiClient _client;

  Future<List<dynamic>> listJobCategories({int limit = 100, int offset = 0}) async {
    final data = await _client.get('/api/v1/job-categories', queryParameters: {'limit': limit, 'offset': offset});
    return data as List<dynamic>;
  }
}
