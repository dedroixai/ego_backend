import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import '../../models/job.dart';
import '../dashboard/device_location_controller.dart';
import '../worker/worker_profile_status_controller.dart';

/// "Jobs near you" (Task: location + price matching) - a real backend
/// query (`JobRepository.listJobs(location: ...)`, the same substring
/// filter `JobRepository`/`JobApiService` already expose), not a
/// client-side re-filter of `jobListProvider`'s own results.
///
/// Location match: the device's detected city (`DeviceLocationController`
/// - display-only there, but this is exactly the "real feature" that
/// doc comment said would need backend changes to support distance -
/// this still doesn't do that; it reuses the existing plain-text
/// `location` filter with just the city name, not a coordinate radius
/// query).
///
/// Price match: when the signed-in worker has a Worker profile with
/// `expectedWage` set, results are sorted by closeness to it (client-side
/// sort of an already-small, already-filtered result set - no new
/// backend endpoint needed for that part). Signed out, or no
/// `expectedWage` set, results stay in the backend's own (recency) order.
///
/// Resolves to an empty list (never an error) when location isn't
/// available (permission denied, etc.) - "near you" simply has nothing
/// to show then, which `NearbyJobsSection` renders as "nothing to show
/// here," not a broken page.
final nearbyJobsProvider = FutureProvider<List<Job>>((ref) async {
  final location = ref.watch(deviceLocationControllerProvider).value;
  if (location == null) return [];

  final city = location.split(',').first.trim();
  if (city.isEmpty) return [];

  final jobs = await ref.read(jobRepositoryProvider).listJobs(location: city, limit: 10);

  final workerStatus = ref.watch(workerProfileStatusProvider).value;
  final expectedWage = workerStatus is WorkerProfileFound ? workerStatus.worker.expectedWage : null;
  final expected = expectedWage != null ? double.tryParse(expectedWage) : null;
  if (expected == null) return jobs;

  final sorted = [...jobs];
  sorted.sort((a, b) {
    final diffA = ((double.tryParse(a.budget) ?? 0) - expected).abs();
    final diffB = ((double.tryParse(b.budget) ?? 0) - expected).abs();
    return diffA.compareTo(diffB);
  });
  return sorted;
});
