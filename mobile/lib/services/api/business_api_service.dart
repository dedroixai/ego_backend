import '../../core/network/api_client.dart';

/// `GET/POST/PATCH /api/v1/businesses/me` - see
/// backend/app/api/v1/endpoints/businesses.py. Same ownership-derived-
/// server-side shape as `WorkerApiService`.
class BusinessApiService {
  BusinessApiService(this._client);

  final ApiClient _client;

  Future<Map<String, dynamic>> getMyProfile() async {
    final data = await _client.get('/api/v1/businesses/me');
    return data as Map<String, dynamic>;
  }

  /// `POST /api/v1/businesses/me` - `account_type` is required by
  /// `HiringPartyCreate` (backend/app/schemas/business.py).
  Future<Map<String, dynamic>> createMyProfile({
    required String accountType,
    String? businessName,
    String? address,
    String? profileImageUrl,
  }) async {
    final body = <String, dynamic>{
      'account_type': accountType,
      'business_name': ?businessName,
      'address': ?address,
      'profile_image_url': ?profileImageUrl,
    };
    final data = await _client.post('/api/v1/businesses/me', body: body);
    return data as Map<String, dynamic>;
  }

  /// `profileImageUrl` (Task 20) - see `WorkerApiService.updateMyProfile`'s
  /// identical doc comment.
  Future<Map<String, dynamic>> updateMyProfile({
    String? accountType,
    String? businessName,
    String? address,
    String? profileImageUrl,
  }) async {
    final body = <String, dynamic>{
      'account_type': ?accountType,
      'business_name': ?businessName,
      'address': ?address,
      'profile_image_url': ?profileImageUrl,
    };
    final data = await _client.patch('/api/v1/businesses/me', body: body);
    return data as Map<String, dynamic>;
  }
}
