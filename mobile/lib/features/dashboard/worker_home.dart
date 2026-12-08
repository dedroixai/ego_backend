import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/providers.dart';
import '../../core/theme/app_colors.dart';
import '../../models/application.dart';
import '../../models/job.dart';
import '../../routing/route_paths.dart';
import '../../widgets/cards/job_card.dart';
import '../../widgets/feedback/empty_state.dart';
import '../../widgets/feedback/skeleton_job_list.dart';
import '../../widgets/inaivu/inaivu_kit.dart';
import '../applications/application_card.dart';
import '../applications/my_applications_controller.dart';
import '../business/job_categories_provider.dart';
import '../jobs/job_details_controller.dart';
import '../jobs/job_list_controller.dart';
import '../jobs/job_list_view.dart';
import '../jobs/job_search_bar.dart';
import '../jobs/nearby_jobs_provider.dart';
import '../worker/worker_profile_status_controller.dart';
import 'dashboard_location_title.dart';
import 'device_location_controller.dart';

/// Category filter sheet behind the round filter button - filters the
/// job list by a real backend category (`JobListController.filterByCategory`).
Future<void> showJobFilterSheet(BuildContext context, WidgetRef ref) {
  return showModalBottomSheet<void>(
    context: context,
    builder: (sheetContext) => Consumer(
      builder: (context, ref, _) {
        final categories = ref.watch(jobCategoriesProvider).value ?? const [];
        ref.watch(jobListProvider);
        final selected = ref.read(jobListProvider.notifier).selectedCategoryId;
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Filter by work', style: Theme.of(context).textTheme.headlineMedium),
                const SizedBox(height: 16),
                if (categories.isEmpty)
                  const Text('No categories available yet.')
                else
                  Wrap(
                    spacing: 8,
                    runSpacing: 10,
                    children: [
                      for (final category in categories)
                        ChoicePill(
                          label: category.name,
                          icon: iconForTrade(category.name),
                          selected: category.categoryId == selected,
                          onTap: () {
                            ref.read(jobListProvider.notifier).filterByCategory(category.categoryId);
                            Navigator.of(sheetContext).pop();
                          },
                        ),
                    ],
                  ),
                if (selected != null) ...[
                  const SizedBox(height: 16),
                  TextButton(
                    onPressed: () {
                      ref.read(jobListProvider.notifier).filterByCategory(selected);
                      Navigator.of(sheetContext).pop();
                    },
                    child: const Text('Clear filter'),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    ),
  );
}

class _JobSearchRow extends ConsumerWidget {
  const _JobSearchRow();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(jobListProvider);
    final filtered = ref.read(jobListProvider.notifier).selectedCategoryId != null;
    return SearchWithFilter(
      field: const JobSearchBar(),
      filterActive: filtered,
      onFilter: () => showJobFilterSheet(context, ref),
    );
  }
}

/// Screen 03 - "Guest home · Find work".
class GuestWorkerHome extends ConsumerWidget {
  const GuestWorkerHome({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const AccentHeadline('Find the right\nwork near you'),
        const SizedBox(height: 20),
        const _JobSearchRow(),
        const _FeaturedJobs(),
        const SizedBox(height: 20),
        AccentCallout(
          title: 'Sign in to apply in one tap',
          subtitle: 'Takes 30 seconds with your mobile number',
          onTap: () => context.go(RoutePaths.signIn),
        ),
        const SizedBox(height: 26),
        SectionHeader(title: 'Available jobs', onSeeAll: () => context.push(RoutePaths.jobs)),
        const SizedBox(height: 14),
        const JobListView(limit: 5),
      ],
    );
  }
}

/// The horizontal carousel of big dark job cards (screen 03) - shown on
/// both the guest and the signed-in Find work home. "Apply" opens the job
/// (where the real apply flow and its checks live); for a guest it goes
/// through sign-in first, returning to the job afterwards.
class _FeaturedJobs extends ConsumerWidget {
  const _FeaturedJobs();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isSignedIn = ref.watch(authStateProvider).isAuthenticated;
    final featured = ref.watch(jobListProvider).value?.where((job) => job.isOpen).take(6).toList() ?? const <Job>[];
    if (featured.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(top: 20),
      child: SizedBox(
        height: 250,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          clipBehavior: Clip.none,
          itemCount: featured.length,
          separatorBuilder: (context, index) => const SizedBox(width: 14),
          itemBuilder: (context, index) {
            final job = featured[index];
            final target = RoutePaths.jobDetailPath(job.jobId);
            return SizedBox(
              width: 252,
              child: FeaturedJobCard(
                job: job,
                onTap: () => context.push(target),
                onApply: () => isSignedIn
                    ? context.push(target)
                    : context.go('${RoutePaths.signIn}?redirect=${Uri.encodeComponent(target)}'),
              ),
            );
          },
        ),
      ),
    );
  }
}

enum _WorkerTab { forYou, nearby, newest }

/// Screen 10 - "Home · Find work" (signed in).
class SignedInWorkerHome extends ConsumerStatefulWidget {
  const SignedInWorkerHome({super.key});

  @override
  ConsumerState<SignedInWorkerHome> createState() => _SignedInWorkerHomeState();
}

class _SignedInWorkerHomeState extends ConsumerState<SignedInWorkerHome> {
  _WorkerTab _tab = _WorkerTab.forYou;

  @override
  Widget build(BuildContext context) {
    final status = ref.watch(workerProfileStatusProvider).value;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (status is WorkerProfileMissing) ...[
          AccentCallout(
            title: 'Set up your worker profile',
            subtitle: 'Takes a minute - then apply in one tap',
            onTap: () => context.push(RoutePaths.workerProfile),
          ),
          const SizedBox(height: 18),
        ],
        const _ShiftCard(),
        const _JobSearchRow(),
        const _FeaturedJobs(),
        const SizedBox(height: 22),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final (tab, label) in const [
                (_WorkerTab.forYou, 'For you'),
                (_WorkerTab.nearby, 'Nearby'),
                (_WorkerTab.newest, 'Newest'),
              ]) ...[
                _TabLabel(label: label, selected: _tab == tab, onTap: () => setState(() => _tab = tab)),
                const SizedBox(width: 22),
              ],
            ],
          ),
        ),
        const SizedBox(height: 14),
        switch (_tab) {
          _WorkerTab.forYou => const JobListView(limit: 10),
          _WorkerTab.nearby => const _NearbyJobsList(),
          _WorkerTab.newest => const _NewestJobsList(),
        },
      ],
    );
  }
}

class _TabLabel extends StatelessWidget {
  const _TabLabel({required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Column(
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 15,
              fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
              color: selected ? AppColors.textPrimary : AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 6),
          AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            width: 6,
            height: 6,
            decoration: BoxDecoration(color: selected ? AppColors.accent : Colors.transparent, shape: BoxShape.circle),
          ),
        ],
      ),
    );
  }
}

class _JobRows extends StatelessWidget {
  const _JobRows({required this.jobs});

  final List<Job> jobs;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        for (final job in jobs) ...[
          JobCard(job: job, onTap: () => context.push(RoutePaths.jobDetailPath(job.jobId))),
          const SizedBox(height: 10),
        ],
      ],
    );
  }
}

class _NearbyJobsList extends ConsumerWidget {
  const _NearbyJobsList();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hasLocation = ref.watch(deviceLocationControllerProvider).value != null;
    if (!hasLocation) {
      return AccentCallout(
        title: 'Set your location',
        subtitle: 'See jobs close to home',
        icon: Icons.location_on_outlined,
        onTap: () => showLocationPicker(context),
      );
    }
    return ref
        .watch(nearbyJobsProvider)
        .when(
          loading: () => const SkeletonJobList(count: 3),
          error: (_, _) => const EmptyState(icon: Icons.wifi_off_rounded, message: "Couldn't load nearby jobs."),
          data: (jobs) => jobs.isEmpty
              ? const EmptyState(icon: Icons.location_off_outlined, message: 'No open jobs in your area yet.')
              : _JobRows(jobs: jobs),
        );
  }
}

class _NewestJobsList extends ConsumerWidget {
  const _NewestJobsList();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ref
        .watch(jobListProvider)
        .when(
          loading: () => const SkeletonJobList(count: 3),
          error: (_, _) => const EmptyState(icon: Icons.wifi_off_rounded, message: "Couldn't load jobs."),
          data: (jobs) {
            final sorted = [...jobs]..sort((a, b) => b.createdAt.compareTo(a.createdAt));
            return sorted.isEmpty
                ? const EmptyState(icon: Icons.work_off_outlined, message: 'No open jobs right now. Check back soon.')
                : _JobRows(jobs: sorted.take(10).toList());
          },
        );
  }
}

/// The red card at the top of the signed-in worker home - the worker's
/// most relevant active hire, with a status-appropriate primary action
/// (pay-pending -> nothing to do yet, payment secured -> check in, in
/// progress -> mark complete) and a message button to the employer.
/// Hidden entirely when there is no active hire. Picks whichever hire
/// needs attention first - `payment_held`/`in_progress` (something to do
/// right now) over a bare `accepted` (still waiting on the business to
/// pay) over `completed` (nothing left to do) - rather than an arbitrary
/// "first accepted" pick, since a worker can have more than one hire at once.
class _ShiftCard extends ConsumerWidget {
  const _ShiftCard();

  static const _priority = {
    ApplicationStatus.paymentHeld: 0,
    ApplicationStatus.inProgress: 0,
    ApplicationStatus.accepted: 1,
    ApplicationStatus.completed: 2,
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final applications = ref.watch(myApplicationsProvider).value ?? const <Application>[];
    final hired = applications.where((a) => isActiveHire(a.status)).toList()
      ..sort((a, b) => (_priority[a.status] ?? 9).compareTo(_priority[b.status] ?? 9));
    if (hired.isEmpty) return const SizedBox.shrink();

    final application = hired.first;
    final job = ref.watch(jobDetailsProvider(application.jobId)).value;
    if (job == null) return const SizedBox.shrink();
    final categoryName = categoryNameFor(ref, job.categoryId);

    final (statusLabel, actionIcon, actionLabel) = switch (application.status) {
      ApplicationStatus.paymentHeld => ('Payment secured', Icons.pin_outlined, 'Check in'),
      ApplicationStatus.inProgress => ('In progress', Icons.check_circle_outline, 'Mark complete'),
      ApplicationStatus.completed => ('Completed', Icons.celebration_outlined, 'View'),
      _ => ('Hired', Icons.hourglass_empty_rounded, 'Awaiting payment'),
    };

    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Container(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
        decoration: BoxDecoration(color: AppColors.accent, borderRadius: BorderRadius.circular(26)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'YOUR SHIFT',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 2,
                    ),
                  ),
                ),
                StatusPill(
                  label: hired.length > 1 ? '$statusLabel · ${hired.length}' : statusLabel,
                  tone: PillTone.light,
                ),
              ],
            ),
            const SizedBox(height: 14),
            Text(
              job.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 4),
            Text(
              '${jobSubtitle(categoryName, job)} · ${formatRupees(job.budget)}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: Colors.white.withValues(alpha: 0.9), fontSize: 13),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: _ShiftButton(
                    dark: true,
                    icon: actionIcon,
                    label: actionLabel,
                    onTap: application.status == ApplicationStatus.accepted
                        ? null
                        : () => context.push(RoutePaths.activeHirePath(application.matchId)),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _ShiftButton(
                    dark: false,
                    icon: Icons.chat_bubble_outline_rounded,
                    label: 'Message',
                    onTap: () => context.push(RoutePaths.chatPath(job.hiringPartyId, jobId: job.jobId)),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ShiftButton extends StatelessWidget {
  const _ShiftButton({required this.dark, required this.icon, required this.label, required this.onTap});

  final bool dark;
  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final foreground = dark ? Colors.white : AppColors.textPrimary;
    return Material(
      color: dark ? AppColors.primary : Colors.white,
      shape: const StadiumBorder(),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 13),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 18, color: foreground),
              const SizedBox(width: 7),
              Text(
                label,
                style: TextStyle(color: foreground, fontWeight: FontWeight.w800, fontSize: 14.5),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
