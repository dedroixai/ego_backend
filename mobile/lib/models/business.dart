import 'package:equatable/equatable.dart';

/// `HiringParty.account_type`'s vocabulary - the backend accepts any
/// non-empty string up to 20 chars (no enum/CHECK constraint - see
/// backend/app/models/business.py), so these two values are a product
/// decision made here, not a backend-enforced set. Added on explicit
/// request ("include as a company hire people or for household") -
/// distinguishes a registered company/organization from an individual
/// hiring for personal/household work, shown once at profile creation
/// (see `business_profile_screen.dart`'s account-type picker).
abstract final class AccountType {
  static const company = 'company';
  static const individual = 'individual';

  static String label(String accountType) {
    return switch (accountType) {
      company => 'Company / Organization',
      individual => 'Individual / Household',
      _ => accountType, // any future/unrecognized value - show as-is, never blank
    };
  }
}

/// Mirrors `HiringPartyResponse` (backend/app/schemas/business.py) - the
/// backend's `HiringParty` model, exposed to the product/UI as "Business"
/// throughout (see backend docs/user-role-architecture.md's naming
/// bridge) - named `Business` here to match, not `HiringParty`.
class Business extends Equatable {
  const Business({
    required this.userId,
    required this.accountType,
    required this.verifiedBadge,
    this.businessName,
    this.address,
    this.rating,
    this.verificationLevel,
    this.profileImageUrl,
  });

  factory Business.fromJson(Map<String, dynamic> json) {
    return Business(
      userId: json['user_id'] as String,
      accountType: json['account_type'] as String,
      verifiedBadge: json['verified_badge'] as bool,
      businessName: json['business_name'] as String?,
      address: json['address'] as String?,
      rating: json['rating'] as String?,
      verificationLevel: json['verification_level'] as String?,
      profileImageUrl: json['profile_image_url'] as String?,
    );
  }

  final String userId;
  final String accountType;
  final bool verifiedBadge;
  final String? businessName;
  final String? address;
  final String? rating;
  final String? verificationLevel;
  final String? profileImageUrl;

  Map<String, dynamic> toJson() {
    return {
      'user_id': userId,
      'account_type': accountType,
      'verified_badge': verifiedBadge,
      'business_name': businessName,
      'address': address,
      'rating': rating,
      'verification_level': verificationLevel,
      'profile_image_url': profileImageUrl,
    };
  }

  @override
  List<Object?> get props => [
    userId,
    accountType,
    verifiedBadge,
    businessName,
    address,
    rating,
    verificationLevel,
    profileImageUrl,
  ];
}
