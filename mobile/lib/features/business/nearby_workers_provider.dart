import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import '../../models/worker.dart';
import '../dashboard/device_location_controller.dart';

/// "Nearby workers" (Task: show nearby worker profiles in business
/// dashboard, searchable via the business dashboard's search bar) - a
/// real backend query (`WorkerRepository.listWorkers`, `GET
/// /api/v1/workers?location=...&search=...`), not a client-side filter.
///
/// Location match: the device's detected city, same principle as
/// `nearbyJobsProvider`'s identical doc comment - a plain-text substring
/// match against `service_locations`, not a coordinate radius query.
/// `search` narrows further (name/skills), same shape as
/// `JobListController.search` on the Worker side. Ordering (best-rated
/// first) comes from the backend
/// (`WorkerRepository.list_public`'s own `ORDER BY rating DESC`).
///
/// Resolves to an empty list (never an error) when location isn't
/// available - same graceful-degradation principle as every other
/// location-dependent provider in this app.
class NearbyWorkersController extends AsyncNotifier<List<Worker>> {
  String? _search;

  @override
  FutureOr<List<Worker>> build() => _fetch();

  Future<void> search(String query) async {
    _search = query.trim().isEmpty ? null : query.trim();
    state = const AsyncLoading();
    state = await AsyncValue.guard(_fetch);
  }

  Future<List<Worker>> _fetch() async {
    final location = ref.watch(deviceLocationControllerProvider).value;
    if (location == null) return [];

    final city = location.split(',').first.trim();
    if (city.isEmpty) return [];

    return ref.read(workerRepositoryProvider).listWorkers(location: city, search: _search, limit: 10);
  }
}

final nearbyWorkersProvider = AsyncNotifierProvider<NearbyWorkersController, List<Worker>>(
  NearbyWorkersController.new,
);
