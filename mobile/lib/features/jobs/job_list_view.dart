import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants/app_spacing.dart';
import '../../core/errors/app_exception.dart';
import '../../routing/route_paths.dart';
import '../../widgets/cards/job_card.dart';
import '../../widgets/feedback/empty_state.dart';
import '../../widgets/feedback/error_state.dart';
import '../../widgets/feedback/skeleton_job_list.dart';
import 'job_list_controller.dart';

/// Renders [jobListProvider]'s current state (Task 16 Step 9/13) -
/// loading / success / empty / error, all handled, never a blank screen
/// and never a raw exception. Shared by `DashboardScreen`'s preview
/// section and `JobsScreen`'s full list, so both stay in sync (same
/// provider, no duplicate fetch) and behave identically.
///
/// [limit], when set, shows only the first N jobs (the dashboard's
/// preview) with a "View all jobs" footer; `null` shows every job that's
/// loaded, scrollable (the full `/jobs` screen).
class JobListView extends ConsumerWidget {
  const JobListView({super.key, this.limit, this.shrinkWrap = false});

  final int? limit;
  final bool shrinkWrap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final jobsState = ref.watch(jobListProvider);

    return jobsState.when(
      // 2-3 skeleton cards (not a bare spinner) - the dashboard preview
      // (`limit`) only ever shows a few anyway, so 3 is also a
      // reasonable skeleton count for the full `/jobs` list.
      loading: () => SkeletonJobList(count: limit == null ? 3 : limit!.clamp(1, 3)),
      error: (error, _) => Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.xl),
        child: ErrorState(
          message: error is AppException ? error.message : 'Something went wrong. Please try again.',
          onRetry: () => ref.read(jobListProvider.notifier).refresh(),
        ),
      ),
      data: (jobs) {
        if (jobs.isEmpty) {
          return const Padding(
            padding: EdgeInsets.symmetric(vertical: AppSpacing.xl),
            child: EmptyState(icon: Icons.work_off_outlined, message: 'No open jobs right now. Check back soon.'),
          );
        }

        final visibleJobs = limit == null ? jobs : jobs.take(limit!).toList();

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ListView.separated(
              shrinkWrap: true,
              physics: shrinkWrap ? const NeverScrollableScrollPhysics() : null,
              itemCount: visibleJobs.length,
              separatorBuilder: (context, index) => const SizedBox(height: AppSpacing.sm),
              itemBuilder: (context, index) {
                final job = visibleJobs[index];
                // `.push()`, not `.go()` (Task 17 Step 15) - this is a
                // drill-down (list -> detail), so the back button/AppBar
                // back arrow should return here, not exit the app or land
                // somewhere unexpected. `.go()` replaces the whole
                // navigation stack with just the target page, leaving
                // nothing to pop - correct for lateral/tab-style
                // navigation (bottom nav, sign-in redirects) but wrong
                // for this.
                return JobCard(job: job, onTap: () => context.push(RoutePaths.jobDetailPath(job.jobId)));
              },
            ),
            if (limit != null && jobs.length > limit!) ...[
              const SizedBox(height: AppSpacing.sm),
              // push, not go - same reasoning as JobCard's onTap above:
              // this is a drill-down from the dashboard's preview to the
              // full list, not a lateral tab switch, so it needs a way
              // back (see dashboard_bottom_nav.dart's identical fix).
              TextButton(onPressed: () => context.push(RoutePaths.jobs), child: const Text('View all jobs')),
            ],
          ],
        );
      },
    );
  }
}
