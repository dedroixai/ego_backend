import 'package:flutter/material.dart';

import '../../core/constants/app_spacing.dart';
import '../../core/theme/app_colors.dart';
import '../../models/applicant_application.dart';
import '../../models/application.dart';
import 'app_card.dart';

/// One row in `ApplicantsScreen` (Task 19 Step 4). Shows only fields the
/// API actually returns and that are meant for a Business to see - worker
/// name, skills, rating, verified badge (all from the embedded
/// `WorkerSummary`), and the application's real status. Deliberately does
/// NOT show `worker_id`/`match_id` (opaque UUIDs), an "applied date"
/// (`JobMatchResponse` has no such field - inventing one would violate
/// this project's standing "do not invent fields" rule -
/// docs/application-api.md), or any Firebase/auth-related identifier -
/// `WorkerSummary` (backend/app/schemas/worker.py) simply has none of
/// those to accidentally render.
class ApplicantCard extends StatelessWidget {
  const ApplicantCard({super.key, required this.applicant, required this.onTap});

  final ApplicantApplication applicant;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final worker = applicant.worker;
    final textTheme = Theme.of(context).textTheme;

    return AppCard(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Row(
                  children: [
                    Flexible(
                      child: Text(
                        worker.name,
                        style: textTheme.titleMedium,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (worker.verifiedBadge) ...[
                      const SizedBox(width: 4),
                      const Icon(Icons.verified, size: 16, color: AppColors.success),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              _StatusChip(status: applicant.application.status),
            ],
          ),
          if (worker.skills.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.xs),
            Text(
              worker.skills.join(', '),
              style: textTheme.bodySmall?.copyWith(color: AppColors.textSecondary),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
          if (worker.rating != null) ...[
            const SizedBox(height: AppSpacing.xs),
            Row(
              children: [
                const Icon(Icons.star, size: 14, color: AppColors.warning),
                const SizedBox(width: 4),
                Text(worker.rating!, style: textTheme.bodySmall),
              ],
            ),
          ],
        ],
      ),
    );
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
