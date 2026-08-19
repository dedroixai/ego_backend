import '../services/api/device_token_api_service.dart';

class DeviceTokenRepository {
  DeviceTokenRepository(this._deviceTokenApiService);

  final DeviceTokenApiService _deviceTokenApiService;

  /// Registers (or, per the backend's upsert-by-token semantics,
  /// re-registers) this device's current FCM token for the signed-in
  /// user. No return value is needed by any caller today - the
  /// registration itself is the entire point.
  Future<void> registerToken({required String token, required String platform}) async {
    await _deviceTokenApiService.registerToken(token: token, platform: platform);
  }
}
