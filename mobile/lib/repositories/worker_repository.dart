import '../models/worker.dart';
import '../services/api/worker_api_service.dart';

class WorkerRepository {
  WorkerRepository(this._workerApiService);

  final WorkerApiService _workerApiService;

  Future<Worker> getMyProfile() async {
    final json = await _workerApiService.getMyProfile();
    return Worker.fromJson(json);
  }

  /// Public - no sign-in required. Backend's `WorkerListResponse` is a
  /// subset of `WorkerResponse`'s fields (never `bank_details`) - the
  /// same `Worker.fromJson` used everywhere else parses it fine, just
  /// leaving `experience`/`availability` null (absent from that shape).
  Future<List<Worker>> listWorkers({String? location, String? search, int limit = 20, int offset = 0}) async {
    final jsonList = await _workerApiService.listWorkers(
      location: location,
      search: search,
      limit: limit,
      offset: offset,
    );
    return jsonList.map((json) => Worker.fromJson(json as Map<String, dynamic>)).toList();
  }

  Future<Worker> createMyProfile({
    required String name,
    required List<String> skills,
    required List<String> serviceLocations,
    int? experience,
    String? expectedWage,
    String? availability,
    String? bankDetails,
    String? profileImageUrl,
  }) async {
    final json = await _workerApiService.createMyProfile(
      name: name,
      skills: skills,
      serviceLocations: serviceLocations,
      experience: experience,
      expectedWage: expectedWage,
      availability: availability,
      bankDetails: bankDetails,
      profileImageUrl: profileImageUrl,
    );
    return Worker.fromJson(json);
  }

  Future<Worker> updateMyProfile({
    String? name,
    List<String>? skills,
    List<String>? serviceLocations,
    int? experience,
    String? expectedWage,
    String? availability,
    String? bankDetails,
    String? profileImageUrl,
  }) async {
    final json = await _workerApiService.updateMyProfile(
      name: name,
      skills: skills,
      serviceLocations: serviceLocations,
      experience: experience,
      expectedWage: expectedWage,
      availability: availability,
      bankDetails: bankDetails,
      profileImageUrl: profileImageUrl,
    );
    return Worker.fromJson(json);
  }
}
