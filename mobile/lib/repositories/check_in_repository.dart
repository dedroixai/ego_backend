import '../models/check_in.dart';
import '../services/api/check_in_api_service.dart';

class CheckInRepository {
  CheckInRepository(this._checkInApiService);

  final CheckInApiService _checkInApiService;

  Future<CheckIn> regeneratePin(String applicationId) async {
    final json = await _checkInApiService.regeneratePin(applicationId);
    return CheckIn.fromJson(json);
  }

  Future<CheckIn> verifyPin(String applicationId, {required String pinCode}) async {
    final json = await _checkInApiService.verifyPin(applicationId, pinCode: pinCode);
    return CheckIn.fromJson(json);
  }

  Future<CheckIn> getForApplication(String applicationId) async {
    final json = await _checkInApiService.getForApplication(applicationId);
    return CheckIn.fromJson(json);
  }
}
