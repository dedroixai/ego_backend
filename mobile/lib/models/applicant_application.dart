import 'package:equatable/equatable.dart';

import 'application.dart';
import 'worker_summary.dart';

/// Mirrors `JobMatchWithWorkerResponse` (backend/app/schemas/job_match.py) -
/// the same fields as [Application] plus the applicant's [WorkerSummary],
/// returned by the two endpoints a Business (or, for the second one, a
/// Worker viewing their own application) uses to see who they're dealing
/// with: `GET /jobs/{job_id}/applications` and
/// `GET /applications/{id}` (Task 19). Composition, not inheritance
/// ([Application] is reused as-is, not subclassed) - `Application.fromJson`
/// already parses every field this needs from the same JSON object.
class ApplicantApplication extends Equatable {
  const ApplicantApplication({required this.application, required this.worker});

  factory ApplicantApplication.fromJson(Map<String, dynamic> json) {
    return ApplicantApplication(
      application: Application.fromJson(json),
      worker: WorkerSummary.fromJson(json['worker'] as Map<String, dynamic>),
    );
  }

  final Application application;
  final WorkerSummary worker;

  @override
  List<Object?> get props => [application, worker];
}
