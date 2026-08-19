import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import '../../models/job.dart';

/// The signed-in Business's own jobs (Task 18 Step 8) -
/// `GET /api/v1/jobs/me` (added to the backend this task specifically for
/// this screen - see `docs/flutter-business-flow.md`). Unlike the public
/// `jobListProvider` (Task 16), this returns every status (draft/open/
/// closed), not just open - and only ever the AUTHENTICATED business's
/// own jobs, enforced server-side (`get_current_business` +
/// `business.user_id`), never a client-side filter over the public
/// listing (Step 8's explicit instruction).
class MyJobsController extends AsyncNotifier<List<Job>> {
  @override
  FutureOr<List<Job>> build() {
    if (!ref.read(authStateProvider).isAuthenticated) return const [];
    return ref.read(jobRepositoryProvider).listMyJobs();
  }

  Future<void> refresh() async {
    if (!ref.read(authStateProvider).isAuthenticated) {
      state = const AsyncData([]);
      return;
    }
    state = const AsyncLoading();
    state = await AsyncValue.guard(() => ref.read(jobRepositoryProvider).listMyJobs());
  }
}

final myJobsProvider = AsyncNotifierProvider<MyJobsController, List<Job>>(MyJobsController.new);
