import 'package:equatable/equatable.dart';

/// Mirrors `UserResponse` (backend/app/schemas/user.py) exactly - the API
/// contract, not the `users` table. `kyc_status` is included because the
/// backend returns it; there is deliberately no `firebase_uid` field here
/// (the backend doesn't expose one, and it wouldn't make sense on the
/// client anyway - the client already has that identity via
/// `FirebaseAuthService`).
class User extends Equatable {
  const User({
    required this.userId,
    required this.phone,
    required this.language,
    required this.role,
    required this.kycStatus,
    required this.createdAt,
    this.dob,
  });

  factory User.fromJson(Map<String, dynamic> json) {
    return User(
      userId: json['user_id'] as String,
      phone: json['phone'] as String,
      language: json['language'] as String,
      role: json['role'] as String,
      kycStatus: json['kyc_status'] as String,
      createdAt: DateTime.parse(json['created_at'] as String),
      dob: json['dob'] == null ? null : DateTime.parse(json['dob'] as String),
    );
  }

  final String userId;
  final String phone;
  final String language;
  final String role;
  final String kycStatus;
  final DateTime createdAt;
  final DateTime? dob;

  Map<String, dynamic> toJson() {
    return {
      'user_id': userId,
      'phone': phone,
      'language': language,
      'role': role,
      'kyc_status': kycStatus,
      'created_at': createdAt.toIso8601String(),
      'dob': dob == null ? null : _dateOnly(dob!),
    };
  }

  @override
  List<Object?> get props => [userId, phone, language, role, kycStatus, createdAt, dob];
}

/// `UserUpdate` (backend) only allows `language`/`dob` - matches
/// `PATCH /api/v1/users/me`'s actual accepted fields, not every `User`
/// field (`phone`/`role` are intentionally not client-writable server-side
/// - see backend/app/schemas/user.py).
String _dateOnly(DateTime date) {
  return '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
}
