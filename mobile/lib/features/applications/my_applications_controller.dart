import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import '../../models/application.dart';

/// The signed-in Worker's own applications (Task 17 Step 11) -
/// `GET /api/v1/applications/me`. A single shared provider used by BOTH:
///
/// - `MyApplicationsScreen` (the full list, Step 11).
/// - `ApplyButton` (Step 5) - to check "has the current worker already
///   applied to THIS job" before rendering an "Apply" vs "Already
///   Applied" state, by scanning this same list for a matching `jobId`.
///   There is no dedicated "check if I applied to job X" backend endpoint
///   (`docs/application-api.md`'s endpoint list has no such route) - this
///   is the real data available to answer that question, not a guess.
///
/// `ApplyController.apply()` calls [refresh] immediately after a
/// successful submission, so both consumers see the new application
/// without needing their own separate fetch.
class MyApplicationsController extends AsyncNotifier<List<Application>> {
  @override
  FutureOr<List<Application>> build() {
    if (!ref.read(authStateProvider).isAuthenticated) return const [];
    return ref.read(applicationRepositoryProvider).listMyApplications();
  }

  Future<void> refresh() async {
    if (!ref.read(authStateProvider).isAuthenticated) {
      state = const AsyncData([]);
      return;
    }
    state = const AsyncLoading();
    state = await AsyncValue.guard(() => ref.read(applicationRepositoryProvider).listMyApplications());
  }
}

final myApplicationsProvider = AsyncNotifierProvider<MyApplicationsController, List<Application>>(
  MyApplicationsController.new,
);
