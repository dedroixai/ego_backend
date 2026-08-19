import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants/app_spacing.dart';
import '../../core/errors/app_exception.dart';
import '../../core/theme/app_colors.dart';
import '../../models/job.dart';
import '../../models/job_category.dart';
import '../../widgets/feedback/empty_state.dart';
import '../../widgets/feedback/error_state.dart';
import '../../widgets/feedback/loading_indicator.dart';
import '../applications/apply_button.dart';
import '../business/job_categories_provider.dart';
import 'job_details_controller.dart';
import 'job_location_map.dart';

/// `GET /api/v1/jobs/{job_id}` (Task 17 Steps 2-4) - public, no sign-in
/// required. Reached from `JobCard.onTap` (dashboard preview or the full
/// `/jobs` list, both from Task 16) via `context.go(RoutePaths.jobDetailPath(jobId))`.
///
///     JobCard -> /jobs/:jobId route -> JobDetailsScreen -> jobDetailsProvider(jobId)
///     -> JobRepository.getJob() -> ApiClient -> FastAPI
///
/// Shows every field `JobResponse` actually returns and that's useful to
/// a worker deciding whether to apply: title, description, category
/// (resolved via `jobCategoriesProvider`, the same lookup Create Job's
/// picker already uses), location (both as text and as an embedded map -
/// see `JobLocationMap`'s doc comment for why that's a geocoded
/// approximation, not a stored coordinate), budget, duration (if
/// present), status, posted date, and photo (if the poster added one -
/// `Job.imageUrl`). Deliberately does NOT show `hiring_party_id` (an
/// opaque UUID - Step 3: "Do NOT display internal IDs or private business
/// information"; there is no business-name/public-business-info field on
/// `JobResponse` at all to show instead).
class JobDetailsScreen extends ConsumerWidget {
  const JobDetailsScreen({super.key, required this.jobId});

  final String jobId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final jobState = ref.watch(jobDetailsProvider(jobId));

    return Scaffold(
      appBar: AppBar(title: const Text('Job details')),
      body: SafeArea(
        child: jobState.when(
          loading: () => const LoadingIndicator(message: 'Loading job...'),
          error: (error, _) => _buildError(context, ref, error),
          data: (job) => _JobDetailsContent(job: job),
        ),
      ),
    );
  }

  Widget _buildError(BuildContext context, WidgetRef ref, Object error) {
    // A 404 gets its own distinct "Job not found" state (Step 4) - never
    // rendered as a generic error with a misleading "Try again" (retrying
    // a 404 would just 404 again).
    if (error is NotFoundException) {
      return const EmptyState(icon: Icons.search_off_outlined, message: 'This job could not be found.');
    }
    return ErrorState(
      message: error is AppException ? error.message : 'Something went wrong. Please try again.',
      onRetry: () => ref.invalidate(jobDetailsProvider(jobId)),
    );
  }
}

class _JobDetailsContent extends ConsumerWidget {
  const _JobDetailsContent({required this.job});

  final Job job;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final textTheme = Theme.of(context).textTheme;
    final categoriesAsync = ref.watch(jobCategoriesProvider);
    final categoryName = categoriesAsync.value
        ?.cast<JobCategory?>()
        .firstWhere((category) => category?.categoryId == job.categoryId, orElse: () => null)
        ?.name;

    return Column(
      children: [
        Expanded(
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _JobPhoto(imageUrl: job.imageUrl),
                Padding(
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(child: Text(job.title, style: textTheme.headlineMedium)),
                          const SizedBox(width: AppSpacing.sm),
                          _StatusChip(status: job.status),
                        ],
                      ),
                      if (categoryName != null) ...[
                        const SizedBox(height: AppSpacing.sm),
                        _CategoryChip(name: categoryName),
                      ],
                      const SizedBox(height: AppSpacing.lg),
                      _InfoTiles(job: job),
                      const SizedBox(height: AppSpacing.lg),
                      Text('Location', style: textTheme.titleMedium),
                      const SizedBox(height: AppSpacing.sm),
                      Row(
                        children: [
                          const Icon(Icons.location_on_outlined, size: 18, color: AppColors.textSecondary),
                          const SizedBox(width: AppSpacing.xs),
                          Expanded(child: Text(job.location, style: textTheme.bodyMedium)),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      JobLocationMap(location: job.location),
                      if (job.description != null) ...[
                        const SizedBox(height: AppSpacing.lg),
                        Text('Description', style: textTheme.titleMedium),
                        const SizedBox(height: AppSpacing.sm),
                        Text(job.description!, style: textTheme.bodyMedium),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: ApplyButton(job: job),
          ),
        ),
      ],
    );
  }
}

/// The job's photo (`Job.imageUrl`, optional - added on explicit product
/// request for the details redesign; see `app/models/job.py`'s doc
/// comment). A neutral placeholder (not a broken-image icon, not an
/// invented stock photo) when the poster didn't add one - most existing
/// jobs, created before this field existed, will hit this path.
class _JobPhoto extends StatelessWidget {
  const _JobPhoto({required this.imageUrl});

  final String? imageUrl;

  @override
  Widget build(BuildContext context) {
    if (imageUrl == null) {
      return Container(
        height: 180,
        width: double.infinity,
        color: AppColors.surface,
        alignment: Alignment.center,
        child: const Icon(Icons.work_outline, size: 48, color: AppColors.textSecondary),
      );
    }

    return SizedBox(
      height: 220,
      width: double.infinity,
      child: CachedNetworkImage(
        imageUrl: imageUrl!,
        fit: BoxFit.cover,
        placeholder: (context, url) => const Center(child: CircularProgressIndicator()),
        errorWidget: (context, url, error) => Container(
          color: AppColors.surface,
          alignment: Alignment.center,
          child: const Icon(Icons.broken_image_outlined, size: 40, color: AppColors.textSecondary),
        ),
      ),
    );
  }
}

/// Small info tiles (location, budget, duration if present, posted date)
/// - same bold-value/label-below shape `WorkerCard`'s stat tiles already
/// established, reused here for visual consistency across both "detail
/// card" screens this app has.
class _InfoTiles extends StatelessWidget {
  const _InfoTiles({required this.job});

  final Job job;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.sm,
      children: [
        // See lib/widgets/cards/job_card.dart's identical note - the
        // Rupee symbol is a cosmetic display choice only, not a
        // confirmed product decision or a schema field.
        _InfoTile(icon: Icons.payments_outlined, value: '₹${job.budget}', label: 'BUDGET'),
        if (job.duration != null) _InfoTile(icon: Icons.timelapse_outlined, value: job.duration!, label: 'DURATION'),
        _InfoTile(icon: Icons.schedule_outlined, value: _formattedDate(job.createdAt), label: 'POSTED'),
      ],
    );
  }

  static String _formattedDate(DateTime date) {
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    return '${months[date.month - 1]} ${date.day}';
  }
}

class _InfoTile extends StatelessWidget {
  const _InfoTile({required this.icon, required this.value, required this.label});

  final IconData icon;
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Container(
      width: 104,
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
      decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(14)),
      child: Column(
        children: [
          Icon(icon, size: 18, color: AppColors.accent),
          const SizedBox(height: 4),
          Text(
            value,
            style: textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: textTheme.labelSmall?.copyWith(color: AppColors.textSecondary, letterSpacing: 0.3),
          ),
        ],
      ),
    );
  }
}

class _CategoryChip extends StatelessWidget {
  const _CategoryChip({required this.name});

  final String name;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(color: AppColors.orange.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(999)),
      child: Text(
        name,
        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.orange),
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.status});

  final String status;

  @override
  Widget build(BuildContext context) {
    final isOpen = status == JobStatus.open;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: isOpen ? AppColors.success.withValues(alpha: 0.12) : AppColors.textSecondary.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        status,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: isOpen ? AppColors.success : AppColors.textSecondary,
        ),
      ),
    );
  }
}
