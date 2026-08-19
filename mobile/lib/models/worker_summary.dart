import 'package:equatable/equatable.dart';

/// Mirrors `WorkerSummary` (backend/app/schemas/worker.py) - a lighter,
/// non-sensitive shape of `Worker` (no `bank_details`, no `expected_wage`,
/// no `experience`). Added for Task 19: a Business reviewing an applicant
/// needs to see who they are - see `ApplicantApplication` for where this
/// comes from (`JobMatchWithWorkerResponse`'s embedded `worker` field).
class WorkerSummary extends Equatable {
  const WorkerSummary({
    required this.userId,
    required this.name,
    required this.skills,
    required this.verifiedBadge,
    this.rating,
    this.availability,
  });

  factory WorkerSummary.fromJson(Map<String, dynamic> json) {
    return WorkerSummary(
      userId: json['user_id'] as String,
      name: json['name'] as String,
      skills: (json['skills'] as List<dynamic>).map((s) => s as String).toList(),
      verifiedBadge: json['verified_badge'] as bool,
      rating: json['rating'] as String?,
      availability: json['availability'] as String?,
    );
  }

  final String userId;
  final String name;
  final List<String> skills;
  final bool verifiedBadge;
  final String? rating;
  final String? availability;

  @override
  List<Object?> get props => [userId, name, skills, verifiedBadge, rating, availability];
}
