import '../../core/network/api_client.dart';

/// One method per backend route, nothing more - see
/// `docs/mvp-backend-audit.md`'s route table for the authoritative list.
/// Returns raw decoded JSON; `UserRepository` (lib/repositories/user_repository.dart)
/// is what turns this into a `User` model. Both endpoints here require
/// auth - `ApiClient`'s `AuthInterceptor` attaches the token
/// automatically, this class never touches headers itself.
class UserApiService {
  UserApiService(this._client);

  final ApiClient _client;

  /// `GET /api/v1/users/me`
  Future<Map<String, dynamic>> getCurrentUser() async {
    final data = await _client.get('/api/v1/users/me');
    return data as Map<String, dynamic>;
  }

  /// `PATCH /api/v1/users/me` - only `language`/`dob` are accepted
  /// server-side (backend/app/schemas/user.py's `UserUpdate`).
  Future<Map<String, dynamic>> updateCurrentUser({String? language, String? dob}) async {
    final body = <String, dynamic>{'language': ?language, 'dob': ?dob};
    final data = await _client.patch('/api/v1/users/me', body: body);
    return data as Map<String, dynamic>;
  }
}
