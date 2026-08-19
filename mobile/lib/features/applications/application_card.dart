import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants/app_spacing.dart';
import '../../core/theme/app_colors.dart';
import '../../models/application.dart';
import '../../routing/route_paths.dart';
import '../../widgets/cards/app_card.dart';
import '../jobs/job_details_controller.dart';

/// One row in `MyApplicationsScreen` (Task 17 Step 11).
///
/// `JobMatchResponse` (`lib/models/application.dart`) has no job title,
/// location, or applied-date field at all - only `match_id`/`job_id`/
/// `worker_id`/`match_score`/`status` (see `docs/application-api.md`).
/// Rather than inventing a title or a date the backend doesn't return
/// (this project's standing "do not invent fields" discipline -
/// `docs/mvp-backend-audit.md`, `docs/job-lifecycle.md`), this card
/// fetches the real job via the already-existing, already-public
/// `jobDetailsProvider(jobId)` (the exact same provider
/// `JobDetailsScreen` uses) to show its real title/location/budget - a
/// second real API call composing two already-implemented endpoints,
/// not a fabricated field. Shows only a compact summary (Step 11: "Do
/// NOT duplicate the entire Job Details UI") - tapping the card opens the
/// real Job Details screen for the full picture.
class ApplicationCard extends ConsumerWidget {
  const ApplicationCard({super.key, required this.application});

  final Application application;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final jobState = ref.watch(jobDetailsProvider(application.jobId));

    return AppCard(
      // `.push()`, not `.go()` - see job_list_view.dart's identical note
      // (Task 17 Step 15) - this is also a drill-down navigation.
      onTap: () => context.push(RoutePaths.jobDetailPath(application.jobId)),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                jobState.when(
                  loading: () => const _TitlePlaceholder(),
                  error: (_, _) => Text(
                    'Job unavailable',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  data: (job) => Text(
                    job.title,
                    style: Theme.of(context).textTheme.titleMedium,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                jobState.when(
                  loading: () => const SizedBox.shrink(),
                  error: (_, _) => const SizedBox.shrink(),
                  data: (job) => Row(
                    children: [
                      const Icon(Icons.location_on_outlined, size: 14, color: AppColors.textSecondary),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          job.location,
                          style: Theme.of(context).textTheme.bodySmall,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              _StatusChip(status: application.status),
              // Chat unlocks once accepted - a real match (see
              // ApplicationDetailsScreen's identical business-side
              // button and MessageService.send_message's docstring on
              // the backend). `job.hiringPartyId` is the chat
              // counterpart - `Application` itself has no business ID,
              // only `jobDetailsProvider` (already watched above for
              // the title/location) has it.
              if (application.status == ApplicationStatus.accepted)
                jobState.maybeWhen(
                  data: (job) => Padding(
                    padding: const EdgeInsets.only(top: AppSpacing.xs),
                    child: TextButton.icon(
                      onPressed: () => context.push(
                        RoutePaths.chatPath(job.hiringPartyId, jobId: application.jobId),
                      ),
                      icon: const Icon(Icons.chat_bubble_outline, size: 16),
                      label: const Text('Chat'),
                      style: TextButton.styleFrom(padding: EdgeInsets.zero, minimumSize: const Size(0, 32)),
                    ),
                  ),
                  orElse: () => const SizedBox.shrink(),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _TitlePlaceholder extends StatelessWidget {
  const _TitlePlaceholder();

  @override
  Widget build(BuildContext context) {
    return const SizedBox(height: 16, width: 120, child: LinearProgressIndicator());
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.status});

  final String status;

  @override
  Widget build(BuildContext context) {
    final color = switch (status) {
      ApplicationStatus.accepted => AppColors.success,
      ApplicationStatus.rejected => AppColors.error,
      ApplicationStatus.withdrawn => AppColors.textSecondary,
      _ => AppColors.warning, // pending, or any future status - neutral-attention, never blank
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(999)),
      child: Text(status, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: color)),
    );
  }
}
