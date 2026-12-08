import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/errors/app_exception.dart';
import '../../core/theme/app_colors.dart';
import '../../models/application.dart';
import '../../models/job.dart';
import '../../routing/route_paths.dart';
import '../../widgets/cards/business_job_card.dart';
import '../../widgets/feedback/empty_state.dart';
import '../../widgets/feedback/error_state.dart';
import '../../widgets/feedback/loading_indicator.dart';
import '../../widgets/inaivu/inaivu_bottom_nav.dart';
import '../../widgets/inaivu/inaivu_kit.dart';
import 'applicants_controller.dart';
import 'my_jobs_controller.dart';

/// `/business/jobs` - the business nav's "Applicants" tab, and now the
/// ONE place a business's own jobs (and every count about them - active
/// jobs, new applicants, and each job's own applicant count) are shown.
/// The Home screen (`business_home.dart`) intentionally shows none of
/// this - it looks the same signed in as signed out.
class MyJobsScreen extends ConsumerWidget {
  const MyJobsScreen({super.key});

  /// Pending applications across the business's open/draft jobs (first
  /// ten), from the real per-job applications endpoint.
  int _pendingApplicants(WidgetRef ref, List<Job> jobs) {
    var total = 0;
    for (final job in jobs.where((job) => job.status != JobStatus.closed).take(10)) {
      final applicants = ref.watch(applicantsProvider(job.jobId)).value ?? const [];
      total += applicants.where((a) => a.application.status == ApplicationStatus.pending).length;
    }
    return total;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final jobsState = ref.watch(myJobsProvider);
    final jobList = jobsState.value ?? const <Job>[];
    final activeJobs = jobList.where((job) => job.isOpen).length;
    final newApplicants = _pendingApplicants(ref, jobList);

    return Scaffold(
      extendBody: true,
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          onRefresh: () => ref.read(myJobsProvider.notifier).refresh(),
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 120),
            children: [
              Row(
                children: [
                  const Expanded(child: AccentHeadline('My jobs')),
                  CircleIconButton(
                    icon: Icons.add_rounded,
                    tooltip: 'Create job',
                    background: AppColors.primary,
                    foreground: Colors.white,
                    onTap: () => context.push(RoutePaths.businessJobCreate),
                  ),
                ],
              ),
              // Only once there's at least one job - "0 active / 0 new"
              // above an already-explicit empty state below is noise.
              if (jobList.isNotEmpty) ...[
                const SizedBox(height: 20),
                Row(
                  children: [
                    Expanded(child: _StatTile(value: '$activeJobs', label: 'Active jobs')),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _StatTile(
                        value: '$newApplicants',
                        label: 'New applicants',
                        dark: true,
                        dot: newApplicants > 0,
                      ),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 20),
              ...jobsState.when(
                loading: () => [
                  const Padding(
                    padding: EdgeInsets.only(top: 40),
                    child: LoadingIndicator(message: 'Loading your jobs...'),
                  ),
                ],
                error: (error, _) => [
                  Padding(
                    padding: const EdgeInsets.only(top: 40),
                    child: ErrorState(
                      message: error is AppException ? error.message : 'Something went wrong. Please try again.',
                      onRetry: () => ref.read(myJobsProvider.notifier).refresh(),
                    ),
                  ),
                ],
                data: (jobs) => jobs.isEmpty
                    ? const [
                        Padding(
                          padding: EdgeInsets.only(top: 40),
                          child: EmptyState(
                            icon: Icons.post_add_outlined,
                            message: "You haven't posted any jobs yet. Tap + to get started.",
                          ),
                        ),
                      ]
                    : [
                        for (final job in jobs) ...[
                          BusinessJobCard(
                            job: job,
                            onTap: () => context.push(RoutePaths.businessJobDetailPath(job.jobId)),
                          ),
                          const SizedBox(height: 12),
                        ],
                      ],
              ),
            ],
          ),
        ),
      ),
      bottomNavigationBar: const InaivuBottomNav(current: NavTab.applicants),
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({required this.value, required this.label, this.dark = false, this.dot = false});

  final String value;
  final String label;
  final bool dark;
  final bool dot;

  @override
  Widget build(BuildContext context) {
    final foreground = dark ? Colors.white : AppColors.textPrimary;
    return SurfaceCard(
      color: dark ? AppColors.primary : AppColors.surface,
      borderColor: dark ? null : AppColors.border,
      radius: 24,
      padding: const EdgeInsets.fromLTRB(18, 18, 14, 18),
      child: Stack(
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(value, style: TextStyle(color: foreground, fontSize: 32, fontWeight: FontWeight.w900)),
              const SizedBox(height: 8),
              Text(
                label,
                style: TextStyle(
                  color: dark ? Colors.white.withValues(alpha: 0.8) : AppColors.textSecondary,
                  fontSize: 13,
                ),
              ),
            ],
          ),
          if (dot)
            Positioned(
              right: 0,
              top: 0,
              child: Container(
                width: 9,
                height: 9,
                decoration: const BoxDecoration(color: AppColors.accent, shape: BoxShape.circle),
              ),
            ),
        ],
      ),
    );
  }
}
