import 'package:equatable/equatable.dart';

/// Backend-adopted status vocabulary for `Job.status`
/// (backend/app/services/job_service.py, docs/job-lifecycle.md) -
/// deliberately NOT a Dart `enum`. The backend itself flags this
/// vocabulary as provisional/not diagram-confirmed and could extend it
/// after product sign-off; a real `enum` would force every `switch` in
/// this app to be revisited (or crash) the moment that happens. Plain
/// `String` constants give typo-safety in Dart code without that
/// exhaustiveness trap - the source of truth for "what's valid" stays on
/// the backend, exactly where docs/job-lifecycle.md says it belongs.
abstract final class JobStatus {
  static const draft = 'draft';
  static const open = 'open';
  static const closed = 'closed';
}

/// Mirrors `JobResponse`/`JobListResponse` (backend/app/schemas/job.py).
/// The two backend schemas differ only in whether `description` is
/// present - `JobListResponse` (used by `GET /jobs`) omits it to keep
/// list payloads light; `JobResponse` (used by `GET /jobs/{id}`) includes
/// it. Modeled here as one class with a nullable `description`: `null`
/// means "this response didn't include it" (a list-view fetch), not "this
/// job has no description" - description is `NOT NULL` on the backend
/// (see docs/mvp-backend-audit.md section 3's NOT NULL audit). Fetch the
/// job's detail endpoint if you need the description and only have a
/// list-view `Job`.
class Job extends Equatable {
  const Job({
    required this.jobId,
    required this.hiringPartyId,
    required this.categoryId,
    required this.title,
    required this.budget,
    required this.status,
    required this.location,
    required this.createdAt,
    this.description,
    this.duration,
    this.imageUrl,
    this.defaultImageUrl,
  });

  factory Job.fromJson(Map<String, dynamic> json) {
    return Job(
      jobId: json['job_id'] as String,
      hiringPartyId: json['hiring_party_id'] as String,
      categoryId: json['category_id'] as String,
      title: json['title'] as String,
      budget: json['budget'] as String,
      status: json['status'] as String,
      location: json['location'] as String,
      createdAt: DateTime.parse(json['created_at'] as String),
      description: json['description'] as String?,
      duration: json['duration'] as String?,
      imageUrl: json['image_url'] as String?,
      defaultImageUrl: json['default_image_url'] as String?,
    );
  }

  final String jobId;
  final String hiringPartyId;
  final String categoryId;
  final String title;
  final String budget;
  final String status;
  final String location;
  final DateTime createdAt;
  final String? description;
  final String? duration;
  final String? imageUrl;

  /// Server-generated placeholder shown when [imageUrl] is null (a path
  /// relative to the API base URL - see `jobDisplayImageUrl`). Read-only;
  /// never sent back on create/update.
  final String? defaultImageUrl;

  bool get isOpen => status == JobStatus.open;

  Map<String, dynamic> toJson() {
    return {
      'job_id': jobId,
      'hiring_party_id': hiringPartyId,
      'category_id': categoryId,
      'title': title,
      'budget': budget,
      'status': status,
      'location': location,
      'created_at': createdAt.toIso8601String(),
      'description': description,
      'duration': duration,
      'image_url': imageUrl,
    };
  }

  @override
  List<Object?> get props => [
    jobId,
    hiringPartyId,
    categoryId,
    title,
    budget,
    status,
    location,
    createdAt,
    description,
    duration,
    imageUrl,
    defaultImageUrl,
  ];
}
