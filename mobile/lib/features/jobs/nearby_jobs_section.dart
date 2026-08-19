import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants/app_spacing.dart';
import '../../routing/route_paths.dart';
import '../../widgets/cards/job_card.dart';
import 'nearby_jobs_provider.dart';

/// "Jobs near you" (Task: location + price matching) - see
/// `nearby_jobs_provider.dart`'s doc comment for what "near"/"matching"
/// actually mean here. Renders nothing at all (not an empty state, not
/// an error) when there's simply no location to match against yet -
/// this is a bonus/secondary section on top of "Available jobs" below
/// it, not core content the page depends on.
class NearbyJobsSection extends ConsumerWidget {
  const NearbyJobsSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final nearbyAsync = ref.watch(nearbyJobsProvider);

    return nearbyAsync.when(
      loading: () => const SizedBox.shrink(),
      error: (_, _) => const SizedBox.shrink(),
      data: (jobs) {
        if (jobs.isEmpty) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Jobs near you', style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: AppSpacing.md),
              SizedBox(
                height: 180,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: jobs.length,
                  separatorBuilder: (context, index) => const SizedBox(width: AppSpacing.sm),
                  itemBuilder: (context, index) {
                    final job = jobs[index];
                    return SizedBox(
                      width: 260,
                      child: JobCard(job: job, onTap: () => context.push(RoutePaths.jobDetailPath(job.jobId))),
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
