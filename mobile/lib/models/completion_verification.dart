import 'package:equatable/equatable.dart';

/// Mirrors `CompletionVerificationResponse`
/// (backend/app/schemas/completion_verification.py).
class CompletionVerification extends Equatable {
  const CompletionVerification({
    required this.verificationId,
    required this.matchId,
    required this.method,
    required this.workerConfirmed,
    required this.hiringPartyConfirmed,
  });

  factory CompletionVerification.fromJson(Map<String, dynamic> json) {
    return CompletionVerification(
      verificationId: json['verification_id'] as String,
      matchId: json['match_id'] as String,
      method: json['method'] as String,
      workerConfirmed: json['worker_confirmed'] as bool,
      hiringPartyConfirmed: json['hiring_party_confirmed'] as bool,
    );
  }

  final String verificationId;
  final String matchId;
  final String method;
  final bool workerConfirmed;
  final bool hiringPartyConfirmed;

  bool get isComplete => workerConfirmed && hiringPartyConfirmed;

  @override
  List<Object?> get props => [verificationId, matchId, method, workerConfirmed, hiringPartyConfirmed];
}
