import 'package:equatable/equatable.dart';

/// Backend-adopted status vocabulary for `JobMatch.status`
/// (backend/app/services/job_match_service.py,
/// docs/application-api.md) - see `JobStatus`'s doc comment
/// (lib/models/job.dart) for why this is plain constants, not an `enum`.
abstract final class ApplicationStatus {
  static const pending = 'pending';
  static const accepted = 'accepted';
  static const rejected = 'rejected';
  static const withdrawn = 'withdrawn';

  // Post-hire lifecycle (system-only on the backend - reached via payment
  // capture/check-in/dual-confirmation, never a client-chosen value):
  static const paymentHeld = 'payment_held';
  static const inProgress = 'in_progress';
  static const completed = 'completed';
}

/// Mirrors `JobMatchResponse` (backend/app/schemas/job_match.py). Named
/// `Application` here (not `JobMatch`) to match the product-facing term
/// Task 12 established on the backend (docs/application-api.md's
/// "'Application' = JOB_MATCH" naming bridge) - the underlying backend
/// entity/table is still `job_matches`, exactly like `Business` here maps
/// to the backend's `HiringParty`.
class Application extends Equatable {
  const Application({
    required this.matchId,
    required this.jobId,
    required this.workerId,
    required this.status,
    this.matchScore,
  });

  factory Application.fromJson(Map<String, dynamic> json) {
    return Application(
      matchId: json['match_id'] as String,
      jobId: json['job_id'] as String,
      workerId: json['worker_id'] as String,
      status: json['status'] as String,
      matchScore: json['match_score'] as String?,
    );
  }

  final String matchId;
  final String jobId;
  final String workerId;
  final String status;
  final String? matchScore;

  Map<String, dynamic> toJson() {
    return {'match_id': matchId, 'job_id': jobId, 'worker_id': workerId, 'status': status, 'match_score': matchScore};
  }

  @override
  List<Object?> get props => [matchId, jobId, workerId, status, matchScore];
}
