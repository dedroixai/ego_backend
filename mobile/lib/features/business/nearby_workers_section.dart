import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants/app_spacing.dart';
import '../../routing/route_paths.dart';
import '../../widgets/cards/worker_card.dart';
import 'nearby_workers_provider.dart';

/// "Nearby workers" (Task: show nearby worker profiles in business
/// dashboard) - see `nearby_workers_provider.dart`'s doc comment for what
/// "near" means here. Renders nothing at all when there's no location to
/// match against yet - a bonus/secondary section, not core content the
/// page depends on (same principle as `NearbyJobsSection` on the Worker
/// side).
class NearbyWorkersSection extends ConsumerWidget {
  const NearbyWorkersSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final nearbyAsync = ref.watch(nearbyWorkersProvider);

    return nearbyAsync.when(
      loading: () => const SizedBox.shrink(),
      error: (_, _) => const SizedBox.shrink(),
      data: (workers) {
        if (workers.isEmpty) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Nearby workers', style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: AppSpacing.md),
              // Full-width detail cards stacked vertically, not a
              // horizontal scroller - `WorkerCard` shows enough per
              // worker (skills, stats, location) that a narrow
              // horizontal tile cropped most of it. `shrinkWrap` +
              // `NeverScrollableScrollPhysics` because this list lives
              // inside the dashboard's own `SingleChildScrollView`
              // (same pattern as `JobListView`).
              ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: workers.length,
                separatorBuilder: (context, index) => const SizedBox(height: AppSpacing.sm),
                itemBuilder: (context, index) {
                  final worker = workers[index];
                  return WorkerCard(
                    worker: worker,
                    // Job-less - "contact this worker directly," before
                    // any application/match exists (see
                    // `ChatController`'s doc comment). `.push()`, not
                    // `.go()`, so the back arrow returns here.
                    onChatTap: () => context.push(
                      RoutePaths.chatPath(worker.userId, otherUserName: worker.name),
                    ),
                  );
                },
              ),
            ],
          ),
        );
      },
    );
  }
}
