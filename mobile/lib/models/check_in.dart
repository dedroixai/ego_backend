import 'package:equatable/equatable.dart';

/// Backend-adopted status vocabulary for `CheckIn.status`
/// (backend/app/services/check_in_service.py).
abstract final class CheckInStatus {
  static const pending = 'pending';
  static const verified = 'verified';
  static const expired = 'expired';
  static const locked = 'locked';
}

/// Mirrors `CheckInResponse`/`CheckInGenerateResponse`
/// (backend/app/schemas/check_in.py) - [pinCode] is only ever populated
/// when the viewer is the hiring party (see
/// `CheckInService.get_for_viewer`'s docstring); a worker viewer gets a
/// response with no `pin_code` field at all, so this is nullable here too.
class CheckIn extends Equatable {
  const CheckIn({
    required this.checkInId,
    required this.matchId,
    required this.generatedAt,
    required this.expiresAt,
    required this.attempts,
    required this.status,
    this.verifiedAt,
    this.pinCode,
  });

  factory CheckIn.fromJson(Map<String, dynamic> json) {
    return CheckIn(
      checkInId: json['check_in_id'] as String,
      matchId: json['match_id'] as String,
      generatedAt: DateTime.parse(json['generated_at'] as String),
      expiresAt: DateTime.parse(json['expires_at'] as String),
      attempts: json['attempts'] as int,
      status: json['status'] as String,
      verifiedAt: json['verified_at'] == null ? null : DateTime.parse(json['verified_at'] as String),
      pinCode: json['pin_code'] as String?,
    );
  }

  final String checkInId;
  final String matchId;
  final DateTime generatedAt;
  final DateTime expiresAt;
  final int attempts;
  final String status;
  final DateTime? verifiedAt;
  final String? pinCode;

  bool get isExpired => status == CheckInStatus.expired || DateTime.now().isAfter(expiresAt);

  @override
  List<Object?> get props => [checkInId, matchId, generatedAt, expiresAt, attempts, status, verifiedAt, pinCode];
}
