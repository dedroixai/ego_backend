import '../../core/network/api_client.dart';

/// Every completion-related route - see
/// backend/app/api/v1/endpoints/completion_verifications.py.
class CompletionVerificationApiService {
  CompletionVerificationApiService(this._client);

  final ApiClient _client;

  /// `GET /api/v1/applications/{id}/completion` - either party to the hire.
  Future<Map<String, dynamic>> getForApplication(String applicationId) async {
    final data = await _client.get('/api/v1/applications/$applicationId/completion');
    return data as Map<String, dynamic>;
  }

  /// `POST /api/v1/applications/{id}/completion/confirm` - no body; which
  /// side confirms is derived server-side from the authenticated caller.
  Future<Map<String, dynamic>> confirm(String applicationId) async {
    final data = await _client.post('/api/v1/applications/$applicationId/completion/confirm');
    return data as Map<String, dynamic>;
  }
}
