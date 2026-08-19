import 'package:flutter/material.dart';

import '../../core/constants/app_spacing.dart';
import '../../core/theme/app_colors.dart';
import '../../models/job.dart';
import 'app_card.dart';

/// Business-mode job card (Task 18 Step 9) - the "My Jobs" counterpart to
/// the public `JobCard` (Task 16). Status is the most prominent element
/// here (a business cares whether a listing is still a draft, live, or
/// closed, more than a browsing worker does) - everything else shown is
/// the same public information `JobCard` shows: title, location, budget,
/// posted date.
///
/// Deliberately does NOT show an application count - `JobListResponse`
/// (`lib/models/job.dart`) has no such field; Step 9 explicitly says
/// "application count only if the API already provides it," and it
/// doesn't (Applicant Management, which would need to aggregate this, is
/// out of scope for this task). Never shows `job_id`/`hiring_party_id`
/// (opaque UUIDs) either - same principle as the public `JobCard`.
class BusinessJobCard extends StatelessWidget {
  const BusinessJobCard({super.key, required this.job, required this.onTap});

  final Job job;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return AppCard(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _StatusChip(status: job.status),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(job.title, style: textTheme.titleMedium, maxLines: 2, overflow: TextOverflow.ellipsis),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          _IconLabel(icon: Icons.location_on_outlined, label: job.location),
          const SizedBox(height: AppSpacing.xs),
          // See lib/widgets/cards/job_card.dart's identical note - the
          // Rupee symbol is a cosmetic display choice only. Bold + accent
          // colored, matching the walkthrough deck's price emphasis.
          Text(
            '₹${job.budget}',
            style: textTheme.bodyMedium?.copyWith(color: AppColors.accent, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: AppSpacing.xs),
          _IconLabel(icon: Icons.schedule_outlined, label: 'Posted ${_relativeDate(job.createdAt)}'),
        ],
      ),
    );
  }

  String _relativeDate(DateTime date) {
    final difference = DateTime.now().difference(date);
    if (difference.inDays >= 1) return '${difference.inDays}d ago';
    if (difference.inHours >= 1) return '${difference.inHours}h ago';
    if (difference.inMinutes >= 1) return '${difference.inMinutes}m ago';
    return 'just now';
  }
}

class _IconLabel extends StatelessWidget {
  const _IconLabel({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 16, color: AppColors.textSecondary),
        const SizedBox(width: AppSpacing.xs),
        Expanded(
          child: Text(label, style: Theme.of(context).textTheme.bodySmall, maxLines: 1, overflow: TextOverflow.ellipsis),
        ),
      ],
    );
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.status});

  final String status;

  @override
  Widget build(BuildContext context) {
    final color = switch (status) {
      JobStatus.open => AppColors.success,
      JobStatus.closed => AppColors.textSecondary,
      _ => AppColors.warning, // draft, or any future status
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(999)),
      child: Text(status, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: color)),
    );
  }
}
