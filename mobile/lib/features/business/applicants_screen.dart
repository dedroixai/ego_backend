import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/errors/app_exception.dart';
import '../../core/theme/app_colors.dart';
import '../../models/applicant_application.dart';
import '../../models/application.dart';
import '../../routing/route_paths.dart';
import '../../widgets/feedback/empty_state.dart';
import '../../widgets/feedback/error_state.dart';
import '../../widgets/feedback/loading_indicator.dart';
import '../../widgets/inaivu/inaivu_bottom_nav.dart';
import '../../widgets/inaivu/inaivu_kit.dart';
import '../applications/application_card.dart';
import '../jobs/job_details_controller.dart';
import 'applicants_controller.dart';
import 'application_details_screen.dart';
import 'review_application_controller.dart';

enum _Filter { all, pending, hired, rejected }

/// Screen 17 - applicants for one job, with Hire / Reject right on each
/// card and a tap-through to the worker's profile (18).
class ApplicantsScreen extends ConsumerStatefulWidget {
  const ApplicantsScreen({super.key, required this.jobId});

  final String jobId;

  @override
  ConsumerState<ApplicantsScreen> createState() => _ApplicantsScreenState();
}

class _ApplicantsScreenState extends ConsumerState<ApplicantsScreen> {
  _Filter _filter = _Filter.all;

  bool _matches(ApplicantApplication applicant) {
    final status = applicant.application.status;
    return switch (_filter) {
      _Filter.all => true,
      _Filter.pending => status == ApplicationStatus.pending,
      _Filter.hired => status == ApplicationStatus.accepted,
      _Filter.rejected => status == ApplicationStatus.rejected || status == ApplicationStatus.withdrawn,
    };
  }

  @override
  Widget build(BuildContext context) {
    final applicantsAsync = ref.watch(applicantsProvider(widget.jobId));
    final job = ref.watch(jobDetailsProvider(widget.jobId)).value;
    final all = applicantsAsync.value ?? const <ApplicantApplication>[];

    return Scaffold(
      extendBody: true,
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          onRefresh: () async => ref.invalidate(applicantsProvider(widget.jobId)),
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 120),
            children: [
              Row(
                children: [
                  BackCircleButton(fallback: () => context.go(RoutePaths.businessJobs)),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          job?.title ?? 'Applicants',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          [
                            if (job != null) shortPlace(job.location),
                            if (applicantsAsync.hasValue) '${all.length} applied',
                          ].join(' · '),
                          style: const TextStyle(fontSize: 13, color: AppColors.textSecondary),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final (filter, label) in [
                      (_Filter.all, 'All ${all.length}'),
                      (_Filter.pending, 'Pending'),
                      (_Filter.hired, 'Hired'),
                      (_Filter.rejected, 'Not selected'),
                    ]) ...[
                      ChoicePill(
                        label: label,
                        selected: _filter == filter,
                        onTap: () => setState(() => _filter = filter),
                      ),
                      const SizedBox(width: 8),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 16),
              ...applicantsAsync.when(
                loading: () => [
                  const Padding(
                    padding: EdgeInsets.only(top: 40),
                    child: LoadingIndicator(message: 'Loading applicants...'),
                  ),
                ],
                error: (error, _) => [
                  Padding(
                    padding: const EdgeInsets.only(top: 40),
                    child: ErrorState(
                      message: error is AppException ? error.message : 'Something went wrong. Please try again.',
                      onRetry: () => ref.invalidate(applicantsProvider(widget.jobId)),
                    ),
                  ),
                ],
                data: (applicants) {
                  final visible = applicants.where(_matches).toList();
                  if (visible.isEmpty) {
                    return [
                      Padding(
                        padding: const EdgeInsets.only(top: 40),
                        child: EmptyState(
                          icon: Icons.people_outline,
                          message: applicants.isEmpty ? 'No applications yet.' : 'No applicants in this list.',
                        ),
                      ),
                    ];
                  }
                  return [
                    for (final applicant in visible) ...[
                      _ApplicantCard(applicant: applicant),
                      const SizedBox(height: 12),
                    ],
                  ];
                },
              ),
            ],
          ),
        ),
      ),
      bottomNavigationBar: const InaivuBottomNav(current: NavTab.applicants),
    );
  }
}

class _ApplicantCard extends ConsumerWidget {
  const _ApplicantCard({required this.applicant});

  final ApplicantApplication applicant;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final worker = applicant.worker;
    final application = applicant.application;
    final isReviewing = ref.watch(reviewApplicationControllerProvider).isLoading;
    final rating = double.tryParse(worker.rating ?? '');
    final subtitle = [
      if (rating != null && rating > 0) '★ ${rating.toStringAsFixed(1)}',
      if (worker.skills.isNotEmpty) worker.skills.first,
      if (worker.availability != null) worker.availability!,
    ].join(' · ');
    void openProfile() => context.push(RoutePaths.businessApplicationDetailPath(application.matchId));

    return SurfaceCard(
      onTap: openProfile,
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
      child: Column(
        children: [
          Row(
            children: [
              InitialsAvatar(name: worker.name, size: 52),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            worker.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700),
                          ),
                        ),
                        if (worker.verifiedBadge) ...[
                          const SizedBox(width: 5),
                          const Icon(Icons.verified_rounded, size: 16, color: AppColors.accent),
                        ],
                      ],
                    ),
                    if (subtitle.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12.5, color: AppColors.textSecondary),
                      ),
                    ],
                  ],
                ),
              ),
              if (application.status != ApplicationStatus.pending) applicationStatusPill(application.status),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              if (application.status == ApplicationStatus.pending) ...[
                CircleIconButton(
                  icon: Icons.close_rounded,
                  tooltip: 'Reject',
                  size: 46,
                  background: AppColors.background,
                  onTap: isReviewing
                      ? null
                      : () => reviewApplicant(context, ref, applicant: applicant, status: ApplicationStatus.rejected),
                ),
                const SizedBox(width: 10),
              ],
              Expanded(
                child: OutlinedButton(
                  onPressed: openProfile,
                  style: OutlinedButton.styleFrom(backgroundColor: AppColors.background),
                  child: const Text('View profile'),
                ),
              ),
              if (application.status == ApplicationStatus.pending) ...[
                const SizedBox(width: 10),
                Expanded(
                  child: ElevatedButton(
                    onPressed: isReviewing
                        ? null
                        : () => reviewApplicant(context, ref, applicant: applicant, status: ApplicationStatus.accepted),
                    style: ElevatedButton.styleFrom(minimumSize: const Size(0, 48)),
                    child: const Text('Hire'),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}
