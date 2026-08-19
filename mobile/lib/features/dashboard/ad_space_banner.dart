import 'package:flutter/material.dart';

import '../../core/constants/app_spacing.dart';
import '../../core/theme/app_colors.dart';
import 'app_mode.dart';

/// A dedicated, full-width banner slot below the search bar (matching the
/// reference UI's large promotional strip) - reserved space for future
/// ads/announcements, not wired to any real ad or promotion backend
/// (there isn't one). Static, honest EGO copy for now; swap the content
/// here once there's an actual campaign/announcement system to drive it,
/// rather than inventing fake ad content.
///
/// Copy is mode-aware ("hire" framing for Business, "find work" framing
/// for Worker) - same banner, same styling, just the message matches
/// which side of the marketplace is looking at it.
///
/// Deliberately sized to feel like a real "big ad panel," not a thin
/// strip - a generous minimum height, large headline, and a soft shadow.
/// Cream-filled, NOT `orange` - this sits inside `DashboardScreen`'s
/// shared orange panel now, and an identically-colored card would just
/// disappear into its parent; a cream card is how it still reads as its
/// own independent block floating on top (same relationship the
/// reference UI's own offer cards have with its blue header).
class AdSpaceBanner extends StatelessWidget {
  const AdSpaceBanner({super.key, required this.mode});

  final AppMode mode;

  @override
  Widget build(BuildContext context) {
    final isBusiness = mode == AppMode.business;
    return Container(
      width: double.infinity,
      constraints: const BoxConstraints(minHeight: 132),
      padding: const EdgeInsets.all(AppSpacing.xl),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(color: AppColors.primary.withValues(alpha: 0.12), blurRadius: 16, offset: const Offset(0, 6)),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Icon(isBusiness ? Icons.groups_outlined : Icons.campaign_outlined, color: AppColors.orange, size: 44),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  isBusiness ? 'Hire workers fast' : 'Hiring across India',
                  style: const TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.w800, fontSize: 22),
                ),
                const SizedBox(height: 4),
                Text(
                  isBusiness ? 'Find verified workers near you, ready today' : 'Post a job or find work in minutes',
                  style: const TextStyle(color: AppColors.textSecondary, fontSize: 14),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
