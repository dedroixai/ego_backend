import '../../core/network/api_client.dart';

/// `POST /api/v1/device-tokens` - see
/// backend/app/api/v1/endpoints/device_tokens.py. Requires auth; ownership
/// (`user_id`) is always derived server-side from the token, never sent
/// by the client (Step 4) - this method correctly has no `userId`
/// parameter at all.
class DeviceTokenApiService {
  DeviceTokenApiService(this._client);

  final ApiClient _client;

  /// Registering IS the refresh mechanism (Step 5) - the backend upserts
  /// by `token` value, so calling this again (e.g. from
  /// `FirebaseMessaging.onTokenRefresh`) with a new token value simply
  /// registers it as a new/updated row; no separate "refresh" endpoint
  /// exists or is needed.
  Future<Map<String, dynamic>> registerToken({required String token, required String platform}) async {
    final data = await _client.post('/api/v1/device-tokens', body: {'token': token, 'platform': platform});
    return data as Map<String, dynamic>;
  }
}
