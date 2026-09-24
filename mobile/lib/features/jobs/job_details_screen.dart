import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/errors/app_exception.dart';
import '../../core/providers.dart';
import '../../core/theme/app_colors.dart';
import '../../models/application.dart';
import '../../models/job.dart';
import '../../routing/route_paths.dart';
import '../../widgets/cards/business_job_card.dart';
import '../../widgets/cards/job_card.dart';
import '../../widgets/feedback/empty_state.dart';
import '../../widgets/feedback/error_state.dart';
import '../../widgets/feedback/loading_indicator.dart';
import '../../widgets/inaivu/inaivu_kit.dart';
import '../applications/apply_button.dart';
import '../applications/my_applications_controller.dart';
import 'job_details_controller.dart';
import 'job_location_map.dart';

/// Screen 11 - job detail. Public (`/jobs/:jobId` needs no sign-in); the
/// Apply button handles the sign-in / worker-profile gates itself.
class JobDetailsScreen extends ConsumerWidget {
  const JobDetailsScreen({super.key, required this.jobId});

  final String jobId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final jobState = ref.watch(jobDetailsProvider(jobId));

    return Scaffold(
      body: jobState.when(
        loading: () => const SafeArea(child: LoadingIndicator(message: 'Loading job...')),
        error: (error, _) => SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: BackCircleButton(fallback: () => context.go(RoutePaths.dashboard)),
              ),
              Expanded(child: _buildError(ref, error)),
            ],
          ),
        ),
        data: (job) => _JobDetailsContent(job: job),
      ),
    );
  }

  Widget _buildError(WidgetRef ref, Object error) {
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
    final categoryName = categoryNameFor(ref, job.categoryId);
    final isSignedIn = ref.watch(authStateProvider).isAuthenticated;
    final applications = isSignedIn ? ref.watch(myApplicationsProvider).value : null;
    final hired = applications?.any((a) => a.jobId == job.jobId && a.status == ApplicationStatus.accepted) ?? false;

    return Column(
      children: [
        Expanded(
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _Hero(imageUrl: jobDisplayImageUrl(ref, job), icon: iconForTrade(categoryName ?? job.title)),
                Padding(
                  padding: const EdgeInsets.fromLTRB(22, 20, 22, 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          if (categoryName != null) StatusPill(label: categoryName, tone: PillTone.accent),
                          StatusPill(label: jobStatusLabel(job.status)),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Text(job.title, style: Theme.of(context).textTheme.headlineLarge),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          const Icon(Icons.location_on_outlined, size: 17, color: AppColors.accent),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              job.location,
                              style: const TextStyle(fontSize: 14.5, color: AppColors.textSecondary),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 20),
                      _FactsCard(job: job),
                      if (job.description != null) ...[
                        const SizedBox(height: 26),
                        const Text('About the job', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                        const SizedBox(height: 10),
                        Text(
                          job.description!,
                          style: const TextStyle(fontSize: 15, height: 1.5, color: AppColors.textPrimary),
                        ),
                      ],
                      const SizedBox(height: 26),
                      const Text('Location', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                      const SizedBox(height: 12),
                      JobLocationMap(location: job.location),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const Divider(height: 1),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 14),
            child: Row(
              children: [
                if (hired) ...[
                  CircleIconButton(
                    icon: Icons.chat_bubble_outline_rounded,
                    tooltip: 'Message employer',
                    size: 58,
                    background: AppColors.background,
                    onTap: () => context.push(RoutePaths.chatPath(job.hiringPartyId, jobId: job.jobId)),
                  ),
                  const SizedBox(width: 12),
                ],
                Expanded(child: ApplyButton(job: job)),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _Hero extends StatelessWidget {
  const _Hero({required this.imageUrl, required this.icon});

  final String? imageUrl;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final topInset = MediaQuery.paddingOf(context).top;
    return ClipRRect(
      borderRadius: const BorderRadius.vertical(bottom: Radius.circular(34)),
      child: Container(
        height: 270 + topInset,
        width: double.infinity,
        color: const Color(0xFF4A4847),
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (imageUrl != null)
              CachedNetworkImage(
                imageUrl: imageUrl!,
                fit: BoxFit.cover,
                errorWidget: (context, url, error) => Icon(icon, size: 56, color: Colors.white24),
              )
            else
              Icon(icon, size: 64, color: Colors.white.withValues(alpha: 0.18)),
            Positioned(
              top: topInset + 14,
              left: 18,
              child: BackCircleButton(background: Colors.white, fallback: () => context.go(RoutePaths.dashboard)),
            ),
          ],
        ),
      ),
    );
  }
}

class _FactsCard extends StatelessWidget {
  const _FactsCard({required this.job});

  final Job job;

  static String _date(DateTime date) {
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    return '${months[date.month - 1]} ${date.day}';
  }

  @override
  Widget build(BuildContext context) {
    final facts = [
      ('Pay', formatRupees(job.budget), 'budget'),
      if (job.duration != null) ('Duration', job.duration!, ''),
      ('Posted', _date(job.createdAt), relativeTime(job.createdAt)),
    ];
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppColors.border),
      ),
      child: IntrinsicHeight(
        child: Row(
          children: [
            for (var i = 0; i < facts.length; i++) ...[
              if (i > 0) const VerticalDivider(width: 1, color: AppColors.border),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 14, 10, 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        facts[i].$1,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        facts[i].$2,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                      ),
                      if (facts[i].$3.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(facts[i].$3, style: const TextStyle(fontSize: 11.5, color: AppColors.textSecondary)),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
