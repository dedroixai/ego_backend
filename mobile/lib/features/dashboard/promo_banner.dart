import 'package:flutter/material.dart';

import '../../core/constants/app_spacing.dart';
import '../../core/theme/app_colors.dart';

/// Small capsule/pill chips on the dashboard (below the ad/promo banner
/// space) - styled after the reference UI's small filter-pill row (e.g.
/// "TOP RATED" / "FOOD IN 15 MINS"), not the larger card layout this
/// replaced. Deliberately NOT fake discounts/offers (this app has no
/// coupon or pricing-promotion system), just truthful, static copy about
/// what EGO actually does. If a real dynamic stat (e.g. "N jobs posted
/// this week") is wanted later, that needs a real backend aggregate
/// endpoint first - not invented here.
class PromoBanner extends StatelessWidget {
  const PromoBanner({super.key});

  @override
  Widget build(BuildContext context) {
    // Horizontally scrollable, not a bare Row - a bare Row of
    // intrinsically-sized capsules overflowed a narrow phone screen
    // (found live, Step 12's own overflow check), and this is exactly
    // how the reference UI's own pill row behaves anyway (more chips
    // than fit on screen, scrolled rather than wrapped or shrunk).
    return const SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          _PromoChip(
            icon: Icons.bolt,
            label: 'Same-day hiring',
            background: AppColors.primary,
            foreground: AppColors.background,
            iconColor: AppColors.orange,
          ),
          SizedBox(width: AppSpacing.sm),
          _PromoChip(
            icon: Icons.verified,
            label: 'Verified workers',
            background: AppColors.background,
            foreground: AppColors.textPrimary,
            iconColor: AppColors.success,
          ),
        ],
      ),
    );
  }
}

class _PromoChip extends StatelessWidget {
  const _PromoChip({
    required this.icon,
    required this.label,
    required this.background,
    required this.foreground,
    required this.iconColor,
  });

  final IconData icon;
  final String label;
  final Color background;
  final Color foreground;
  final Color iconColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(999)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: iconColor, size: 16),
          const SizedBox(width: 6),
          Text(label, style: TextStyle(color: foreground, fontWeight: FontWeight.w600, fontSize: 12)),
        ],
      ),
    );
  }
}
