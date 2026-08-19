import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import '../../models/job_category.dart';

/// Backs the Create Job form's category picker (Task 18 Step 5). Plain
/// `FutureProvider` (not an `AsyncNotifier`) - categories are shared,
/// public reference data with no per-user mutation, so there's nothing
/// here beyond "fetch it, cache it." Retry after an error just
/// re-invalidates this provider (see `JobCategoriesRetryButton` usage in
/// `create_job_screen.dart`).
final jobCategoriesProvider = FutureProvider<List<JobCategory>>((ref) {
  return ref.read(jobCategoryRepositoryProvider).listJobCategories();
});
