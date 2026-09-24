import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/errors/app_exception.dart';
import '../../routing/route_paths.dart';
import '../../widgets/cards/business_job_card.dart';
import '../../widgets/feedback/empty_state.dart';
import '../../widgets/feedback/error_state.dart';
import '../../widgets/feedback/loading_indicator.dart';
import '../../widgets/inaivu/inaivu_bottom_nav.dart';
import '../../widgets/inaivu/inaivu_kit.dart';
import 'my_jobs_controller.dart';

/// `/business/jobs` - every job this business has posted, each with its
/// applicant count; the business nav's "Applicants" tab.
class MyJobsScreen extends ConsumerWidget {
  const MyJobsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final jobsState = ref.watch(myJobsProvider);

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
                    background: const Color(0xFF201E1D),
                    foreground: Colors.white,
                    onTap: () => context.push(RoutePaths.businessJobCreate),
                  ),
                ],
              ),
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
