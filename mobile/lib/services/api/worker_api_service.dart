import '../../core/network/api_client.dart';

/// `GET/POST/PATCH /api/v1/workers/me` - see backend/app/api/v1/endpoints/workers.py.
/// All three require auth; ownership (`user_id`) is always derived
/// server-side from the token, never sent by the client - these methods
/// correctly have no `userId`/`workerId` parameter at all.
class WorkerApiService {
  WorkerApiService(this._client);

  final ApiClient _client;

  Future<Map<String, dynamic>> getMyProfile() async {
    final data = await _client.get('/api/v1/workers/me');
    return data as Map<String, dynamic>;
  }

  /// `GET /api/v1/workers` - public, no auth required. Powers the
  /// business dashboard's "nearby workers" browsing/search - a real
  /// backend listing (location/search filters), not a client-side
  /// filter of an already-loaded page.
  Future<List<dynamic>> listWorkers({String? location, String? search, int limit = 20, int offset = 0}) async {
    final data = await _client.get(
      '/api/v1/workers',
      queryParameters: {'location': ?location, 'search': ?search, 'limit': limit, 'offset': offset},
    );
    return data as List<dynamic>;
  }

  /// `POST /api/v1/workers/me` - `name`, `skills`, `service_locations` are
  /// required by `WorkerCreate` (backend/app/schemas/worker.py); the rest
  /// are optional.
  Future<Map<String, dynamic>> createMyProfile({
    required String name,
    required List<String> skills,
    required List<String> serviceLocations,
    int? experience,
    String? expectedWage,
    String? availability,
    String? bankDetails,
    String? profileImageUrl,
  }) async {
    final body = <String, dynamic>{
      'name': name,
      'skills': skills,
      'service_locations': serviceLocations,
      'experience': ?experience,
      'expected_wage': ?expectedWage,
      'availability': ?availability,
      'bank_details': ?bankDetails,
      'profile_image_url': ?profileImageUrl,
    };
    final data = await _client.post('/api/v1/workers/me', body: body);
    return data as Map<String, dynamic>;
  }

  /// `profileImageUrl` (Task 20) - the download URL a successful
  /// `StorageService.uploadProfileImage()` returned; never a raw file or
  /// path. This method itself has no idea what Firebase Storage even is -
  /// it just PATCHes a string field like any other, exactly per Step 10
  /// ("Use the existing profile API... do not create a separate
  /// unnecessary endpoint").
  Future<Map<String, dynamic>> updateMyProfile({
    String? name,
    List<String>? skills,
    List<String>? serviceLocations,
    int? experience,
    String? expectedWage,
    String? availability,
    String? bankDetails,
    String? profileImageUrl,
  }) async {
    final body = <String, dynamic>{
      'name': ?name,
      'skills': ?skills,
      'service_locations': ?serviceLocations,
      'experience': ?experience,
      'expected_wage': ?expectedWage,
      'availability': ?availability,
      'bank_details': ?bankDetails,
      'profile_image_url': ?profileImageUrl,
    };
    final data = await _client.patch('/api/v1/workers/me', body: body);
    return data as Map<String, dynamic>;
  }
}
