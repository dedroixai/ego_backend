import '../models/business.dart';
import '../services/api/business_api_service.dart';

class BusinessRepository {
  BusinessRepository(this._businessApiService);

  final BusinessApiService _businessApiService;

  Future<Business> getMyProfile() async {
    final json = await _businessApiService.getMyProfile();
    return Business.fromJson(json);
  }

  Future<Business> createMyProfile({
    required String accountType,
    String? businessName,
    String? address,
    String? profileImageUrl,
  }) async {
    final json = await _businessApiService.createMyProfile(
      accountType: accountType,
      businessName: businessName,
      address: address,
      profileImageUrl: profileImageUrl,
    );
    return Business.fromJson(json);
  }

  Future<Business> updateMyProfile({
    String? accountType,
    String? businessName,
    String? address,
    String? profileImageUrl,
  }) async {
    final json = await _businessApiService.updateMyProfile(
      accountType: accountType,
      businessName: businessName,
      address: address,
      profileImageUrl: profileImageUrl,
    );
    return Business.fromJson(json);
  }
}
