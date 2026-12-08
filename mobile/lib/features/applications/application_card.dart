import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../../models/application.dart';
import '../../routing/route_paths.dart';
import '../../widgets/cards/job_card.dart';
import '../../widgets/inaivu/inaivu_kit.dart';
import '../jobs/job_details_controller.dart';

/// Status pill for an application, in the redesign's vocabulary.
StatusPill applicationStatusPill(String status) {
  return switch (status) {
    ApplicationStatus.accepted => const StatusPill(label: 'Hired', tone: PillTone.accent),
    ApplicationStatus.pending => const StatusPill(label: 'Pending'),
    ApplicationStatus.rejected => const StatusPill(label: 'Not selected', tone: PillTone.soft),
    ApplicationStatus.withdrawn => const StatusPill(label: 'Withdrawn'),
    ApplicationStatus.paymentHeld => const StatusPill(label: 'Payment secured', tone: PillTone.accent),
    ApplicationStatus.inProgress => const StatusPill(label: 'In progress', tone: PillTone.accent),
    ApplicationStatus.completed => const StatusPill(label: 'Completed', tone: PillTone.soft),
    _ => StatusPill(label: status),
  };
}

/// Whether this application still counts as an active "hire" for UI
/// purposes (hidden Chat affordance, the worker's shift card, etc.) -
/// `accepted` through the whole post-hire lifecycle, not just the moment
/// it was first accepted.
bool isActiveHire(String status) => const {
  ApplicationStatus.accepted,
  ApplicationStatus.paymentHeld,
  ApplicationStatus.inProgress,
  ApplicationStatus.completed,
}.contains(status);

/// One application in "My applications" (screen 13) - the job's letter
/// tile, title and pay, a status pill, and a footer action ("Chat →" once
/// hired, otherwise "View job →"). Job details come from the real
/// `GET /jobs/{id}` per application.
class ApplicationCard extends ConsumerWidget {
  const ApplicationCard({super.key, required this.application});

  final Application application;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final jobState = ref.watch(jobDetailsProvider(application.jobId));
    final job = jobState.value;
    final categoryName = job == null ? null : categoryNameFor(ref, job.categoryId);
    final hired = isActiveHire(application.status);

    return SurfaceCard(
      onTap: () => context.push(RoutePaths.jobDetailPath(application.jobId)),
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              TradeTile(label: categoryName ?? job?.title ?? '?'),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (jobState.isLoading)
                      const SizedBox(height: 16, width: 120, child: LinearProgressIndicator())
                    else
                      Text(
                        job?.title ?? 'Job unavailable',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700),
                      ),
                    if (job != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        '${categoryName ?? shortPlace(job.location)} · ${formatRupees(job.budget)}',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12.5, color: AppColors.textSecondary),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              applicationStatusPill(application.status),
            ],
          ),
          const Padding(padding: EdgeInsets.symmetric(vertical: 12), child: Divider(height: 1)),
          Row(
            children: [
              Expanded(
                child: Text(
                  job == null ? '' : shortPlace(job.location),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12.5, color: AppColors.textSecondary),
                ),
              ),
              if (hired && job != null)
                InkWell(
                  onTap: () => context.push(RoutePaths.chatPath(job.hiringPartyId, jobId: application.jobId)),
                  child: const Text('Chat →', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
                )
              else
                const Text('View job →', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
            ],
          ),
        ],
      ),
    );
  }
}
