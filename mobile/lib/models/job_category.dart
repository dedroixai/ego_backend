import 'package:equatable/equatable.dart';

/// Mirrors `JobCategoryResponse` (backend/app/schemas/job_category.py) -
/// just an id/name pair. Added for Task 18's Create Job form (Step 5),
/// which needs a real `category_id` to submit and had no way to look one
/// up before `GET /api/v1/job-categories` was added (see
/// backend/app/api/v1/endpoints/job_categories.py's module docstring).
class JobCategory extends Equatable {
  const JobCategory({required this.categoryId, required this.name});

  factory JobCategory.fromJson(Map<String, dynamic> json) {
    return JobCategory(categoryId: json['category_id'] as String, name: json['name'] as String);
  }

  final String categoryId;
  final String name;

  @override
  List<Object?> get props => [categoryId, name];
}
