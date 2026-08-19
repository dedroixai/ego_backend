import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import '../../models/job.dart';

/// Public job discovery (Task 16 Step 9) - the dashboard's job preview
/// and the full `/jobs` screen both read this ONE provider (Riverpod
/// caches it, so switching between them doesn't re-fetch). No widget
/// calls `JobRepository`/`JobApiService`/`ApiClient` directly:
///
///     Widget -> JobListController -> JobRepository -> ApiClient -> FastAPI
///
/// Public endpoint - works identically whether the user is signed in or
/// not (`AuthInterceptor` just omits the token when signed out; the
/// backend doesn't require one for `GET /api/v1/jobs` either way - see
/// docs/access-control.md).
class JobListController extends AsyncNotifier<List<Job>> {
  String? _search;
  String? _categoryId;

  @override
  FutureOr<List<Job>> build() {
    return ref.read(jobRepositoryProvider).listJobs(search: _search, categoryId: _categoryId);
  }

  /// Pull-to-refresh / "Try again" after an error - re-applies whatever
  /// search/category filter (if any) is currently active, rather than
  /// silently dropping it.
  Future<void> refresh() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(
      () => ref.read(jobRepositoryProvider).listJobs(search: _search, categoryId: _categoryId),
    );
  }

  /// Title search (Task: search bar) - a plain substring match against
  /// the backend's `search` query param (`JobRepository.listJobs`), not
  /// client-side filtering, so it actually searches jobs beyond whatever
  /// page happens to already be loaded. An empty/whitespace-only query
  /// clears the search and returns to the unfiltered list.
  Future<void> search(String query) async {
    _search = query.trim().isEmpty ? null : query.trim();
    state = const AsyncLoading();
    state = await AsyncValue.guard(
      () => ref.read(jobRepositoryProvider).listJobs(search: _search, categoryId: _categoryId),
    );
  }

  /// Category filter (Task: category chips) - a real backend filter
  /// (`category_id`), same principle as [search]. Passing the
  /// already-selected category again clears it (tap to toggle off).
  Future<void> filterByCategory(String? categoryId) async {
    _categoryId = _categoryId == categoryId ? null : categoryId;
    state = const AsyncLoading();
    state = await AsyncValue.guard(
      () => ref.read(jobRepositoryProvider).listJobs(search: _search, categoryId: _categoryId),
    );
  }

  String? get selectedCategoryId => _categoryId;
}

final jobListProvider = AsyncNotifierProvider<JobListController, List<Job>>(JobListController.new);
