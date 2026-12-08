import '../../core/network/api_client.dart';

/// Every check-in-related route - see backend/app/api/v1/endpoints/check_ins.py.
class CheckInApiService {
  CheckInApiService(this._client);

  final ApiClient _client;

  /// `POST /api/v1/applications/{id}/check-in/regenerate` - Business-only,
  /// job-owner-only. Returns the PIN in the response.
  Future<Map<String, dynamic>> regeneratePin(String applicationId) async {
    final data = await _client.post('/api/v1/applications/$applicationId/check-in/regenerate');
    return data as Map<String, dynamic>;
  }

  /// `POST /api/v1/applications/{id}/check-in/verify` - Worker-only, the
  /// assigned worker only.
  Future<Map<String, dynamic>> verifyPin(String applicationId, {required String pinCode}) async {
    final data = await _client.post(
      '/api/v1/applications/$applicationId/check-in/verify',
      body: {'pin_code': pinCode},
    );
    return data as Map<String, dynamic>;
  }

  /// `GET /api/v1/applications/{id}/check-in` - either party; the PIN is
  /// only present in the response when the caller is the hiring party.
  Future<Map<String, dynamic>> getForApplication(String applicationId) async {
    final data = await _client.get('/api/v1/applications/$applicationId/check-in');
    return data as Map<String, dynamic>;
  }
}
