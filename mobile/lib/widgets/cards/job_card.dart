import 'package:flutter/material.dart';

import '../../core/constants/app_spacing.dart';
import '../../core/theme/app_colors.dart';
import '../../models/job.dart';
import 'app_card.dart';

/// Reusable job summary card (Task 16 Step 10) - used by both the
/// dashboard's job-discovery preview and the full `/jobs` screen. Shows
/// only fields the public `GET /api/v1/jobs` response actually returns
/// and that are useful to a browsing worker: title, location, budget,
/// duration (if the job posting included one), and status. Deliberately
/// does NOT show `category_id`/`hiring_party_id` (opaque UUIDs, not
/// human-readable without a categories/business lookup this app doesn't
/// have yet) or anything not in `JobListResponse` - see `lib/models/job.dart`.
class JobCard extends StatelessWidget {
  const JobCard({super.key, required this.job, required this.onTap});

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
              Expanded(
                child: Text(
                  job.title,
                  style: textTheme.titleMedium,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              _StatusChip(status: job.status),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          _IconLabel(icon: Icons.location_on_outlined, label: job.location),
          const SizedBox(height: AppSpacing.xs),
          // Bold + accent-colored, matching the walkthrough deck's price
          // emphasis on every job card - the one field a browsing worker
          // scans for first.
          Text(
            // No currency field exists on Job (backend/app/models/job.py's
            // `budget` is a plain Numeric) - the Rupee symbol here is a
            // cosmetic display choice only, inferred from every seed
            // example in this project using Indian phone numbers/cities
            // (docs/mvp-user-flow.md), not a confirmed product decision or
            // a change to the data model itself.
            '₹${job.budget}${job.duration != null ? ' · ${job.duration}' : ''}',
            style: Theme.of(
              context,
            ).textTheme.bodyMedium?.copyWith(color: AppColors.accent, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: AppSpacing.xs),
          _IconLabel(icon: Icons.schedule_outlined, label: _relativeDate(job.createdAt)),
        ],
      ),
    );
  }

  String _relativeDate(DateTime date) {
    final difference = DateTime.now().difference(date);
    if (difference.inDays >= 1) return 'Posted ${difference.inDays}d ago';
    if (difference.inHours >= 1) return 'Posted ${difference.inHours}h ago';
    if (difference.inMinutes >= 1) return 'Posted ${difference.inMinutes}m ago';
    return 'Posted just now';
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
          child: Text(
            label,
            style: Theme.of(context).textTheme.bodySmall,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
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
    final isOpen = status == JobStatus.open;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: isOpen ? AppColors.success.withValues(alpha: 0.12) : AppColors.textSecondary.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        status,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: isOpen ? AppColors.success : AppColors.textSecondary,
        ),
      ),
    );
  }
}
