import '../models/completion_verification.dart';
import '../services/api/completion_verification_api_service.dart';

class CompletionVerificationRepository {
  CompletionVerificationRepository(this._completionVerificationApiService);

  final CompletionVerificationApiService _completionVerificationApiService;

  Future<CompletionVerification> getForApplication(String applicationId) async {
    final json = await _completionVerificationApiService.getForApplication(applicationId);
    return CompletionVerification.fromJson(json);
  }

  Future<CompletionVerification> confirm(String applicationId) async {
    final json = await _completionVerificationApiService.confirm(applicationId);
    return CompletionVerification.fromJson(json);
  }
}
