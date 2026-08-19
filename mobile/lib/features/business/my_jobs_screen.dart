import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants/app_spacing.dart';
import '../../core/errors/app_exception.dart';
import '../../routing/route_paths.dart';
import '../../widgets/cards/business_job_card.dart';
import '../../widgets/feedback/empty_state.dart';
import '../../widgets/feedback/error_state.dart';
import '../../widgets/feedback/loading_indicator.dart';
import '../auth/sign_out_button.dart';
import 'my_jobs_controller.dart';

/// `/business/jobs` (Task 18 Step 8) - `GET /api/v1/jobs/me`, protected
/// (`RoutePaths.protectedPaths`). Every state handled (Step 7's principle,
/// reused here): loading / success / empty / error+retry - never blank,
/// never a raw exception.
class MyJobsScreen extends ConsumerWidget {
  const MyJobsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final jobsState = ref.watch(myJobsProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('My jobs'), actions: const [SignOutButton()]),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => context.push(RoutePaths.businessJobCreate),
        icon: const Icon(Icons.add),
        label: const Text('Create job'),
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () => ref.read(myJobsProvider.notifier).refresh(),
          child: jobsState.when(
            loading: () => const LoadingIndicator(message: 'Loading your jobs...'),
            error: (error, _) => SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              child: Padding(
                padding: const EdgeInsets.only(top: AppSpacing.xxl),
                child: ErrorState(
                  message: error is AppException ? error.message : 'Something went wrong. Please try again.',
                  onRetry: () => ref.read(myJobsProvider.notifier).refresh(),
                ),
              ),
            ),
            data: (jobs) {
              if (jobs.isEmpty) {
                return SingleChildScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  child: Padding(
                    padding: const EdgeInsets.only(top: AppSpacing.xxl),
                    child: const EmptyState(
                      icon: Icons.post_add_outlined,
                      message: "You haven't posted any jobs yet. Tap \"Create job\" to get started.",
                    ),
                  ),
                );
              }
              return ListView.separated(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.md,
                  AppSpacing.md,
                  AppSpacing.md,
                  AppSpacing.xxl, // clears the FAB
                ),
                itemCount: jobs.length,
                separatorBuilder: (context, index) => const SizedBox(height: AppSpacing.sm),
                itemBuilder: (context, index) {
                  final job = jobs[index];
                  return BusinessJobCard(job: job, onTap: () => context.push(RoutePaths.businessJobDetailPath(job.jobId)));
                },
              );
            },
          ),
        ),
      ),
    );
  }
}
