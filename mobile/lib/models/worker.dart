import 'package:equatable/equatable.dart';

/// Mirrors `WorkerResponse` (backend/app/schemas/worker.py) exactly.
///
/// Deliberately does NOT include `bank_details` - the backend accepts it
/// on write (`WorkerCreate`/`WorkerUpdate`) but its `response_model`
/// (`WorkerResponse`) never returns it (see docs/mvp-backend-audit.md
/// section 1's "sensitive data exposure" finding: bank details are
/// write-only server-side). Mirroring that here means this model simply
/// cannot represent bank details in memory after a fetch - the safest
/// possible client-side guarantee against ever accidentally displaying or
/// logging it.
///
/// Money/rating fields (`expectedWage`, `rating`) are kept as the raw
/// `String` the backend sends (Pydantic serializes `Decimal` as a JSON
/// string, e.g. `"0.00"`, to avoid float precision loss - confirmed
/// against a live response during the Task 13 backend audit) rather than
/// parsed to `double` here - exact precision belongs to whichever future
/// screen actually formats it for display, not baked into the model.
class Worker extends Equatable {
  const Worker({
    required this.userId,
    required this.name,
    required this.skills,
    required this.serviceLocations,
    required this.verifiedBadge,
    this.experience,
    this.expectedWage,
    this.availability,
    this.rating,
    this.profileImageUrl,
  });

  factory Worker.fromJson(Map<String, dynamic> json) {
    return Worker(
      userId: json['user_id'] as String,
      name: json['name'] as String,
      skills: (json['skills'] as List).cast<String>(),
      serviceLocations: (json['service_locations'] as List).cast<String>(),
      verifiedBadge: json['verified_badge'] as bool,
      experience: json['experience'] as int?,
      expectedWage: json['expected_wage'] as String?,
      availability: json['availability'] as String?,
      rating: json['rating'] as String?,
      profileImageUrl: json['profile_image_url'] as String?,
    );
  }

  final String userId;
  final String name;
  final List<String> skills;
  final List<String> serviceLocations;
  final bool verifiedBadge;
  final int? experience;
  final String? expectedWage;
  final String? availability;
  final String? rating;
  final String? profileImageUrl;

  Map<String, dynamic> toJson() {
    return {
      'user_id': userId,
      'name': name,
      'skills': skills,
      'service_locations': serviceLocations,
      'verified_badge': verifiedBadge,
      'experience': experience,
      'expected_wage': expectedWage,
      'availability': availability,
      'rating': rating,
      'profile_image_url': profileImageUrl,
    };
  }

  @override
  List<Object?> get props => [
    userId,
    name,
    skills,
    serviceLocations,
    verifiedBadge,
    experience,
    expectedWage,
    availability,
    rating,
    profileImageUrl,
  ];
}
