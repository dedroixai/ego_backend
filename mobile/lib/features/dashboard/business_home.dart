import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../../models/application.dart';
import '../../models/job.dart';
import '../../models/job_category.dart';
import '../../models/worker.dart';
import '../../routing/route_paths.dart';
import '../../widgets/cards/business_job_card.dart';
import '../../widgets/cards/worker_card.dart';
import '../../widgets/feedback/empty_state.dart';
import '../../widgets/feedback/skeleton_job_list.dart';
import '../../widgets/inaivu/inaivu_kit.dart';
import '../business/applicants_controller.dart';
import '../business/business_profile_status_controller.dart';
import '../business/job_categories_provider.dart';
import '../business/my_jobs_controller.dart';
import '../business/nearby_workers_provider.dart';
import '../business/worker_search_bar.dart';
import 'dashboard_location_title.dart';
import 'device_location_controller.dart';

/// Screen 04 - "Guest home · Hire workers".
class GuestBusinessHome extends StatelessWidget {
  const GuestBusinessHome({super.key});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const AccentHeadline('Hire verified\nworkers today'),
        const SizedBox(height: 20),
        const _WorkerSearchRow(),
        const SizedBox(height: 18),
        const _CategoryGrid(),
        const SizedBox(height: 18),
        _PostJobBar(onTap: () => context.push(RoutePaths.businessJobCreate)),
        const SizedBox(height: 26),
        const _TopRatedWorkers(),
      ],
    );
  }
}

/// Screen 15 - "Home · Hire workers" (signed in).
class SignedInBusinessHome extends ConsumerWidget {
  const SignedInBusinessHome({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(businessProfileStatusProvider).value;
    final jobs = ref.watch(myJobsProvider);
    final jobList = jobs.value ?? const <Job>[];
    final activeJobs = jobList.where((job) => job.isOpen).length;
    final newApplicants = _pendingApplicants(ref, jobList);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (status is BusinessProfileMissing) ...[
          AccentCallout(
            title: 'Set up your business',
            subtitle: 'Needed before you can post jobs',
            onTap: () => context.push(RoutePaths.businessProfile),
          ),
          const SizedBox(height: 16),
        ],
        Row(
          children: [
            Expanded(
              child: _StatTile(
                value: '$activeJobs',
                label: 'Active jobs',
                onTap: () => context.go(RoutePaths.businessJobs),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _StatTile(
                value: '$newApplicants',
                label: 'New applicants',
                dark: true,
                dot: newApplicants > 0,
                onTap: () => context.go(RoutePaths.businessJobs),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        _PostNewJobCard(onTap: () => context.push(RoutePaths.businessJobCreate)),
        const SizedBox(height: 26),
        SectionHeader(title: 'Your jobs', onSeeAll: jobList.isEmpty ? null : () => context.go(RoutePaths.businessJobs)),
        const SizedBox(height: 14),
        jobs.when(
          loading: () => const SkeletonJobList(count: 2),
          error: (_, _) => const EmptyState(icon: Icons.wifi_off_rounded, message: "Couldn't load your jobs."),
          data: (jobs) => jobs.isEmpty
              ? const EmptyState(icon: Icons.post_add_outlined, message: "You haven't posted any jobs yet.")
              : Column(
                  children: [
                    for (final job in jobs.take(3)) ...[
                      BusinessJobCard(job: job, onTap: () => context.push(RoutePaths.businessJobDetailPath(job.jobId))),
                      const SizedBox(height: 12),
                    ],
                  ],
                ),
        ),
        const SizedBox(height: 18),
        const _WorkerSearchRow(),
        const SizedBox(height: 22),
        const _TopRatedWorkers(),
      ],
    );
  }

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
}

class _WorkerSearchRow extends ConsumerWidget {
  const _WorkerSearchRow();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return SearchWithFilter(field: const WorkerSearchBar(), onFilter: () => _showWorkerFilterSheet(context, ref));
  }
}

Future<void> _showWorkerFilterSheet(BuildContext context, WidgetRef ref) {
  return showModalBottomSheet<void>(
    context: context,
    builder: (sheetContext) => Consumer(
      builder: (context, ref, _) {
        final categories = ref.watch(jobCategoriesProvider).value ?? const <JobCategory>[];
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Who do you need?', style: Theme.of(context).textTheme.headlineMedium),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 8,
                  runSpacing: 10,
                  children: [
                    for (final category in categories)
                      ChoicePill(
                        label: category.name,
                        icon: iconForTrade(category.name),
                        selected: false,
                        onTap: () {
                          ref.read(nearbyWorkersProvider.notifier).search(category.name);
                          Navigator.of(sheetContext).pop();
                        },
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                TextButton(
                  onPressed: () {
                    ref.read(nearbyWorkersProvider.notifier).search('');
                    Navigator.of(sheetContext).pop();
                  },
                  child: const Text('Show everyone'),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
}

/// 3-column grid of real job categories; the count under each is how
/// many of the nearby workers list that skill.
class _CategoryGrid extends ConsumerWidget {
  const _CategoryGrid();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final categories = ref.watch(jobCategoriesProvider).value ?? const <JobCategory>[];
    if (categories.isEmpty) return const SizedBox.shrink();
    final workers = ref.watch(nearbyWorkersProvider).value;

    int nearbyCount(String category) {
      final key = category.toLowerCase();
      return workers
              ?.where(
                (w) => w.skills.any((skill) {
                  final s = skill.toLowerCase();
                  return s.contains(key) || key.contains(s);
                }),
              )
              .length ??
          0;
    }

    return GridView.count(
      crossAxisCount: 3,
      shrinkWrap: true,
      padding: EdgeInsets.zero,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 10,
      crossAxisSpacing: 10,
      childAspectRatio: 0.86,
      children: [
        for (final category in categories.take(6))
          SurfaceCard(
            onTap: () => ref.read(nearbyWorkersProvider.notifier).search(category.name),
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: const BoxDecoration(color: AppColors.accentSoft, shape: BoxShape.circle),
                  child: Icon(iconForTrade(category.name), size: 20, color: AppColors.accentDeep),
                ),
                const Spacer(),
                Text(
                  category.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 3),
                Text(
                  workers == null ? 'Browse' : '${nearbyCount(category.name)} nearby',
                  style: const TextStyle(fontSize: 11.5, color: AppColors.textSecondary),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _PostJobBar extends StatelessWidget {
  const _PostJobBar({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.primary,
      shape: const StadiumBorder(),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 7, 7, 7),
          child: Row(
            children: [
              const Expanded(
                child: Text(
                  'Post a job — free',
                  style: TextStyle(color: Colors.white, fontSize: 16.5, fontWeight: FontWeight.w800),
                ),
              ),
              Container(
                width: 46,
                height: 46,
                decoration: const BoxDecoration(color: AppColors.accent, shape: BoxShape.circle),
                child: const Icon(Icons.add_rounded, color: Colors.white),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PostNewJobCard extends StatelessWidget {
  const _PostNewJobCard({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.accent,
      borderRadius: BorderRadius.circular(28),
      child: InkWell(
        borderRadius: BorderRadius.circular(28),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 22, 14, 22),
          child: Row(
            children: [
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Post a new job',
                      style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w900),
                    ),
                    SizedBox(height: 6),
                    Text('Get applicants from workers near you', style: TextStyle(color: Colors.white, fontSize: 13)),
                  ],
                ),
              ),
              Container(
                width: 56,
                height: 56,
                decoration: const BoxDecoration(color: AppColors.primary, shape: BoxShape.circle),
                child: const Icon(Icons.add_rounded, color: Colors.white, size: 28),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({required this.value, required this.label, required this.onTap, this.dark = false, this.dot = false});

  final String value;
  final String label;
  final VoidCallback onTap;
  final bool dark;
  final bool dot;

  @override
  Widget build(BuildContext context) {
    final foreground = dark ? Colors.white : AppColors.textPrimary;
    return SurfaceCard(
      onTap: onTap,
      color: dark ? AppColors.primary : AppColors.surface,
      borderColor: dark ? null : AppColors.border,
      radius: 24,
      padding: const EdgeInsets.fromLTRB(18, 18, 14, 18),
      child: Stack(
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                value,
                style: TextStyle(color: foreground, fontSize: 32, fontWeight: FontWeight.w900),
              ),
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

/// "Top rated near you" - nearby workers (matched by the header's
/// location), highest rating first.
class _TopRatedWorkers extends ConsumerWidget {
  const _TopRatedWorkers();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hasLocation = ref.watch(deviceLocationControllerProvider).value != null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionHeader(title: 'Top rated near you'),
        const SizedBox(height: 14),
        if (!hasLocation)
          AccentCallout(
            title: 'Set your location',
            subtitle: 'See verified workers near you',
            icon: Icons.location_on_outlined,
            onTap: () => showLocationPicker(context),
          )
        else
          ref
              .watch(nearbyWorkersProvider)
              .when(
                loading: () => const SkeletonJobList(count: 2),
                error: (_, _) => const EmptyState(icon: Icons.wifi_off_rounded, message: "Couldn't load workers."),
                data: (workers) {
                  if (workers.isEmpty) {
                    return const EmptyState(icon: Icons.people_outline, message: 'No workers found in your area yet.');
                  }
                  final sorted = [...workers]
                    ..sort(
                      (a, b) => (double.tryParse(b.rating ?? '') ?? 0).compareTo(double.tryParse(a.rating ?? '') ?? 0),
                    );
                  return Column(
                    children: [
                      for (final Worker worker in sorted) ...[
                        WorkerCard(
                          worker: worker,
                          onChatTap: () => context.push(RoutePaths.chatPath(worker.userId, otherUserName: worker.name)),
                        ),
                        const SizedBox(height: 10),
                      ],
                    ],
                  );
                },
              ),
      ],
    );
  }
}
