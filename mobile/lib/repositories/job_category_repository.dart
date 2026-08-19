import '../models/job_category.dart';
import '../services/api/job_category_api_service.dart';

class JobCategoryRepository {
  JobCategoryRepository(this._jobCategoryApiService);

  final JobCategoryApiService _jobCategoryApiService;

  /// Public - no sign-in required.
  Future<List<JobCategory>> listJobCategories({int limit = 100, int offset = 0}) async {
    final jsonList = await _jobCategoryApiService.listJobCategories(limit: limit, offset: offset);
    return jsonList.map((json) => JobCategory.fromJson(json as Map<String, dynamic>)).toList();
  }
}
