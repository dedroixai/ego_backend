import 'package:flutter/material.dart';

import '../../core/constants/app_spacing.dart';
import '../../core/theme/app_colors.dart';
import 'app_mode.dart';

/// A dedicated banner slot below the search bar/mode switch (matching the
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
/// Cream-filled, NOT `orange` - this sits inside `DashboardScreen`'s
/// shared orange card, and an identically-colored card would just
/// disappear into its parent; a cream card is how it still reads as its
/// own independent block floating on top. Includes the two small
/// "same-day / verified" pills directly (previously a separate
/// `PromoBanner` sibling below this) - a live design pass called those
/// out as "competing with the main card" when shown at full size next to
/// it; folded in and shrunk down, they read as supporting detail instead.
class AdSpaceBanner extends StatelessWidget {
  const AdSpaceBanner({super.key, required this.mode});

  final AppMode mode;

  @override
  Widget build(BuildContext context) {
    final isBusiness = mode == AppMode.business;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(color: AppColors.primary.withValues(alpha: 0.12), blurRadius: 16, offset: const Offset(0, 6)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(color: AppColors.orange.withValues(alpha: 0.16), shape: BoxShape.circle),
                child: Icon(isBusiness ? Icons.groups_outlined : Icons.campaign_outlined, color: AppColors.orange, size: 22),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      isBusiness ? 'Hire workers fast' : 'Hiring across India',
                      style: const TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.w800, fontSize: 20),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      isBusiness ? 'Find verified workers near you, ready today' : 'Post a job or find work in minutes',
                      style: const TextStyle(color: AppColors.textSecondary, fontSize: 13),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          // Horizontally scrollable, not a bare Row - a bare Row of
          // intrinsically-sized pills overflowed a narrow phone screen
          // (found live, same lesson this replaced `PromoBanner` already
          // learned once).
          const SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _QuietPill(icon: Icons.bolt, label: 'Same-day'),
                SizedBox(width: AppSpacing.sm),
                _QuietPill(icon: Icons.verified, label: 'Verified'),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _QuietPill extends StatelessWidget {
  const _QuietPill({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(999)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: AppColors.textSecondary, size: 13),
          const SizedBox(width: 5),
          Text(label, style: const TextStyle(color: AppColors.textSecondary, fontWeight: FontWeight.w600, fontSize: 11)),
        ],
      ),
    );
  }
}
